import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../models/qari_model.dart';
import '../models/quran_ayah_model.dart';
import '../repositories/quran_offline_repository.dart';
import '../res/routes/app_routes.dart';
import '../res/services/settings_service.dart';
import 'audio_quran_controller.dart';
import 'base_controller.dart';

/// ViewModel managing the Offline Quran Index (Surahs, 30 Paras with Arba/Nisf/Salasa,
/// 7 Manazil, Bookmarks), offline downloading, and active Surah Mushaf Reader state.
class QuranReaderController extends BaseController {
  final SettingsService settingsService = Get.find<SettingsService>();
  final QuranOfflineRepository _repository = QuranOfflineRepository();

  // Index Tabs: 0 = Surahs (114), 1 = Paras / Juz (30), 2 = Manazil (7), 3 = Bookmarks
  final RxInt activeIndexTab = 0.obs;
  final RxString searchQuery = ''.obs;

  // Offline Storage Tracking
  final RxSet<int> cachedSurahNumbers = <int>{}.obs;
  final RxBool isDownloadingAllQuran = false.obs;
  final RxInt downloadedSurahsCount = 0.obs;

  // Active Surah Reader State
  final Rx<SurahMeta> activeSurah = QuranAudioData.allSurahs.first.obs;
  final RxList<QuranAyahModel> activeAyahs = <QuranAyahModel>[].obs;
  final RxBool isSurahLoading = false.obs;
  final RxInt highlightedAyahNumber = 1.obs;

  /// Quarter labels for each Para (Start, Arba 1/4, Nisf 1/2, Salasa 3/4).
  static const List<({String en, String ar})> paraQuarterLabels =
  <({String en, String ar})>[
    (en: 'Start', ar: 'آغاز'),
    (en: 'Arba (1/4)', ar: 'ربع'),
    (en: 'Nisf (1/2)', ar: 'نصف'),
    (en: 'Salasa (3/4)', ar: 'ثلاثہ'),
  ];

  /// Exact `(surah, ayah)` coordinates for the 4 quarters of each Para (`1`..`30`).
  static const Map<int, List<({int surah, int ayah})>> paraQuarterBoundaries =
  <int, List<({int surah, int ayah})>>{
    1: [(surah: 1, ayah: 1), (surah: 2, ayah: 44), (surah: 2, ayah: 75), (surah: 2, ayah: 106)],
    2: [(surah: 2, ayah: 142), (surah: 2, ayah: 177), (surah: 2, ayah: 203), (surah: 2, ayah: 233)],
    3: [(surah: 2, ayah: 253), (surah: 2, ayah: 272), (surah: 3, ayah: 15), (surah: 3, ayah: 52)],
    4: [(surah: 3, ayah: 93), (surah: 3, ayah: 133), (surah: 3, ayah: 171), (surah: 4, ayah: 1)],
    5: [(surah: 4, ayah: 24), (surah: 4, ayah: 58), (surah: 4, ayah: 88), (surah: 4, ayah: 114)],
    6: [(surah: 4, ayah: 148), (surah: 5, ayah: 1), (surah: 5, ayah: 27), (surah: 5, ayah: 51)],
    7: [(surah: 5, ayah: 82), (surah: 5, ayah: 109), (surah: 6, ayah: 36), (surah: 6, ayah: 74)],
    8: [(surah: 6, ayah: 111), (surah: 6, ayah: 141), (surah: 7, ayah: 1), (surah: 7, ayah: 47)],
    9: [(surah: 7, ayah: 88), (surah: 7, ayah: 142), (surah: 7, ayah: 171), (surah: 8, ayah: 1)],
    10: [(surah: 8, ayah: 41), (surah: 9, ayah: 1), (surah: 9, ayah: 34), (surah: 9, ayah: 60)],
    11: [(surah: 9, ayah: 93), (surah: 9, ayah: 122), (surah: 10, ayah: 26), (surah: 10, ayah: 71)],
    12: [(surah: 11, ayah: 6), (surah: 11, ayah: 41), (surah: 11, ayah: 84), (surah: 12, ayah: 7)],
    13: [(surah: 12, ayah: 53), (surah: 13, ayah: 1), (surah: 13, ayah: 19), (surah: 14, ayah: 10)],
    14: [(surah: 15, ayah: 1), (surah: 15, ayah: 50), (surah: 16, ayah: 1), (surah: 16, ayah: 51)],
    15: [(surah: 17, ayah: 1), (surah: 17, ayah: 50), (surah: 17, ayah: 99), (surah: 18, ayah: 32)],
    16: [(surah: 18, ayah: 75), (surah: 19, ayah: 22), (surah: 19, ayah: 59), (surah: 20, ayah: 55)],
    17: [(surah: 21, ayah: 1), (surah: 21, ayah: 51), (surah: 22, ayah: 1), (surah: 22, ayah: 38)],
    18: [(surah: 23, ayah: 1), (surah: 23, ayah: 75), (surah: 24, ayah: 21), (surah: 24, ayah: 53)],
    19: [(surah: 25, ayah: 21), (surah: 26, ayah: 1), (surah: 26, ayah: 111), (surah: 27, ayah: 1)],
    20: [(surah: 27, ayah: 56), (surah: 28, ayah: 12), (surah: 28, ayah: 51), (surah: 29, ayah: 1)],
    21: [(surah: 29, ayah: 46), (surah: 30, ayah: 31), (surah: 31, ayah: 22), (surah: 33, ayah: 1)],
    22: [(surah: 33, ayah: 31), (surah: 34, ayah: 1), (surah: 34, ayah: 24), (surah: 35, ayah: 15)],
    23: [(surah: 36, ayah: 28), (surah: 37, ayah: 22), (surah: 37, ayah: 145), (surah: 38, ayah: 52)],
    24: [(surah: 39, ayah: 32), (surah: 40, ayah: 1), (surah: 40, ayah: 41), (surah: 41, ayah: 9)],
    25: [(surah: 41, ayah: 47), (surah: 42, ayah: 27), (surah: 43, ayah: 24), (surah: 45, ayah: 1)],
    26: [(surah: 46, ayah: 1), (surah: 47, ayah: 10), (surah: 48, ayah: 1), (surah: 49, ayah: 1)],
    27: [(surah: 51, ayah: 31), (surah: 53, ayah: 26), (surah: 55, ayah: 1), (surah: 57, ayah: 1)],
    28: [(surah: 58, ayah: 1), (surah: 59, ayah: 11), (surah: 61, ayah: 1), (surah: 65, ayah: 1)],
    29: [(surah: 67, ayah: 1), (surah: 69, ayah: 1), (surah: 72, ayah: 1), (surah: 75, ayah: 1)],
    30: [(surah: 78, ayah: 1), (surah: 82, ayah: 1), (surah: 87, ayah: 1), (surah: 94, ayah: 1)],
  };

