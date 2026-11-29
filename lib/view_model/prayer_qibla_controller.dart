import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:get/get.dart';
import '../models/masnoon_dua_model.dart';
import '../models/prayer_timing_model.dart';
import '../repositories/prayer_location_repository.dart';
import '../res/services/settings_service.dart';

/// Controller managing:
/// - Persistent location (kept locked until user taps refresh/change)
/// - Prayer schedule (Fajr, Sunrise, Dhuhr, Asr, Maghrib, Sunset, Isha) + countdown
/// - Prayer transition notifications when a prayer window begins
/// - Qibla bearing calculation & compass sensor heading
/// - Calendar year/month selector + live Hijri date mapping (no -1/0/+1 buttons)
class PrayerQiblaController extends GetxController {
  final PrayerLocationRepository _repository;
  final SettingsService _settings;

  PrayerQiblaController({
    PrayerLocationRepository? repository,
    SettingsService? settingsService,
  })  : _repository = repository ?? PrayerLocationRepository(),
        _settings = settingsService ?? Get.find<SettingsService>();

  final FlutterLocalNotificationsPlugin _notifications =
  FlutterLocalNotificationsPlugin();

  // Location & Prayer State
  final Rx<SavedLocationData> savedLocation = const SavedLocationData(
    city: 'Sargodha',
    country: 'Pakistan',
    countryCode: 'PK',
    latitude: 32.0836,
    longitude: 72.6711,
  ).obs;

  final Rxn<PrayerScheduleData> prayerSchedule = Rxn<PrayerScheduleData>();
  final RxBool isLoadingPrayer = false.obs;
  final RxString prayerError = ''.obs;
  final RxString nextPrayerLabel = 'Asr'.obs;
  final RxString nextPrayerCountdown = '--:--:--'.obs;
  final RxString lastTriggeredPrayerKey = ''.obs;

  // Calendar Year/Month + Live Hijri State
  final RxInt selectedCalendarYear = DateTime.now().year.obs;
  final RxInt selectedCalendarMonth = DateTime.now().month.obs;
  final RxBool isLoadingCalendar = false.obs;
  final RxMap<int, CalendarDayPair> monthlyHijriMap =
      <int, CalendarDayPair>{}.obs;

  // Qibla Compass State
  final RxDouble compassHeading = 0.0.obs;
  final RxBool hasCompassSensor = true.obs;
  StreamSubscription<CompassEvent>? _compassSub;
  Timer? _countdownTimer;

  /// Date for which the prayer schedule was last requested.
  /// Used to refresh the timings automatically after midnight.
  DateTime? _scheduleRequestedFor;

  // Tasbih Counter State
  final RxInt tasbihCount = 0.obs;
  final RxInt tasbihTarget = 33.obs;
  final RxString activeZikrArabic = 'سُبْحَانَ اللَّهِ'.obs;
  final RxString activeZikrUrdu = 'اللہ پاک ہے'.obs;

  List<MasnoonDuaModel> get masnoonDuas => _repository.getOfflineMasnoonDuas();

  /// Bearing from saved location to Kaaba (21.4225° N, 39.8262° E) in degrees.
  double get qiblaBearingDegrees {
    const double kaabaLat = 21.422487 * math.pi / 180.0;
    const double kaabaLon = 39.826206 * math.pi / 180.0;
    final double lat1 = savedLocation.value.latitude * math.pi / 180.0;
    final double lon1 = savedLocation.value.longitude * math.pi / 180.0;
    final double dLon = kaabaLon - lon1;

    final double y = math.sin(dLon) * math.cos(kaabaLat);
    final double x = math.cos(lat1) * math.sin(kaabaLat) -
        math.sin(lat1) * math.cos(kaabaLat) * math.cos(dLon);
    final double deg = math.atan2(y, x) * 180.0 / math.pi;
    return (deg + 360.0) % 360.0;
  }

  /// Distance from saved location to Kaaba in kilometers.
  double get distanceToKaabaKm {
    const double kaabaLat = 21.422487;
    const double kaabaLon = 39.826206;
    const double rKm = 6371.0;

    final double dLat =
        (kaabaLat - savedLocation.value.latitude) * math.pi / 180.0;
    final double dLon =
        (kaabaLon - savedLocation.value.longitude) * math.pi / 180.0;
    final double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(savedLocation.value.latitude * math.pi / 180.0) *
            math.cos(kaabaLat * math.pi / 180.0) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return rKm * c;
  }

  @override
  void onInit() {
    super.onInit();
    _initNotifications();
    _loadPersistedLocationAndSchedule();
    _startCompassListener();
    _startCountdownTicker();
    loadCalendarMonth(
      year: selectedCalendarYear.value,
      month: selectedCalendarMonth.value,
    );
  }

