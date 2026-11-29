import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../res/constants/app_constants.dart';
import '../res/routes/app_routes.dart';
import '../res/services/settings_service.dart';
import 'prayer_qibla_controller.dart';
import 'quran_reader_controller.dart';

/// ViewModel managing user preferences, persistent location controls,
/// per-prayer alert toggles, reader typography, and navigation to credits.
class SettingsController extends GetxController {
  final SettingsService settingsService;

  SettingsController({SettingsService? settings})
      : settingsService = settings ?? Get.find<SettingsService>();

  static const List<String> prayerAlertOrder = <String>[
    'Fajr',
    'Dhuhr',
    'Asr',
    'Maghrib',
    'Isha',
  ];

  PrayerQiblaController? get prayerController =>
      Get.isRegistered<PrayerQiblaController>()
          ? Get.find<PrayerQiblaController>()
          : null;

  /// Updates application theme mode (System, Light, or Dark).
  Future<void> updateThemeMode(ThemeMode mode) async {
    await settingsService.setThemeMode(mode);
  }

  /// Switches application locale between English and Urdu.
  Future<void> updateLocale(Locale locale) async {
    await settingsService.setLocale(locale);
  }

  /// Refreshes device GPS coordinates only when explicitly requested by user.
  Future<void> refreshGpsLocation() async {
    final PrayerQiblaController? ctrl = prayerController;
    if (ctrl == null) return;

    await ctrl.refreshDeviceGpsLocation();
    if (ctrl.prayerError.value.isNotEmpty) {
      Get.snackbar(
        'Location Update Failed',
        ctrl.prayerError.value,
        snackPosition: SnackPosition.BOTTOM,
      );
    } else {
      Get.snackbar(
        'Location Updated',
        'Prayer timings updated for ${ctrl.savedLocation.value.displayLabel}.',
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  /// Locks a manually chosen city and fetches its prayer timetable.
  Future<void> selectPresetCity(String cityLabel) async {
    final PrayerQiblaController? ctrl = prayerController;
    if (ctrl == null) return;

    await ctrl.selectCityLocation(cityLabel);
    Get.snackbar(
      'City Saved',
      'Prayer timetable locked to ${ctrl.savedLocation.value.displayLabel}.',
      snackPosition: SnackPosition.BOTTOM,
    );
  }

  /// Updates the juristic school (`HANFI` or `SHAFI`) for Asr timing calculation.
  Future<void> updateFiqhSchool(String school) async {
    final PrayerQiblaController? ctrl = prayerController;
    if (ctrl == null) return;
    await ctrl.setFiqhSchool(school);
  }

  /// Resets Quran Arabic and translation typography values to defaults.
  Future<void> resetTypographyDefaults() async {
    await settingsService.setQuranFontSize(AppConstants.defaultQuranFontSize);
    await settingsService.setQuranLineHeight(1.95);
    await settingsService.setTranslationFontSize(
      AppConstants.defaultTranslationFontSize,
    );
    Get.snackbar(
      'Typography Reset',
      'Quran and translation font settings restored to defaults.',
      snackPosition: SnackPosition.BOTTOM,
    );
  }

  /// Opens a bookmarked Ayah (`surah:ayah`) directly in the Quran reader.
  void openBookmarkedAyah(String bookmarkKey) {
    final List<String> parts = bookmarkKey.split(':');
    if (parts.length != 2) return;

    final int? surahNumber = int.tryParse(parts[0]);
    if (surahNumber == null || !Get.isRegistered<QuranReaderController>()) {
      return;
    }

    Get.find<QuranReaderController>().openSurah(surahNumber: surahNumber);
  }

  /// Navigates to the Data Sources & Attributions screen.
  void openCreditsScreen() {
    Get.toNamed<void>(AppRoutes.credits);
  }
}