  /// Metadata for the 7 Manazil of the Holy Quran.
  static const List<({int number, String title, String rangeLabel, int startSurah, int endSurah})>
  allManazil =
  <({int number, String title, String rangeLabel, int startSurah, int endSurah})>[
    (number: 1, title: 'Manzil 1', rangeLabel: 'Al-Fatihah – An-Nisa', startSurah: 1, endSurah: 4),
    (number: 2, title: 'Manzil 2', rangeLabel: 'Al-Ma\'idah – At-Tawbah', startSurah: 5, endSurah: 9),
    (number: 3, title: 'Manzil 3', rangeLabel: 'Yunus – An-Nahl', startSurah: 10, endSurah: 16),
    (number: 4, title: 'Manzil 4', rangeLabel: 'Al-Isra – Al-Furqan', startSurah: 17, endSurah: 25),
    (number: 5, title: 'Manzil 5', rangeLabel: 'Ash-Shu\'ara – Ya-Sin', startSurah: 26, endSurah: 36),
    (number: 6, title: 'Manzil 6', rangeLabel: 'As-Saffat – Al-Hujurat', startSurah: 37, endSurah: 49),
    (number: 7, title: 'Manzil 7', rangeLabel: 'Qaf – An-Nas', startSurah: 50, endSurah: 114),
  ];

  @override
  void onInit() {
    super.onInit();
    refreshOfflineCacheStatus();
  }

  /// Returns the Manzil number (`1`..`7`) containing [surahNumber].
  int getManzilForSurah(int surahNumber) {
    for (final m in allManazil) {
      if (surahNumber >= m.startSurah && surahNumber <= m.endSurah) {
        return m.number;
      }
    }
    return 1;
  }

  /// Returns the active Para quarter label (`آغاز`, `ربع`, `نصف`, or `ثلاثہ`)
  /// for the given [ayah] based on its position within its Juz.
  String getParaQuarterArabicLabel(QuranAyahModel ayah) {
    final List<({int surah, int ayah})>? quarters =
    paraQuarterBoundaries[ayah.juz];
    if (quarters == null || quarters.length < 4) {
      return 'آغاز';
    }

    int activeQuarter = 0;
    for (int i = 0; i < quarters.length; i++) {
      final ({int surah, int ayah}) q = quarters[i];
      if (ayah.surahNumber > q.surah ||
          (ayah.surahNumber == q.surah && ayah.numberInSurah >= q.ayah)) {
        activeQuarter = i;
      }
    }
    return paraQuarterLabels[activeQuarter].ar;
  }

