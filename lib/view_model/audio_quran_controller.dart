import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path_provider/path_provider.dart';
import '../models/qari_model.dart';
import '../models/quran_ayah_model.dart';
import '../repositories/quran_offline_repository.dart';
import 'quran_reader_controller.dart';

enum _PlaybackMode {
  singleSurahStream,
  ayahByAyahArabicOnly,
  ayahByAyahWithUrduTarjuma,
}

class AudioQuranController extends GetxController {
  final AudioPlayer player = AudioPlayer();
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 60),
      followRedirects: true,
      headers: <String, dynamic>{
        'User-Agent': 'Mozilla/5.0 (Linux; Android) NoorAlQuran/1.0',
      },
    ),
  );
  final QuranOfflineRepository _quranRepo = QuranOfflineRepository();

  static const Duration _sourceLoadTimeout = Duration(seconds: 20);
  static const int _minSurahFileBytes = 100 * 1024; // 100 KB
  static const int _minAyahFileBytes = 512;
  static const int _urduClipBitrateKbps = 64;
  static const int _prefetchWorkers = 4;

  final Rx<QariModel> selectedQari = QuranAudioData.top20Qaris.first.obs;
  final Rxn<SurahMeta> currentSurah = Rxn<SurahMeta>();
  final RxInt currentAyahNumber = 1.obs;
  final RxBool isPlaying = false.obs;
  final RxBool isBuffering = false.obs;

  /// In full-Surah mode: normal position/duration.
  /// In Ayah-by-Ayah / Urdu Tarjuma mode: ONE UNIFIED timeline over the whole Surah
  /// (all Arabic + Urdu clips joined), so the seekbar can skip anywhere.
  final Rx<Duration> position = Duration.zero.obs;
  final Rx<Duration> duration = Duration.zero.obs;
  final RxDouble playbackSpeed = 1.0.obs;
  final RxString searchQuery = ''.obs;

  /// PTV-Style Mode: Plays Arabic Ayah recitation followed immediately by Urdu Tarjuma.
  final RxBool isUrduTarjumaMode = false.obs;
  final RxBool isCurrentTrackUrduTarjuma = false.obs;

  // Keys formatted as: '${qariId}_${surahNumber}'
  final RxSet<String> downloadedKeys = <String>{}.obs;
  final RxMap<String, double> downloadProgress = <String, double>{}.obs;
  final RxBool isBulkDownloading = false.obs;
  final RxString savedFolderDisplayPath = 'Music/Noor-Al-Quran'.obs;

  _PlaybackMode _activePlaybackMode = _PlaybackMode.singleSurahStream;
  bool _usePlainAudioSourcesWithoutTag = false;
  bool _isStorageInitialized = false;
  int _playRequestId = 0;

  Directory? _audioRootDir;
  Directory? _legacyPrivateAudioDir;

  final List<StreamSubscription<dynamic>> _subscriptions =
  <StreamSubscription<dynamic>>[];

  // ---- Unified timeline state (Ayah playlist modes) -------------------------
  /// Clips per Ayah: 1 (Arabic only) or 2 (Arabic + Urdu).
  int _clipsPerAyah = 1;

  /// Duration (ms) of every clip in the playlist. 0 = still unknown.
  List<int> _clipDurationsMs = <int>[];

  /// True when the duration came from real MP3 frame parsing (not an estimate).
  List<bool> _clipExact = <bool>[];

  /// `_prefixMs[i]` = start time (ms) of clip i on the unified timeline.
  /// Length = clipCount + 1, last entry = total duration.
  List<int> _prefixMs = <int>[];

  Timer? _timelineRefreshTimer;

  /// Cumulative fraction boundaries `[0.0 .. 1.0]` per Ayah for proportional Ayah tracking
  /// when playing a single full-Surah MP3 file.
  final Map<int, List<double>> _surahAyahWeightBoundaries =
  <int, List<double>>{};

  bool get _isAyahPlaylistMode =>
      _activePlaybackMode != _PlaybackMode.singleSurahStream;

  @override
  void onInit() {
    super.onInit();
    // Listeners FIRST (synchronously) so UI state never depends on storage init succeeding.
    _attachPlayerListeners();
    unawaited(_initStorage());
  }

  // ---------------------------------------------------------------------------
  // Listeners
  // ---------------------------------------------------------------------------

  void _attachPlayerListeners() {
    // Sync playing, buffering & auto-advance to next Surah upon completion
    _subscriptions.add(
      player.playerStateStream.listen((PlayerState state) {
        isPlaying.value = state.playing;
        isBuffering.value = state.processingState == ProcessingState.loading ||
            state.processingState == ProcessingState.buffering;

        if (state.processingState == ProcessingState.completed) {
          final SurahMeta? finishedSurah = currentSurah.value;
          if (finishedSurah != null && finishedSurah.number < 114) {
            unawaited(playSurahFromAyah(finishedSurah.number + 1, 1));
          }
        }
      }),
    );

    // Sync current Ayah when Ayah-by-Ayah playlist advances
    _subscriptions.add(
      player.currentIndexStream.listen((int? index) {
        if (index == null || index < 0) return;
        final SurahMeta? surah = currentSurah.value;
        if (surah == null) return;
        if (!_isAyahPlaylistMode) {
          isCurrentTrackUrduTarjuma.value = false;
          return;
        }

        // Playlist always contains the WHOLE Surah (Ayah 1..N).
        final int ayahNum = ((index ~/ _clipsPerAyah) + 1)
            .clamp(1, surah.versesCount);
        isCurrentTrackUrduTarjuma.value =
            _clipsPerAyah == 2 && index.isOdd;

        if (currentAyahNumber.value != ayahNum) {
          currentAyahNumber.value = ayahNum;
          _notifyReaderOfAyahProgress(surah.number, ayahNum);
        }
      }),
    );

    // Sync seekbar position & real-time Ayah highlight
    _subscriptions.add(
      player.positionStream.listen((Duration pos) {
        if (_isAyahPlaylistMode) {
          // Unified position = start of current clip + position inside clip.
          final int idx = player.currentIndex ?? 0;
          final int base =
          (idx >= 0 && idx < _prefixMs.length) ? _prefixMs[idx] : 0;
          final int total = _prefixMs.isEmpty ? 0 : _prefixMs.last;
          int unified = base + pos.inMilliseconds;
          if (total > 0 && unified > total) unified = total;
          position.value = Duration(milliseconds: unified);
          return;
        }

        position.value = pos;
        if (_activePlaybackMode == _PlaybackMode.singleSurahStream &&
            player.playing &&
            duration.value.inMilliseconds > 0 &&
            currentSurah.value != null) {
          _syncFullSurahPositionToAyah(
            surahNumber: currentSurah.value!.number,
            posMs: pos.inMilliseconds,
            durMs: duration.value.inMilliseconds,
          );
        }
      }),
    );

    _subscriptions.add(
      player.durationStream.listen((Duration? dur) {
        if (dur == null) return;
        if (_isAyahPlaylistMode) {
          // Child clip duration -> only used to refine the unified timeline.
          final int? idx = player.currentIndex;
          if (idx != null &&
              idx >= 0 &&
              idx < _clipDurationsMs.length &&
              !_clipExact[idx] &&
              dur.inMilliseconds > 0) {
            _clipDurationsMs[idx] = dur.inMilliseconds;
            _scheduleTimelineRefresh();
          }
        } else {
          duration.value = dur;
        }
      }),
    );

    // Log native player errors (helps debugging network / codec issues).
    _subscriptions.add(
      player.playbackEventStream.listen(
            (_) {},
        onError: (Object e, StackTrace st) {
          debugPrint('[PlayerEventError] $e');
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Storage
  // ---------------------------------------------------------------------------

  Future<void> _initStorage() async {
    try {
      await _ensureStorageInitialized();
      await _scanDownloadedFiles(selectedQari.value.id);
    } catch (e) {
      debugPrint('[AudioStorageInitError] $e');
    }
  }

  Future<void> _ensureStorageInitialized() async {
    if (_isStorageInitialized && _audioRootDir != null) return;
    _audioRootDir = await _resolveMusicStorageDirectory();

    try {
      final Directory appDocDir = await getApplicationDocumentsDirectory();
      final Directory legacy = Directory('${appDocDir.path}/quran_audio');
      if (await legacy.exists()) {
        _legacyPrivateAudioDir = legacy;
      }
    } catch (_) {}
    _isStorageInitialized = true;
  }

  /// Returns true only if we can really create an .mp3 file inside [dir].
  Future<bool> _canWriteTo(Directory dir) async {
    try {
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final File probe = File('${dir.path}/write_test.mp3');
      await probe.writeAsBytes(<int>[0], flush: true);
      await probe.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Resolves a public `Music/Noor-Al-Quran` folder on Android. Every candidate is
  /// verified as really writable, otherwise the next fallback is used.
  Future<Directory> _resolveMusicStorageDirectory() async {
    if (Platform.isAndroid) {
      // 1) Public Music folder
      final Directory publicDir =
      Directory('/storage/emulated/0/Music/Noor-Al-Quran');
      if (await _canWriteTo(publicDir)) {
        savedFolderDisplayPath.value = 'Music/Noor-Al-Quran';
        return publicDir;
      }

      // 2) App-specific external Music folder
      try {
        final List<Directory>? extDirs =
        await getExternalStorageDirectories(type: StorageDirectory.music);
        if (extDirs != null && extDirs.isNotEmpty) {
          final Directory extMusic =
          Directory('${extDirs.first.path}/Noor-Al-Quran');
          if (await _canWriteTo(extMusic)) {
            savedFolderDisplayPath.value = 'Android/Music/Noor-Al-Quran';
            return extMusic;
          }
        }
      } catch (_) {}
    }

    // 3) Private app documents folder (always works)
    final Directory appDir = await getApplicationDocumentsDirectory();
    final Directory fallbackDir = Directory('${appDir.path}/Noor-Al-Quran');
    if (!await fallbackDir.exists()) {
      await fallbackDir.create(recursive: true);
    }
    savedFolderDisplayPath.value = 'Noor-Al-Quran';
    return fallbackDir;
  }

  String _sanitizeFolderName(String raw) {
    return raw.replaceAll(RegExp(r'[\\/:*?"<>|]'), '').trim();
  }

  String _key(String qariId, int surahNumber) => '${qariId}_$surahNumber';

  Directory _getQariDirectory(QariModel qari) {
    final String safeName = _sanitizeFolderName(qari.name);
    return Directory('${_audioRootDir!.path}/$safeName');
  }

  /// Human-readable MP3 file path visible in Music Players:
  /// e.g. `Music/Noor-Al-Quran/Mishary Rashid Alafasy/001 - Al-Fatihah.mp3`
  File _getPublicSurahFile(QariModel qari, int surahNumber) {
    final SurahMeta meta = QuranAudioData.getSurahByNumber(surahNumber);
    final String padded = surahNumber.toString().padLeft(3, '0');
    final String safeSurah = _sanitizeFolderName(meta.englishName);
    return File('${_getQariDirectory(qari).path}/$padded - $safeSurah.mp3');
  }

  /// Temp download file. Starts with a dot so it is never mistaken for a finished
  /// Surah (scan regex expects a leading digit) but still ends with `.mp3`.
  File _tempFileFor(File target) {
    final String name = target.uri.pathSegments.last;
    return File('${target.parent.path}/.downloading_$name');
  }

  /// Checks both the public Music folder and any legacy folder for an offline file.
  Future<File?> _findExistingOfflineSurahFile(
      QariModel qari,
      int surahNumber,
      ) async {
    await _ensureStorageInitialized();
    final File primary = _getPublicSurahFile(qari, surahNumber);
    if (await primary.exists() && await primary.length() > _minSurahFileBytes) {
      return primary;
    }

    final String padded = surahNumber.toString().padLeft(3, '0');
    final File numericInPublic =
    File('${_getQariDirectory(qari).path}/$padded.mp3');
    if (await numericInPublic.exists() &&
        await numericInPublic.length() > _minSurahFileBytes) {
      return numericInPublic;
    }

    if (_legacyPrivateAudioDir != null) {
      final File legacyFile =
      File('${_legacyPrivateAudioDir!.path}/${qari.id}/$padded.mp3');
      if (await legacyFile.exists() &&
          await legacyFile.length() > _minSurahFileBytes) {
        return legacyFile;
      }
    }
    return null;
  }

  File _getOfflineAyahFile(QariModel qari, int globalAyah) {
    final String safeQari = _sanitizeFolderName(qari.name);
    return File('${_audioRootDir!.path}/.ayah_cache/$safeQari/$globalAyah.mp3');
  }

  File _getOfflineUrduAyahFile(int globalAyah) {
    return File(
        '${_audioRootDir!.path}/.ayah_cache/urdu_tarjuma/$globalAyah.mp3');
  }

  Future<void> _scanDownloadedFiles(String qariId) async {
    await _ensureStorageInitialized();
    final QariModel qari = QuranAudioData.top20Qaris.firstWhere(
          (QariModel q) => q.id == qariId,
      orElse: () => selectedQari.value,
    );

    final Set<String> foundKeys = <String>{};
    final Directory qariDir = _getQariDirectory(qari);
    if (await qariDir.exists()) {
      for (final FileSystemEntity entity in qariDir.listSync()) {
        if (entity is File && entity.path.toLowerCase().endsWith('.mp3')) {
          final String fileName = entity.uri.pathSegments.last;
          final RegExpMatch? match = RegExp(r'^(\d{1,3})').firstMatch(fileName);
          final int? surahNum =
          match != null ? int.tryParse(match.group(1)!) : null;
          if (surahNum != null &&
              surahNum >= 1 &&
              surahNum <= 114 &&
              await entity.length() > _minSurahFileBytes) {
            foundKeys.add(_key(qariId, surahNum));
          }
        }
      }
    }

    if (_legacyPrivateAudioDir != null) {
      final Directory legacyQariDir =
      Directory('${_legacyPrivateAudioDir!.path}/$qariId');
      if (await legacyQariDir.exists()) {
        for (final FileSystemEntity entity in legacyQariDir.listSync()) {
          if (entity is File && entity.path.toLowerCase().endsWith('.mp3')) {
            final String fileName =
            entity.uri.pathSegments.last.replaceAll('.mp3', '');
            final int? surahNum = int.tryParse(fileName);
            if (surahNum != null &&
                surahNum >= 1 &&
                surahNum <= 114 &&
                await entity.length() > _minSurahFileBytes) {
              foundKeys.add(_key(qariId, surahNum));
            }
          }
        }
      }
    }

    downloadedKeys.removeWhere((String k) => k.startsWith('${qariId}_'));
    downloadedKeys.addAll(foundKeys);
  }

  bool isSurahDownloaded(int surahNumber) {
    return downloadedKeys.contains(_key(selectedQari.value.id, surahNumber));
  }

  double? getDownloadProgress(int surahNumber) {
    return downloadProgress[_key(selectedQari.value.id, surahNumber)];
  }

  int get downloadedCountForSelectedQari {
    final String prefix = '${selectedQari.value.id}_';
    return downloadedKeys.where((String k) => k.startsWith(prefix)).length;
  }

  List<SurahMeta> get filteredSurahs {
    final String q = searchQuery.value.trim().toLowerCase();
    if (q.isEmpty) return QuranAudioData.allSurahs;
    return QuranAudioData.allSurahs.where((SurahMeta s) {
      return s.englishName.toLowerCase().contains(q) ||
          s.arabicName.contains(q) ||
          s.number.toString() == q;
    }).toList();
  }

  // ---------------------------------------------------------------------------
  // Selection / modes
  // ---------------------------------------------------------------------------

  Future<void> selectQari(QariModel qari) async {
    if (selectedQari.value.id == qari.id) return;
    selectedQari.value = qari;
    await _scanDownloadedFiles(qari.id);

    if (currentSurah.value != null) {
      await playSurahFromAyah(
        currentSurah.value!.number,
        currentAyahNumber.value,
      );
    }
  }

  /// Toggles PTV-style Tilawat + Urdu Tarjuma mode.
  Future<void> toggleUrduTarjumaMode([bool? enable]) async {
    final bool nextValue = enable ?? !isUrduTarjumaMode.value;
    if (isUrduTarjumaMode.value == nextValue) return;
    isUrduTarjumaMode.value = nextValue;

    if (currentSurah.value != null) {
      await playSurahFromAyah(
        currentSurah.value!.number,
        currentAyahNumber.value,
      );
    }
  }

  /// Plays [surahNumber] starting from Ayah 1.
  Future<void> playSurah(int surahNumber) async {
    await playSurahFromAyah(surahNumber, 1);
  }

  // ---------------------------------------------------------------------------
  // Playback helpers
  // ---------------------------------------------------------------------------

  AudioSource _createAudioSource({
    File? localFile,
    required String url,
    required MediaItem tag,
  }) {
    final Object? effectiveTag = _usePlainAudioSourcesWithoutTag ? null : tag;
    if (localFile != null) {
      return AudioSource.file(localFile.path, tag: effectiveTag);
    }
    return AudioSource.uri(Uri.parse(url), tag: effectiveTag);
  }

  /// [builder] is called again on the tag-less retry, so the rebuilt source
  /// really has no MediaItem tags.
  Future<void> _setSourceWithTagFallback(
      Future<AudioSource> Function() builder, {
        int? initialIndex,
      }) async {
    Future<void> attempt() async {
      final AudioSource source = await builder();
      await player
          .setAudioSource(source, initialIndex: initialIndex)
          .timeout(_sourceLoadTimeout);
    }

    try {
      await attempt();
    } catch (e) {
      final String err = e.toString().toLowerCase();
      if (!_usePlainAudioSourcesWithoutTag &&
          (err.contains('lateinitializationerror') ||
              err.contains('justaudiobackground') ||
              err.contains('not initialized') ||
              err.contains('bad state'))) {
        _usePlainAudioSourcesWithoutTag = true;
        await attempt();
      } else {
        rethrow;
      }
    }
  }

  /// IMPORTANT: `player.play()` only completes when playback pauses/finishes.
  /// Awaiting it blocks the caller for the whole Surah, so we fire and forget.
  void _startPlayback() {
    unawaited(
      player.play().catchError((Object e) {
        debugPrint('[PlayError] $e');
      }),
    );
  }

  bool _isInterruptedError(Object e) {
    final String s = e.toString().toLowerCase();
    return s.contains('interrupted') || s.contains('abort');
  }

  bool _looksOffline(Object e) {
    final String s = e.toString().toLowerCase();
    return s.contains('unknownhost') ||
        s.contains('unable to resolve') ||
        s.contains('failed host lookup') ||
        s.contains('socketexception') ||
        s.contains('no address associated') ||
        s.contains('network is unreachable') ||
        s.contains('timeoutexception');
  }

  /// Plays [surahNumber] starting specifically at [ayahNumber] (`1..versesCount`),
  /// with automatic CDN fallback so playback always succeeds when online.
  Future<void> playSurahFromAyah(int surahNumber, int ayahNumber) async {
    await _ensureStorageInitialized();
    final int reqId = ++_playRequestId;
    final QariModel qari = selectedQari.value;
    final SurahMeta surah = QuranAudioData.getSurahByNumber(surahNumber);
    final int safeAyah = ayahNumber.clamp(1, surah.versesCount);

    currentSurah.value = surah;
    currentAyahNumber.value = safeAyah;
    position.value = Duration.zero;
    _notifyReaderOfAyahProgress(surah.number, safeAyah);

    Object? lastError;

    try {
      if (isUrduTarjumaMode.value) {
        await _playAyahPlaylist(
          reqId: reqId,
          qari: qari,
          surah: surah,
          startAyah: safeAyah,
          includeUrduTarjuma: true,
        );
        return;
      }

      // Tier 0: Local Offline File (Music/Noor-Al-Quran/<Qari>/...)
      final File? localFile =
      await _findExistingOfflineSurahFile(qari, surah.number);
      if (reqId != _playRequestId) return;

      if (localFile != null) {
        try {
          await _playSingleFullSurahSource(
            reqId: reqId,
            qari: qari,
            surah: surah,
            startAyah: safeAyah,
            localFile: localFile,
            url: '',
          );
          return;
        } catch (e) {
          if (reqId != _playRequestId || _isInterruptedError(e)) return;
          lastError = e;
          debugPrint('[AudioTier0LocalFallback] $e');
          // Corrupt local file -> continue with streaming tiers.
        }
      }

      // Tier 1 & 2: Primary CDN, then MP3Quran server
      final List<String> streamUrls = <String>[
        qari.getPrimarySurahUrl(surah.number),
        qari.getSurahUrl(surah.number),
      ];
      for (int i = 0; i < streamUrls.length; i++) {
        try {
          await _playSingleFullSurahSource(
            reqId: reqId,
            qari: qari,
            surah: surah,
            startAyah: safeAyah,
            url: streamUrls[i],
          );
          return;
        } catch (e) {
          if (reqId != _playRequestId || _isInterruptedError(e)) return;
          lastError = e;
          debugPrint('[AudioTier${i + 1}Fallback] $e');
        }
      }

      // Tier 3: Ayah-by-Ayah stream (`cdn.islamic.network`)
      await _playAyahPlaylist(
        reqId: reqId,
        qari: qari,
        surah: surah,
        startAyah: safeAyah,
        includeUrduTarjuma: false,
      );
    } catch (e) {
      if (reqId != _playRequestId || _isInterruptedError(e)) return;

      lastError = e;
      debugPrint('[AudioPlaybackFatalError] $lastError');

      final bool offline = _looksOffline(e) ||
          (lastError != null && _looksOffline(lastError));
      Get.snackbar(
        'Playback Error',
        offline
            ? 'Internet connection nahi hai. Internet on karein ya Surah download karein.'
            : 'Audio load nahi ho saki. Dobara koshish karein ya doosra Qari select karein.',
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> _playSingleFullSurahSource({
    required int reqId,
    required QariModel qari,
    required SurahMeta surah,
    required int startAyah,
    File? localFile,
    required String url,
  }) async {
    await _ensureAyahWeightsLoaded(surah.number);
    if (reqId != _playRequestId) return;

    final MediaItem tag = MediaItem(
      id: '${qari.id}_${surah.number}',
      album: 'Noor-Al-Quran • ${qari.style}',
      title:
      '${surah.number}. Surah ${surah.englishName} (${surah.arabicName})',
      artist: qari.name,
    );

    _activePlaybackMode = _PlaybackMode.singleSurahStream;
    _resetUnifiedTimeline();
    isCurrentTrackUrduTarjuma.value = false;

    await _setSourceWithTagFallback(
          () async => _createAudioSource(localFile: localFile, url: url, tag: tag),
    );
    if (reqId != _playRequestId) return;

    // Seek BEFORE play so we never hear Ayah 1 first.
    if (startAyah > 1) {
      await _seekToSpecificAyahInFullSurah(surah.number, startAyah);
      if (reqId != _playRequestId) return;
    }
    _startPlayback();
  }

  /// Builds ONE playlist for the WHOLE Surah (Ayah 1..N, each Arabic [+ Urdu]) and
  /// exposes it as a single unified timeline (position/duration/seekTo).
  Future<void> _playAyahPlaylist({
    required int reqId,
    required QariModel qari,
    required SurahMeta surah,
    required int startAyah,
    required bool includeUrduTarjuma,
  }) async {
    final int perAyah = includeUrduTarjuma ? 2 : 1;
    final int clipCount = surah.versesCount * perAyah;

    _activePlaybackMode = includeUrduTarjuma
        ? _PlaybackMode.ayahByAyahWithUrduTarjuma
        : _PlaybackMode.ayahByAyahArabicOnly;
    _clipsPerAyah = perAyah;
    _clipDurationsMs = List<int>.filled(clipCount, 0);
    _clipExact = List<bool>.filled(clipCount, false);
    _prefixMs = <int>[];
    isCurrentTrackUrduTarjuma.value = false;

    Future<AudioSource> buildPlaylist() async {
      final List<AudioSource> sources = <AudioSource>[];
      for (int ayah = 1; ayah <= surah.versesCount; ayah++) {
        final int globalAyah =
        QuranAudioData.toGlobalAyahNumber(surah.number, ayah);
        final int baseIndex = (ayah - 1) * perAyah;

        // 1. Arabic Tilawat of Ayah
        final File localArabic = _getOfflineAyahFile(qari, globalAyah);
        final bool hasLocalArabic = localArabic.existsSync() &&
            localArabic.lengthSync() > _minAyahFileBytes;
        if (hasLocalArabic) {
          _clipDurationsMs[baseIndex] =
              _estimateMsFromBytes(localArabic.lengthSync(), qari.ayahBitrate);
        }
        final MediaItem arabicTag = MediaItem(
          id: '${qari.id}_ar_$globalAyah',
          album: includeUrduTarjuma
              ? 'Tilawat + Urdu Tarjuma • ${surah.englishName}'
              : 'Noor-Al-Quran • ${surah.englishName}',
          title: 'Surah ${surah.englishName} • Ayah $ayah (Tilawat)',
          artist: qari.name,
        );
        sources.add(
          _createAudioSource(
            localFile: hasLocalArabic ? localArabic : null,
            url: qari.getAyahUrl(globalAyah),
            tag: arabicTag,
          ),
        );

        // 2. Urdu Tarjuma of Ayah (PTV Voice) when enabled
        if (includeUrduTarjuma) {
          final File localUrdu = _getOfflineUrduAyahFile(globalAyah);
          final bool hasLocalUrdu = localUrdu.existsSync() &&
              localUrdu.lengthSync() > _minAyahFileBytes;
          if (hasLocalUrdu) {
            _clipDurationsMs[baseIndex + 1] = _estimateMsFromBytes(
                localUrdu.lengthSync(), _urduClipBitrateKbps);
          }
          final MediaItem urduTag = MediaItem(
            id: 'ur_khan_$globalAyah',
            album: 'Tilawat + Urdu Tarjuma • ${surah.englishName}',
            title: 'Surah ${surah.englishName} • Ayah $ayah (اردو ترجمہ)',
            artist: 'Urdu Translation (Shamshad Ali Khan)',
          );
          sources.add(
            _createAudioSource(
              localFile: hasLocalUrdu ? localUrdu : null,
              url: QuranAudioData.getUrduTarjumaAyahUrl(globalAyah),
              tag: urduTag,
            ),
          );
        }
      }

      return ConcatenatingAudioSource(
        useLazyPreparation: true,
        children: sources,
      );
    }

    final int initialIndex = (startAyah - 1) * perAyah;
    await _setSourceWithTagFallback(buildPlaylist, initialIndex: initialIndex);
    if (reqId != _playRequestId) return;

    _recomputeUnifiedTimeline();
    _startPlayback();

    // Background: download remaining clips + read their exact durations so the
    // unified seekbar becomes accurate (and the Surah works offline next time).
    unawaited(
      _prefetchPlaylistClips(
        reqId: reqId,
        qari: qari,
        surah: surah,
        startAyah: startAyah,
        perAyah: perAyah,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Unified timeline
  // ---------------------------------------------------------------------------

  void _resetUnifiedTimeline() {
    _timelineRefreshTimer?.cancel();
    _clipsPerAyah = 1;
    _clipDurationsMs = <int>[];
    _clipExact = <bool>[];
    _prefixMs = <int>[];
  }

  int _estimateMsFromBytes(int bytes, int bitrateKbps) {
    if (bitrateKbps <= 0) return 0;
    return (bytes * 8) ~/ bitrateKbps; // bytes*8 bits / (kbps*1000) * 1000 ms
  }

  void _setClipDuration(int index, int ms, {required bool exact}) {
    if (index < 0 || index >= _clipDurationsMs.length || ms <= 0) return;
    _clipDurationsMs[index] = ms;
    if (exact) _clipExact[index] = true;
    _scheduleTimelineRefresh();
  }

  void _scheduleTimelineRefresh() {
    if (_timelineRefreshTimer?.isActive ?? false) return;
    _timelineRefreshTimer = Timer(const Duration(milliseconds: 400), () {
      if (_isAyahPlaylistMode) _recomputeUnifiedTimeline();
    });
  }

  /// Unknown clips use the average of known clips of the same kind
  /// (Arabic / Urdu) so the total stays a reasonable estimate until all
  /// durations are discovered.
  void _recomputeUnifiedTimeline() {
    final int n = _clipDurationsMs.length;
    if (n == 0) return;

    int arSum = 0, arCnt = 0, urSum = 0, urCnt = 0;
    for (int i = 0; i < n; i++) {
      final int d = _clipDurationsMs[i];
      if (d <= 0) continue;
      final bool isUrdu = _clipsPerAyah == 2 && i.isOdd;
      if (isUrdu) {
        urSum += d;
        urCnt++;
      } else {
        arSum += d;
        arCnt++;
      }
    }
    final int arAvg = arCnt > 0 ? arSum ~/ arCnt : 7000;
    final int urAvg = urCnt > 0 ? urSum ~/ urCnt : 8000;

    final List<int> prefix = List<int>.filled(n + 1, 0);
    for (int i = 0; i < n; i++) {
      int d = _clipDurationsMs[i];
      if (d <= 0) {
        d = (_clipsPerAyah == 2 && i.isOdd) ? urAvg : arAvg;
      }
      prefix[i + 1] = prefix[i] + d;
    }
    _prefixMs = prefix;
    duration.value = Duration(milliseconds: prefix[n]);
  }

  Future<void> _prefetchPlaylistClips({
    required int reqId,
    required QariModel qari,
    required SurahMeta surah,
    required int startAyah,
    required int perAyah,
  }) async {
    // Start from where the user is listening, then wrap around to the beginning.
    final List<int> order = <int>[
      for (int a = startAyah; a <= surah.versesCount; a++) a,
      for (int a = 1; a < startAyah; a++) a,
    ];
    int cursor = 0;
    int consecutiveFailures = 0;

    Future<void> worker() async {
      while (reqId == _playRequestId && consecutiveFailures < 6) {
        if (cursor >= order.length) return;
        final int ayah = order[cursor++];
        final int globalAyah =
        QuranAudioData.toGlobalAyahNumber(surah.number, ayah);

        for (int k = 0; k < perAyah; k++) {
          if (reqId != _playRequestId) return;
          final bool isUrdu = k == 1;
          final File file = isUrdu
              ? _getOfflineUrduAyahFile(globalAyah)
              : _getOfflineAyahFile(qari, globalAyah);
          final String url = isUrdu
              ? QuranAudioData.getUrduTarjumaAyahUrl(globalAyah)
              : qari.getAyahUrl(globalAyah);

          try {
            if (!await file.exists() ||
                await file.length() <= _minAyahFileBytes) {
              await file.parent.create(recursive: true);
              await _downloadToFile(url, file, minBytes: _minAyahFileBytes);
            }
            final Uint8List bytes = await file.readAsBytes();
            final int ms = _parseMp3DurationMs(bytes) ??
                _estimateMsFromBytes(
                  bytes.length,
                  isUrdu ? _urduClipBitrateKbps : qari.ayahBitrate,
                );
            if (reqId != _playRequestId) return;
            _setClipDuration((ayah - 1) * perAyah + k, ms, exact: true);
            consecutiveFailures = 0;
          } catch (e) {
            consecutiveFailures++;
            debugPrint('[PrefetchClipFailed] ayah $ayah: $e');
          }
        }
      }
    }

    await Future.wait(
      List<Future<void>>.generate(_prefetchWorkers, (_) => worker()),
    );
    if (reqId == _playRequestId && _isAyahPlaylistMode) {
      _recomputeUnifiedTimeline();
    }
  }

  // --- MP3 frame parser (exact duration, no ffmpeg needed) -------------------
  static const List<int> _mp3BitratesV1 = <int>[
    0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320
  ];
  static const List<int> _mp3BitratesV2 = <int>[
    0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160
  ];
  static const List<int> _mp3SampleRatesV1 = <int>[44100, 48000, 32000];

  /// Walks MP3 (Layer III) frames and returns the exact duration in ms.
  int? _parseMp3DurationMs(Uint8List b) {
    int pos = 0;
    if (b.length > 10 && b[0] == 0x49 && b[1] == 0x44 && b[2] == 0x33) {
      final int size = ((b[6] & 0x7F) << 21) |
      ((b[7] & 0x7F) << 14) |
      ((b[8] & 0x7F) << 7) |
      (b[9] & 0x7F);
      pos = 10 + size;
    }

    int totalSamples = 0;
    int sampleRate = 0;
    int frames = 0;

    while (pos + 4 <= b.length) {
      if (b[pos] != 0xFF || (b[pos + 1] & 0xE0) != 0xE0) {
        pos++;
        continue;
      }
      final int verBits = (b[pos + 1] >> 3) & 3; // 3=MPEG1, 2=MPEG2, 0=MPEG2.5
      final int layerBits = (b[pos + 1] >> 1) & 3; // 1 = Layer III
      final int brIdx = (b[pos + 2] >> 4) & 0xF;
      final int srIdx = (b[pos + 2] >> 2) & 3;
      final int pad = (b[pos + 2] >> 1) & 1;
      if (verBits == 1 || layerBits != 1 || brIdx == 0 || brIdx == 15 || srIdx == 3) {
        pos++;
        continue;
      }

      final bool mpeg1 = verBits == 3;
      final int bitrate = (mpeg1 ? _mp3BitratesV1 : _mp3BitratesV2)[brIdx] * 1000;
      int sr = _mp3SampleRatesV1[srIdx];
      if (verBits == 2) {
        sr ~/= 2;
      } else if (verBits == 0) {
        sr ~/= 4;
      }
      final int frameLen = (mpeg1 ? 144 : 72) * bitrate ~/ sr + pad;
      if (frameLen < 24 || pos + frameLen > b.length) break;

      // Skip the Xing/Info metadata frame (it carries no audio).
      if (frames == 0) {
        final bool mono = ((b[pos + 3] >> 6) & 3) == 3;
        final int tagOffset = mpeg1 ? (mono ? 21 : 36) : (mono ? 13 : 21);
        if (pos + tagOffset + 4 <= b.length) {
          final String tag = String.fromCharCodes(
              b.sublist(pos + tagOffset, pos + tagOffset + 4));
          if (tag == 'Xing' || tag == 'Info') {
            pos += frameLen;
            frames = -1; // mark "first frame handled"
            continue;
          }
        }
      }

      if (frames < 0) frames = 0;
      if (sampleRate == 0) sampleRate = sr;
      totalSamples += mpeg1 ? 1152 : 576;
      frames++;
      pos += frameLen;
    }

    if (frames <= 0 || sampleRate <= 0) return null;
    return (totalSamples * 1000) ~/ sampleRate;
  }

  // ---------------------------------------------------------------------------
  // Ayah tracking inside a full-Surah MP3
  // ---------------------------------------------------------------------------

  /// Loads Arabic text character weights per Ayah so full-Surah MP3 playback
  /// accurately tracks and seeks to individual Ayahs.
  Future<void> _ensureAyahWeightsLoaded(int surahNumber) async {
    if (_surahAyahWeightBoundaries.containsKey(surahNumber)) return;
    try {
      final List<QuranAyahModel> ayahs =
      await _quranRepo.getSurahAyahs(surahNumber);
      if (ayahs.isEmpty) return;

      int totalChars = 0;
      final List<int> weights = <int>[];
      for (final QuranAyahModel ay in ayahs) {
        final int w = ay.arabicText.trim().length.clamp(12, 2000);
        weights.add(w);
        totalChars += w;
      }

      if (totalChars <= 0) return;

      final List<double> cumulative = <double>[];
      int running = 0;
      for (final int w in weights) {
        running += w;
        cumulative.add(running / totalChars);
      }
      _surahAyahWeightBoundaries[surahNumber] = cumulative;
    } catch (_) {}
  }

  void _syncFullSurahPositionToAyah({
    required int surahNumber,
    required int posMs,
    required int durMs,
  }) {
    final SurahMeta surah = QuranAudioData.getSurahByNumber(surahNumber);
    final double fraction = (posMs / durMs).clamp(0.0, 0.9999);
    int resolvedAyah = 1;

    final List<double>? boundaries = _surahAyahWeightBoundaries[surahNumber];
    if (boundaries != null && boundaries.length == surah.versesCount) {
      for (int i = 0; i < boundaries.length; i++) {
        if (fraction <= boundaries[i]) {
          resolvedAyah = i + 1;
          break;
        }
      }
    } else {
      resolvedAyah = (fraction * surah.versesCount)
          .floor()
          .clamp(0, surah.versesCount - 1) +
          1;
    }

    if (currentAyahNumber.value != resolvedAyah) {
      currentAyahNumber.value = resolvedAyah;
      _notifyReaderOfAyahProgress(surahNumber, resolvedAyah);
    }
  }

  Future<void> _seekToSpecificAyahInFullSurah(
      int surahNumber,
      int ayahNumber,
      ) async {
    Duration? total = player.duration;
    if (total == null || total.inMilliseconds <= 0) {
      try {
        total = await player.durationStream
            .firstWhere((Duration? d) => d != null && d.inMilliseconds > 0)
            .timeout(const Duration(seconds: 3));
      } catch (_) {
        total = player.duration;
      }
    }
    if (total == null || total.inMilliseconds <= 0) return;

    final SurahMeta surah = QuranAudioData.getSurahByNumber(surahNumber);
    final int safeAyah = ayahNumber.clamp(1, surah.versesCount);
    double startFraction = 0.0;

    if (safeAyah > 1) {
      final List<double>? boundaries = _surahAyahWeightBoundaries[surahNumber];
      if (boundaries != null && boundaries.length >= safeAyah - 1) {
        startFraction = boundaries[safeAyah - 2];
      } else {
        startFraction = (safeAyah - 1) / surah.versesCount;
      }
    }

    final int targetMs = (total.inMilliseconds * startFraction).round();
    await player.seek(Duration(milliseconds: targetMs));
  }

  void _notifyReaderOfAyahProgress(int surahNumber, int ayahNumber) {
    if (Get.isRegistered<QuranReaderController>()) {
      Get.find<QuranReaderController>()
          .onAudioAyahChanged(surahNumber, ayahNumber);
    }
  }

  // ---------------------------------------------------------------------------
  // Transport controls
  // ---------------------------------------------------------------------------

  Future<void> togglePlayPause() async {
    if (player.playing) {
      await player.pause();
    } else {
      // If nothing is loaded yet, start the current/first Surah instead.
      if (player.audioSource == null) {
        await playSurahFromAyah(
          currentSurah.value?.number ?? 1,
          currentAyahNumber.value,
        );
        return;
      }
      _startPlayback();
    }
  }

  /// Full-Surah mode: next Surah. Ayah / Urdu Tarjuma mode: next Ayah.
  Future<void> playNext() async {
    final SurahMeta? current = currentSurah.value;
    if (current == null) return;

    if (_isAyahPlaylistMode && currentAyahNumber.value < current.versesCount) {
      await seekToAyah(currentAyahNumber.value + 1);
      return;
    }
    if (current.number < 114) {
      await playSurahFromAyah(current.number + 1, 1);
    }
  }

  /// Full-Surah mode: previous Surah. Ayah / Urdu Tarjuma mode: previous Ayah.
  Future<void> playPrevious() async {
    final SurahMeta? current = currentSurah.value;
    if (current == null) return;

    if (_isAyahPlaylistMode && currentAyahNumber.value > 1) {
      await seekToAyah(currentAyahNumber.value - 1);
      return;
    }
    if (current.number > 1) {
      await playSurahFromAyah(current.number - 1, 1);
    }
  }

  /// Jumps directly to [ayah] of the current Surah (works in every mode).
  Future<void> seekToAyah(int ayah) async {
    final SurahMeta? surah = currentSurah.value;
    if (surah == null) return;
    final int safe = ayah.clamp(1, surah.versesCount);

    if (_isAyahPlaylistMode) {
      await player.seek(Duration.zero, index: (safe - 1) * _clipsPerAyah);
    } else {
      await _seekToSpecificAyahInFullSurah(surah.number, safe);
    }
    currentAyahNumber.value = safe;
    _notifyReaderOfAyahProgress(surah.number, safe);
  }

  /// Seeks on the unified timeline. In Ayah / Urdu Tarjuma mode the target is
  /// mapped to the right clip + offset, so the user can skip anywhere in the Surah.
  Future<void> seekTo(Duration target) async {
    if (!_isAyahPlaylistMode || _prefixMs.length < 2) {
      await player.seek(target);
      return;
    }

    final int total = _prefixMs.last;
    final int ms = target.inMilliseconds.clamp(0, total > 0 ? total : 0);

    int idx = _prefixMs.length - 2;
    for (int i = 0; i < _prefixMs.length - 1; i++) {
      if (ms < _prefixMs[i + 1]) {
        idx = i;
        break;
      }
    }

    final int clipLen = _prefixMs[idx + 1] - _prefixMs[idx];
    int offset = ms - _prefixMs[idx];
    if (offset > clipLen - 150) offset = (clipLen - 150).clamp(0, clipLen);
    if (offset < 0) offset = 0;

    position.value = Duration(milliseconds: ms);
    await player.seek(Duration(milliseconds: offset), index: idx);
  }

  Future<void> cycleSpeed() async {
    const List<double> speeds = <double>[1.0, 1.25, 1.5, 0.75];
    final int nextIdx =
        (speeds.indexOf(playbackSpeed.value) + 1) % speeds.length;
    playbackSpeed.value = speeds[nextIdx];
    await player.setSpeed(playbackSpeed.value);
  }

  // ---------------------------------------------------------------------------
  // Downloads
  // ---------------------------------------------------------------------------

  /// Downloads [url] into a hidden temp file first, validates size, then renames
  /// to [target]. A half-finished download can therefore never be played/listed.
  Future<void> _downloadToFile(
      String url,
      File target, {
        int minBytes = _minSurahFileBytes,
        void Function(int received, int total)? onProgress,
      }) async {
    final File temp = _tempFileFor(target);
    try {
      if (await temp.exists()) await temp.delete();
      await _dio.download(url, temp.path, onReceiveProgress: onProgress);

      final int len = await temp.length();
      if (len < minBytes) {
        throw Exception('Downloaded file too small ($len bytes) from $url');
      }
      if (await target.exists()) await target.delete();
      await temp.rename(target.path);
    } catch (_) {
      if (await temp.exists()) {
        try {
          await temp.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  /// Downloads the Surah MP3 into `Music/Noor-Al-Quran/<Qari>/` with automatic CDN fallback.
  /// Returns `true` on success.
  Future<bool> downloadSurah(
      SurahMeta surah, {
        bool showSnackbar = true,
      }) async {
    await _ensureStorageInitialized();
    final QariModel qari = selectedQari.value;
    final String key = _key(qari.id, surah.number);
    if (downloadProgress.containsKey(key)) return false;
    if (downloadedKeys.contains(key)) return true;

    final Directory qariDir = _getQariDirectory(qari);
    if (!await qariDir.exists()) {
      await qariDir.create(recursive: true);
    }

    final File targetFile = _getPublicSurahFile(qari, surah.number);
    downloadProgress[key] = 0.0;

    void onProgress(int received, int total) {
      if (total > 0) {
        downloadProgress[key] = received / total;
      }
    }

    try {
      try {
        await _downloadToFile(
          qari.getPrimarySurahUrl(surah.number),
          targetFile,
          onProgress: onProgress,
        );
      } catch (e) {
        debugPrint('[DownloadPrimaryFailed] $e');
        await _downloadToFile(
          qari.getSurahUrl(surah.number),
          targetFile,
          onProgress: onProgress,
        );
      }

      if (isUrduTarjumaMode.value) {
        await _downloadAyahAndUrduClipsForSurah(qari, surah);
      }

      downloadProgress.remove(key);
      downloadedKeys.add(key);

      if (showSnackbar) {
        Get.snackbar(
          'Saved to ${savedFolderDisplayPath.value}',
          'Surah ${surah.englishName} (${qari.name}) offline aur Music Player mein ready hai.',
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 3),
        );
      }
      return true;
    } catch (e) {
      debugPrint('[DownloadFailed] $e');
      downloadProgress.remove(key);
      if (showSnackbar) {
        Get.snackbar(
          'Download Failed',
          _looksOffline(e)
              ? 'Internet connection nahi hai.'
              : 'Download mukammal nahi ho saka. Dobara koshish karein.',
          snackPosition: SnackPosition.BOTTOM,
        );
      }
      return false;
    }
  }

  Future<void> _downloadAyahAndUrduClipsForSurah(
      QariModel qari,
      SurahMeta surah,
      ) async {
    for (int ayah = 1; ayah <= surah.versesCount; ayah++) {
      final int globalAyah =
      QuranAudioData.toGlobalAyahNumber(surah.number, ayah);

      final File arFile = _getOfflineAyahFile(qari, globalAyah);
      if (!await arFile.exists() ||
          await arFile.length() <= _minAyahFileBytes) {
        await arFile.parent.create(recursive: true);
        try {
          await _downloadToFile(
            qari.getAyahUrl(globalAyah),
            arFile,
            minBytes: _minAyahFileBytes,
          );
        } catch (_) {}
      }

      final File urFile = _getOfflineUrduAyahFile(globalAyah);
      if (!await urFile.exists() ||
          await urFile.length() <= _minAyahFileBytes) {
        await urFile.parent.create(recursive: true);
        try {
          await _downloadToFile(
            QuranAudioData.getUrduTarjumaAyahUrl(globalAyah),
            urFile,
            minBytes: _minAyahFileBytes,
          );
        } catch (_) {}
      }
    }
  }

  /// Downloads all remaining Surahs for the selected Qari into `Music/Noor-Al-Quran/<Qari>/`.
  /// Stops early if several downloads fail in a row (e.g. no internet).
  Future<void> downloadAllSurahsForSelectedQari() async {
    if (isBulkDownloading.value) return;
    isBulkDownloading.value = true;
    int consecutiveFailures = 0;
    try {
      for (final SurahMeta surah in QuranAudioData.allSurahs) {
        if (isSurahDownloaded(surah.number)) continue;

        final bool ok = await downloadSurah(surah, showSnackbar: false);
        consecutiveFailures = ok ? 0 : consecutiveFailures + 1;

        if (consecutiveFailures >= 3) {
          Get.snackbar(
            'Download Ruk Gaya',
            'Lagatar 3 downloads fail hue. Internet check karke dobara try karein.',
            snackPosition: SnackPosition.BOTTOM,
          );
          return;
        }
      }
      Get.snackbar(
        'Offline Audio Complete',
        '${selectedQari.value.name} ki tamam Surahs ${savedFolderDisplayPath.value} mein save ho gayin.',
        snackPosition: SnackPosition.BOTTOM,
      );
    } finally {
      isBulkDownloading.value = false;
    }
  }

  Future<void> deleteDownloadedSurah(SurahMeta surah) async {
    final QariModel qari = selectedQari.value;
    final String key = _key(qari.id, surah.number);
    final File? existing =
    await _findExistingOfflineSurahFile(qari, surah.number);

    if (existing != null && await existing.exists()) {
      await existing.delete();
    }
    downloadedKeys.remove(key);
  }

  @override
  void onClose() {
    _timelineRefreshTimer?.cancel();
    for (final StreamSubscription<dynamic> sub in _subscriptions) {
      sub.cancel();
    }
    _subscriptions.clear();
    player.dispose();
    super.onClose();
  }
}