  @override
  void onClose() {
    _compassSub?.cancel();
    _countdownTimer?.cancel();
    super.onClose();
  }

  Future<void> _initNotifications() async {
    const AndroidInitializationSettings androidInit =
    AndroidInitializationSettings('@mipmap/ic_launcher');
    const DarwinInitializationSettings iosInit = DarwinInitializationSettings();
    const InitializationSettings initSettings = InitializationSettings(
      android: androidInit,
      iOS: iosInit,
    );
    try {
      await _notifications.initialize(settings: initSettings);
    } catch (e) {
      debugPrint('[PrayerQiblaController] Notification init: $e');
    }
  }

  Future<void> showPrayerEnteredNotification(String prayerName) async {
    if (!_settings.isPrayerNotifyEnabled(prayerName)) return;

    const AndroidNotificationDetails androidDetails =
    AndroidNotificationDetails(
      'prayer_times_channel',
      'Prayer Timings',
      channelDescription: 'Alerts when a new prayer time starts',
      importance: Importance.high,
      priority: Priority.high,
    );
    const NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(),
    );

    try {
      await _notifications.show(
        id: prayerName.hashCode,
        title: 'Noor-Al-Quran • $prayerName Time',
        body: 'It is time for you to pray your $prayerName prayer.',
        notificationDetails: details,
      );
    } catch (e) {
      debugPrint('[PrayerQiblaController] Notification show failed: $e');
    }
  }

  /// Loads saved location from storage without changing it until user refreshes.
  Future<void> _loadPersistedLocationAndSchedule() async {
    final SavedLocationData? existing = _settings.readSavedLocation();
    if (existing != null) {
      savedLocation.value = existing;
      _applyLocationTranslationDefaults(existing);
    } else {
      await _settings.saveLocationData(savedLocation.value);
      _applyLocationTranslationDefaults(savedLocation.value);
    }

    final PrayerScheduleData? cachedSchedule = _settings.readCachedSchedule();
    if (cachedSchedule != null) {
      prayerSchedule.value = cachedSchedule;
    }

    await refreshPrayerScheduleOnly();
  }

  /// Auto-enables Urdu + English translations when user is in Pakistan.
  void _applyLocationTranslationDefaults(SavedLocationData loc) {
    if (loc.isPakistan) {
      _settings.setShowUrduTranslation(true);
      _settings.setShowEnglishTranslation(true);
    }
  }

  /// Refreshes prayer timings for the *currently saved* location.
  Future<void> refreshPrayerScheduleOnly() async {
    _scheduleRequestedFor = DateTime.now();
    isLoadingPrayer.value = true;
    prayerError.value = '';
    try {
      final PrayerScheduleData schedule = await _repository.fetchPrayerSchedule(
        location: savedLocation.value,
      );
      prayerSchedule.value = schedule;
      await _settings.saveCachedSchedule(schedule);
      _updateCountdownAndAlerts();
    } catch (e) {
      prayerError.value = e.toString();
    } finally {
      isLoadingPrayer.value = false;
    }
  }

  /// Explicitly detects GPS location when user taps "Refresh Location".
  Future<void> refreshDeviceGpsLocation() async {
    isLoadingPrayer.value = true;
    prayerError.value = '';
    try {
      final SavedLocationData detected =
      await _repository.detectCurrentDeviceLocation(
        methodName: savedLocation.value.methodName,
        schoolName: savedLocation.value.schoolName,
      );
      savedLocation.value = detected;
      await _settings.saveLocationData(detected);
      _applyLocationTranslationDefaults(detected);
      await refreshPrayerScheduleOnly();
    } catch (e) {
      prayerError.value = e.toString();
      isLoadingPrayer.value = false;
    }
  }

  /// Sets a chosen city/country and locks it until user changes/refreshes.
  Future<void> selectCityLocation(String cityLabel) async {
    isLoadingPrayer.value = true;
    prayerError.value = '';
    try {
      final SavedLocationData resolved = await _repository.resolveCityLocation(
        cityLabel,
        methodName: savedLocation.value.methodName,
        schoolName: savedLocation.value.schoolName,
      );
      savedLocation.value = resolved;
      await _settings.saveLocationData(resolved);
      _applyLocationTranslationDefaults(resolved);
      await refreshPrayerScheduleOnly();
    } catch (e) {
      prayerError.value = e.toString();
      isLoadingPrayer.value = false;
    }
  }

  Future<void> setFiqhSchool(String school) async {
    final SavedLocationData updated = savedLocation.value.copyWith(
      schoolName: school,
      methodName: school == 'SHAFI' ? "Karachi (Shafi'i)" : 'Karachi (Hanafi)',
    );
    savedLocation.value = updated;
    await _settings.saveLocationData(updated);
    await refreshPrayerScheduleOnly();
  }

  void _startCompassListener() {
    final Stream<CompassEvent>? stream = FlutterCompass.events;
    if (stream == null) {
      hasCompassSensor.value = false;
      return;
    }
    _compassSub = stream.listen((CompassEvent event) {
      final double? h = event.heading;
      if (h != null) {
        compassHeading.value = (h + 360.0) % 360.0;
      }
    });
  }

  void _startCountdownTicker() {
    _countdownTimer?.cancel();
    _updateCountdownAndAlerts();
    _countdownTimer = Timer.periodic(
      const Duration(seconds: 1),
          (_) => _updateCountdownAndAlerts(),
    );
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  void _updateCountdownAndAlerts() {
    final PrayerScheduleData? sched = prayerSchedule.value;
    if (sched == null) return;

    final DateTime now = DateTime.now();

    // New day started: fetch today's timings once.
    final DateTime? requestedFor = _scheduleRequestedFor;
    if (requestedFor != null &&
        !_isSameDay(requestedFor, now) &&
        !isLoadingPrayer.value) {
      unawaited(refreshPrayerScheduleOnly());
    }

    final List<({String label, String time})> prayers =
    <({String label, String time})>[
      (label: 'Fajr', time: sched.fajr),
      (label: 'Dhuhr', time: sched.dhuhr),
      (label: 'Asr', time: sched.asr),
      (label: 'Maghrib', time: sched.maghrib),
      (label: 'Isha', time: sched.isha),
    ];

    DateTime? parseToday(String hhmm) {
      final RegExpMatch? m = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(hhmm);
      if (m == null) return null;
      final int h = int.tryParse(m.group(1)!) ?? 0;
      final int min = int.tryParse(m.group(2)!) ?? 0;
      return DateTime(now.year, now.month, now.day, h, min);
    }

    // Detect if a prayer window just began (within first 60 seconds)
    for (final ({String label, String time}) prayer in prayers) {
      final DateTime? pTime = parseToday(prayer.time);
      if (pTime != null) {
        final int diffSec = now.difference(pTime).inSeconds;
        if (diffSec >= 0 &&
            diffSec <= 60 &&
            lastTriggeredPrayerKey.value != prayer.label) {
          lastTriggeredPrayerKey.value = prayer.label;
          unawaited(showPrayerEnteredNotification(prayer.label));
        }
      }
    }

    DateTime? upcoming;
    String upcomingLabel = 'Fajr';

    for (final ({String label, String time}) prayer in prayers) {
      final DateTime? pTime = parseToday(prayer.time);
      if (pTime != null && pTime.isAfter(now)) {
        upcoming = pTime;
        upcomingLabel = prayer.label;
        break;
      }
    }

    upcoming ??=
        (parseToday(sched.fajr) ?? DateTime(now.year, now.month, now.day, 5))
            .add(const Duration(days: 1));

    final Duration diff = upcoming.difference(now);
    final String hh = diff.inHours.toString().padLeft(2, '0');
    final String mm = (diff.inMinutes % 60).toString().padLeft(2, '0');
    final String ss = (diff.inSeconds % 60).toString().padLeft(2, '0');

    nextPrayerLabel.value = upcomingLabel;
    nextPrayerCountdown.value = '$hh:$mm:$ss';
  }

  /// Fetches live Hijri dates for the chosen Gregorian [year] and [month].
  Future<void> loadCalendarMonth({
    required int year,
    required int month,
  }) async {
    selectedCalendarYear.value = year;
    selectedCalendarMonth.value = month;
    isLoadingCalendar.value = true;
    try {
      final Map<int, CalendarDayPair> pairs =
      await _repository.fetchMonthlyHijriPairs(year: year, month: month);
      monthlyHijriMap.assignAll(pairs);
    } catch (e) {
      debugPrint('[PrayerQiblaController] Calendar fetch failed: $e');
    } finally {
      isLoadingCalendar.value = false;
    }
  }

  void incrementTasbih() {
    tasbihCount.value++;
  }

  void resetTasbih() {
    tasbihCount.value = 0;
  }

  void setTasbihPreset({
    required String arabic,
    required String urdu,
    required int target,
  }) {
    activeZikrArabic.value = arabic;
    activeZikrUrdu.value = urdu;
    tasbihTarget.value = target;
    tasbihCount.value = 0;
  }
}