  /// Scans local disk to update which Surahs (`1`..`114`) are available offline.
  Future<void> refreshOfflineCacheStatus() async {
    final Set<int> cached = await _repository.getCachedSurahNumbers();
    cachedSurahNumbers.assignAll(cached);
    downloadedSurahsCount.value = cached.length;
  }

  /// Filtered 114 Surahs matching the current [searchQuery].
  List<SurahMeta> get filteredSurahs {
    final String q = searchQuery.value.trim().toLowerCase();
    if (q.isEmpty) return QuranAudioData.allSurahs;
    return QuranAudioData.allSurahs.where((SurahMeta s) {
      return s.englishName.toLowerCase().contains(q) ||
          s.arabicName.contains(q) ||
          s.number.toString() == q ||
          s.revelationLabel.toLowerCase().contains(q);
    }).toList();
  }

  /// Filtered 30 Paras (Juz) matching the current [searchQuery].
  List<ParaMeta> get filteredParas {
    final String q = searchQuery.value.trim().toLowerCase();
    if (q.isEmpty) return QuranAudioData.allParas;
    return QuranAudioData.allParas.where((ParaMeta p) {
      return p.englishName.toLowerCase().contains(q) ||
          p.arabicName.contains(q) ||
          p.number.toString() == q;
    }).toList();
  }

  /// Opens a Para (`1`..`30`) at the requested quarter (`0`=Start, `1`=Arba, `2`=Nisf, `3`=Salasa).
  Future<void> openParaQuarter({
    required int paraNumber,
    int quarterIndex = 0,
  }) async {
    final int safePara = paraNumber.clamp(1, 30);
    final int safeQuarter = quarterIndex.clamp(0, 3);
    final List<({int surah, int ayah})>? boundaries =
    paraQuarterBoundaries[safePara];

    if (boundaries != null && boundaries.length > safeQuarter) {
      final ({int surah, int ayah}) target = boundaries[safeQuarter];
      await openSurah(surahNumber: target.surah, initialAyah: target.ayah);
    }
  }

  /// Opens the starting Surah of the specified Manzil (`1`..`7`).
  Future<void> openManzil(int manzilNumber) async {
    final int safeIndex = (manzilNumber - 1).clamp(0, allManazil.length - 1);
    final int startSurah = allManazil[safeIndex].startSurah;
    await openSurah(surahNumber: startSurah, initialAyah: 1);
  }

  /// Downloads all uncached Surahs in parallel batches of 5 so the entire
  /// 114-Surah Quran Majeed can be read offline anywhere.
  Future<void> downloadCompleteQuranOffline() async {
    if (isDownloadingAllQuran.value) return;

    await refreshOfflineCacheStatus();
    final List<int> missing = <int>[
      for (int i = 1; i <= 114; i++)
        if (!cachedSurahNumbers.contains(i)) i,
    ];

    if (missing.isEmpty) {
      Get.snackbar(
        'Offline Quran Ready',
        'Complete Quran Majeed (all 114 Surahs) is already saved offline.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }

    isDownloadingAllQuran.value = true;
    try {
      const int batchSize = 5;
      for (int i = 0; i < missing.length; i += batchSize) {
        final List<int> batch = missing.sublist(
          i,
          (i + batchSize).clamp(0, missing.length),
        );
        await Future.wait(
          batch.map((int surahNum) => _repository.getSurahAyahs(surahNum)),
        );
        await refreshOfflineCacheStatus();
      }

      if (downloadedSurahsCount.value == 114) {
        Get.snackbar(
          'Download Complete',
          'All 114 Surahs are now available for 100% offline reading.',
          snackPosition: SnackPosition.BOTTOM,
        );
      } else {
        Get.snackbar(
          'Partial Download',
          '${downloadedSurahsCount.value}/114 Surahs saved. Check internet and tap again to finish.',
          snackPosition: SnackPosition.BOTTOM,
        );
      }
    } finally {
      isDownloadingAllQuran.value = false;
    }
  }

  /// Opens [SurahReaderScreen] for [surahNumber] and scrolls to [initialAyah].
  Future<void> openSurah({
    required int surahNumber,
    int initialAyah = 1,
  }) async {
    final SurahMeta target = QuranAudioData.getSurahByNumber(surahNumber);
    activeSurah.value = target;
    highlightedAyahNumber.value = initialAyah;

    if (Get.currentRoute != AppRoutes.surahReader) {
      Get.toNamed(AppRoutes.surahReader);
    }

    await loadSurahContent(target.number, targetAyah: initialAyah);
  }

  /// Loads Ayahs for [surahNumber] from offline storage or network and persists Last Read.
  Future<void> loadSurahContent(
      int surahNumber, {
        int targetAyah = 1,
        bool forceRefresh = false,
      }) async {
    isSurahLoading.value = true;
    try {
      final List<QuranAyahModel> ayahs = await _repository.getSurahAyahs(
        surahNumber,
        forceRefresh: forceRefresh,
      );
      activeAyahs.assignAll(ayahs);
      await refreshOfflineCacheStatus();

      if (ayahs.isNotEmpty) {
        final int safeAyah = targetAyah.clamp(1, ayahs.length);
        highlightedAyahNumber.value = safeAyah;
        final QuranAyahModel ay = ayahs[safeAyah - 1];
        await settingsService.saveLastReadPosition(
          surahId: surahNumber,
          ayahNumber: safeAyah,
          pageNumber: ay.page,
        );
      }
    } finally {
      isSurahLoading.value = false;
    }
  }

  /// Marks a specific Ayah as the user's current reading position.
  Future<void> markAyahAsLastRead(QuranAyahModel ayah) async {
    highlightedAyahNumber.value = ayah.numberInSurah;
    await settingsService.saveLastReadPosition(
      surahId: ayah.surahNumber,
      ayahNumber: ayah.numberInSurah,
      pageNumber: ayah.page,
    );
  }

  /// Called automatically by [AudioQuranController] during playback so the active Ayah
  /// highlights and auto-tracks in real time.
  void onAudioAyahChanged(int surahNumber, int ayahNumber) {
    if (activeSurah.value.number != surahNumber) {
      // If continuous playback moved to the next Surah while reader is open, load it seamlessly
      if (Get.currentRoute == AppRoutes.surahReader) {
        final SurahMeta nextMeta = QuranAudioData.getSurahByNumber(surahNumber);
        activeSurah.value = nextMeta;
        loadSurahContent(surahNumber, targetAyah: ayahNumber);
      }
      return;
    }

    if (activeAyahs.isEmpty) {
      highlightedAyahNumber.value = ayahNumber;
      return;
    }

    final int safeAyah = ayahNumber.clamp(1, activeAyahs.length);
    if (highlightedAyahNumber.value != safeAyah) {
      highlightedAyahNumber.value = safeAyah;
      final QuranAyahModel ay = activeAyahs[safeAyah - 1];
      settingsService.saveLastReadPosition(
        surahId: surahNumber,
        ayahNumber: safeAyah,
        pageNumber: ay.page,
      );
    }
  }

  /// Starts audio recitation directly from the clicked [ayah].
  Future<void> playFromAyah(QuranAyahModel ayah) async {
    await markAyahAsLastRead(ayah);
    if (Get.isRegistered<AudioQuranController>()) {
      await Get.find<AudioQuranController>()
          .playSurahFromAyah(ayah.surahNumber, ayah.numberInSurah);
    }
  }

  /// Starts audio recitation directly from [ayahNumber] in the active Surah.
  Future<void> playAyahNumber(int ayahNumber) async {
    final int safeAyah = ayahNumber.clamp(1, activeSurah.value.versesCount);
    highlightedAyahNumber.value = safeAyah;
    if (Get.isRegistered<AudioQuranController>()) {
      await Get.find<AudioQuranController>()
          .playSurahFromAyah(activeSurah.value.number, safeAyah);
    }
  }

  /// Toggles PTV-style Tilawat + Urdu Tarjuma audio mode from the reader.
  Future<void> toggleUrduTarjumaAudio() async {
    if (Get.isRegistered<AudioQuranController>()) {
      await Get.find<AudioQuranController>().toggleUrduTarjumaMode();
    }
  }

  /// Plays audio recitation of the active Surah starting from the currently highlighted Ayah.
  Future<void> playActiveSurahAudio() async {
    if (Get.isRegistered<AudioQuranController>()) {
      final AudioQuranController audioCtrl = Get.find<AudioQuranController>();
      await audioCtrl.playSurahFromAyah(
        activeSurah.value.number,
        highlightedAyahNumber.value,
      );
    }
  }
}