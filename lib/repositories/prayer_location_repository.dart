import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import '../models/masnoon_dua_model.dart';
import '../models/prayer_timing_model.dart';

/// Repository responsible for:
/// 1. Explicit GPS device location detection and city coordinate resolution.
/// 2. Fetching daily prayer timings (including Sunrise and Sunset) via AlAdhan API.
/// 3. Fetching live monthly Hijri-to-Gregorian calendar mappings.
/// 4. Supplying curated offline Masnoon Duas with Urdu and English translations.
class PrayerLocationRepository {
  static const String _alAdhanBaseUrl = 'https://api.aladhan.com/v1';

  /// geocoding 5.x groups all geocoding methods inside the [Geocoding] class.
  final Geocoding _geocoding = Geocoding();

  static const Map<String, ({String countryCode, double lat, double lon})>
  _presetCities = <String, ({String countryCode, double lat, double lon})>{
    'Sargodha, Pakistan': (countryCode: 'PK', lat: 32.0836, lon: 72.6711),
    'Lahore, Pakistan': (countryCode: 'PK', lat: 31.5204, lon: 74.3587),
    'Islamabad, Pakistan': (countryCode: 'PK', lat: 33.6844, lon: 73.0479),
    'Karachi, Pakistan': (countryCode: 'PK', lat: 24.8607, lon: 67.0011),
    'Rawalpindi, Pakistan': (countryCode: 'PK', lat: 33.5651, lon: 73.0169),
    'Faisalabad, Pakistan': (countryCode: 'PK', lat: 31.4504, lon: 73.1350),
    'Multan, Pakistan': (countryCode: 'PK', lat: 30.1575, lon: 71.5249),
    'Makkah, Saudi Arabia': (countryCode: 'SA', lat: 21.4225, lon: 39.8262),
    'Madinah, Saudi Arabia': (countryCode: 'SA', lat: 24.4672, lon: 39.6024),
    'London, United Kingdom': (countryCode: 'GB', lat: 51.5072, lon: -0.1276),
    'Dubai, United Arab Emirates': (
    countryCode: 'AE',
    lat: 25.2048,
    lon: 55.2708,
    ),
  };

  static List<String> get availableCities => _presetCities.keys.toList();

  /// Captures current device GPS coordinates and reverse-geocodes city/country.
  /// Only invoked when the user explicitly requests a location refresh.
  Future<SavedLocationData> detectCurrentDeviceLocation({
    String methodName = 'Karachi (Hanafi)',
    String schoolName = 'HANFI',
  }) async {
    final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Location services are disabled on this device.');
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw Exception('Location permission was denied.');
    }

    final Position position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        timeLimit: Duration(seconds: 20),
      ),
    );

    String city = 'Current Location';
    String country = '';
    String countryCode = '';

    try {
      final List<Placemark> marks = await _geocoding.placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );
      if (marks.isNotEmpty) {
        final Placemark first = marks.first;
        city = (first.locality?.isNotEmpty == true
            ? first.locality
            : first.subAdministrativeArea) ??
            'Current Location';
        country = first.country ?? '';
        countryCode = first.isoCountryCode ?? '';
      }
    } catch (e) {
      debugPrint('[PrayerLocationRepository] Reverse geocoding fallback: $e');
    }

    return SavedLocationData(
      city: city,
      country: country,
      countryCode: countryCode,
      latitude: position.latitude,
      longitude: position.longitude,
      methodName: methodName,
      schoolName: schoolName,
      lastUpdatedEpochMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// Resolves a city string (e.g., `'Sargodha, Pakistan'`) into coordinates
  /// using built-in preset coordinates first and geocoding as fallback.
  Future<SavedLocationData> resolveCityLocation(
      String cityQuery, {
        String methodName = 'Karachi (Hanafi)',
        String schoolName = 'HANFI',
      }) async {
    final List<String> parts = cityQuery.split(',');
    final String city = parts.first.trim();
    final String country = parts.length > 1 ? parts[1].trim() : '';

    final ({String countryCode, double lat, double lon})? preset =
    _presetCities[cityQuery];
    if (preset != null) {
      return SavedLocationData(
        city: city,
        country: country,
        countryCode: preset.countryCode,
        latitude: preset.lat,
        longitude: preset.lon,
        methodName: methodName,
        schoolName: schoolName,
        lastUpdatedEpochMs: DateTime.now().millisecondsSinceEpoch,
      );
    }

    try {
      final List<Location> locations =
      await _geocoding.locationFromAddress(cityQuery);
      if (locations.isNotEmpty) {
        final Location loc = locations.first;
        return SavedLocationData(
          city: city,
          country: country,
          countryCode: _inferCountryCode(country),
          latitude: loc.latitude,
          longitude: loc.longitude,
          methodName: methodName,
          schoolName: schoolName,
          lastUpdatedEpochMs: DateTime.now().millisecondsSinceEpoch,
        );
      }
    } catch (e) {
      debugPrint('[PrayerLocationRepository] City lookup fallback: $e');
    }

    final ({String countryCode, double lat, double lon}) fallback =
    _presetCities['Sargodha, Pakistan']!;
    return SavedLocationData(
      city: 'Sargodha',
      country: 'Pakistan',
      countryCode: fallback.countryCode,
      latitude: fallback.lat,
      longitude: fallback.lon,
      methodName: methodName,
      schoolName: schoolName,
      lastUpdatedEpochMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// Fetches daily prayer timings (Fajr, Sunrise, Dhuhr, Asr, Maghrib, Sunset,
  /// Isha) and Hijri date from AlAdhan API for [location] and [date].
  Future<PrayerScheduleData> fetchPrayerSchedule({
    required SavedLocationData location,
    DateTime? date,
  }) async {
    final DateTime target = date ?? DateTime.now();
    final String dd = target.day.toString().padLeft(2, '0');
    final String mm = target.month.toString().padLeft(2, '0');
    final int yyyy = target.year;
    final int schoolParam = location.schoolName == 'SHAFI' ? 0 : 1;

    final Uri uri = Uri.parse(
      '$_alAdhanBaseUrl/timings/$dd-$mm-$yyyy'
          '?latitude=${location.latitude}&longitude=${location.longitude}'
          '&method=1&school=$schoolParam',
    );

    final Map<String, dynamic> root = await _getJson(uri);
    final Map<String, dynamic> data =
        root['data'] as Map<String, dynamic>? ?? <String, dynamic>{};
    final Map<String, dynamic> timings =
        data['timings'] as Map<String, dynamic>? ?? <String, dynamic>{};
    final Map<String, dynamic> dateObj =
        data['date'] as Map<String, dynamic>? ?? <String, dynamic>{};
    final Map<String, dynamic> hijriObj =
        dateObj['hijri'] as Map<String, dynamic>? ?? <String, dynamic>{};
    final Map<String, dynamic> hijriMonth =
        hijriObj['month'] as Map<String, dynamic>? ?? <String, dynamic>{};
    final Map<String, dynamic> gregObj =
        dateObj['gregorian'] as Map<String, dynamic>? ?? <String, dynamic>{};

    final String hDay = hijriObj['day'] as String? ?? '';
    final String hMonthEn = hijriMonth['en'] as String? ?? '';
    final String hMonthAr = hijriMonth['ar'] as String? ?? '';
    final String hYear = hijriObj['year'] as String? ?? '';
    final String gReadable = gregObj['date'] as String? ?? '$dd-$mm-$yyyy';

    return PrayerScheduleData(
      fajr: _stripTimezoneSuffix(timings['Fajr']),
      sunrise: _stripTimezoneSuffix(timings['Sunrise']),
      dhuhr: _stripTimezoneSuffix(timings['Dhuhr']),
      asr: _stripTimezoneSuffix(timings['Asr']),
      maghrib: _stripTimezoneSuffix(timings['Maghrib']),
      sunset: _stripTimezoneSuffix(timings['Sunset']),
      isha: _stripTimezoneSuffix(timings['Isha']),
      gregorianDate: gReadable,
      hijriDate: '$hDay $hMonthEn $hYear AH',
      hijriMonthEn: hMonthEn,
      hijriMonthAr: hMonthAr,
      hijriYear: hYear,
      hijriDay: hDay,
    );
  }

  /// Fetches live Hijri calendar conversion for every day of a Gregorian
  /// [year] and [month] (`1..12`) using AlAdhan `gToHCalendar` endpoint.
  Future<Map<int, CalendarDayPair>> fetchMonthlyHijriPairs({
    required int year,
    required int month,
  }) async {
    final String mm = month.toString().padLeft(2, '0');
    final Uri uri = Uri.parse('$_alAdhanBaseUrl/gToHCalendar/$mm/$year');

    final Map<String, dynamic> root = await _getJson(uri);
    final List<dynamic> daysList =
        root['data'] as List<dynamic>? ?? <dynamic>[];
    final Map<int, CalendarDayPair> map = <int, CalendarDayPair>{};

    for (final dynamic entry in daysList) {
      if (entry is! Map<String, dynamic>) continue;
      final Map<String, dynamic> greg =
          entry['gregorian'] as Map<String, dynamic>? ?? <String, dynamic>{};
      final Map<String, dynamic> hijri =
          entry['hijri'] as Map<String, dynamic>? ?? <String, dynamic>{};
      final Map<String, dynamic> hMonth =
          hijri['month'] as Map<String, dynamic>? ?? <String, dynamic>{};

      final int? gDay = int.tryParse(greg['day'] as String? ?? '');
      if (gDay != null) {
        map[gDay] = CalendarDayPair(
          gregorianDate: DateTime(year, month, gDay),
          hijriDay: hijri['day'] as String? ?? '',
          hijriMonthEn: hMonth['en'] as String? ?? '',
          hijriMonthAr: hMonth['ar'] as String? ?? '',
          hijriYear: hijri['year'] as String? ?? '',
        );
      }
    }
    return map;
  }

  /// Curated offline Masnoon Duas list with Arabic, Urdu & English translations.
  List<MasnoonDuaModel> getOfflineMasnoonDuas() {
    return const <MasnoonDuaModel>[
      MasnoonDuaModel(
        id: 'dua_morning_1',
        category: 'Morning & Evening',
        titleEn: 'Seeking Protection & Blessings',
        titleUr: 'صبح و شام کی حفاظت اور برکت کی دعا',
        arabicText:
        'أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ',
        urduTranslation:
        'ہم نے اور اللہ کی بادشاہی نے صبح کی، اور سب تعریف اللہ کے لیے ہے، اللہ کے سوا کوئی معبود نہیں، وہ اکیلا ہے، اس کا کوئی شریک نہیں۔',
        englishTranslation:
        'We reach the morning and at this very time all sovereignty belongs to Allah, and all praise is for Allah. None has the right to be worshipped except Allah alone, without partner.',
        reference: 'Sahih Muslim 2723',
        repeatCount: 1,
      ),
      MasnoonDuaModel(
        id: 'dua_travel_1',
        category: 'Travel',
        titleEn: 'Supplication When Mounting a Vehicle',
        titleUr: 'سواری پر سوار ہوتے وقت کی دعا',
        arabicText:
        'سُبْحَانَ الَّذِي سَخَّرَ لَنَا هَذَا وَمَا كُنَّا لَهُ مُقْرِنِينَ وَإِنَّا إِلَى رَبِّنَا لَمُنْقَلِبُونَ',
        urduTranslation:
        'پاک ہے وہ ذات جس نے ہمارے لیے اس سواری کو مسخر کر دیا اور ہم اسے قابو میں لانے کی طاقت نہیں رکھتے تھے، اور بے شک ہم اپنے رب کی طرف لوٹ کر جانے والے ہیں۔',
        englishTranslation:
        'Exalted is He who has subjected this to us, and we could not have otherwise subdued it. And indeed we, to our Lord, will surely return.',
        reference: 'Quran 43:13-14 • Sahih Muslim 1342',
        repeatCount: 1,
      ),
      MasnoonDuaModel(
        id: 'dua_sleep_1',
        category: 'Sleep & Waking',
        titleEn: 'Before Going to Sleep',
        titleUr: 'سوتے وقت کی دعا',
        arabicText: 'بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا',
        urduTranslation:
        'اے اللہ! تیرے نام کے ساتھ میں مرتا (سوتا) ہوں اور تیرے نام کے ساتھ جیتا (جاگتا) ہوں۔',
        englishTranslation: 'In Your name, O Allah, I die and I live.',
        reference: 'Sahih al-Bukhari 6312',
        repeatCount: 1,
      ),
      MasnoonDuaModel(
        id: 'dua_home_1',
        category: 'Home & Mosque',
        titleEn: 'Entering the Mosque',
        titleUr: 'مسجد میں داخل ہوتے وقت کی دعا',
        arabicText: 'اللَّهُمَّ افْتَحْ لِي أَبْوَابَ رَحْمَتِكَ',
        urduTranslation: 'اے اللہ! میرے لیے اپنی رحمت کے دروازے کھول دے۔',
        englishTranslation: 'O Allah, open for me the gates of Your mercy.',
        reference: 'Sahih Muslim 713',
        repeatCount: 1,
      ),
      MasnoonDuaModel(
        id: 'dua_rabbana_1',
        category: 'Quranic Duas',
        titleEn: 'Good in This World & The Hereafter',
        titleUr: 'دنیا اور آخرت کی بھلائی کی دعا',
        arabicText:
        'رَبَّنَا آتِنَا فِي الدُّنْيَا حَسَنَةً وَفِي الْآخِرَةِ حَسَنَةً وَقِنَا عَذَابَ النَّارِ',
        urduTranslation:
        'اے ہمارے رب! ہمیں دنیا میں بھی بھلائی عطا فرما اور آخرت میں بھی بھلائی عطا فرما، اور ہمیں دوزخ کے عذاب سے بچا۔',
        englishTranslation:
        'Our Lord, give us in this world that which is good and in the Hereafter that which is good and protect us from the punishment of the Fire.',
        reference: 'Quran 2:201',
        repeatCount: 3,
      ),
    ];
  }

  String _stripTimezoneSuffix(dynamic raw) {
    final String value = (raw as String? ?? '').trim();
    return value.split(' ').first;
  }

  String _inferCountryCode(String country) {
    final String lower = country.toLowerCase();
    if (lower.contains('pakistan')) return 'PK';
    if (lower.contains('saudi')) return 'SA';
    if (lower.contains('united kingdom') || lower == 'uk') return 'GB';
    if (lower.contains('emirates') || lower == 'uae') return 'AE';
    return '';
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final HttpClientRequest request =
      await client.getUrl(uri).timeout(const Duration(seconds: 20));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final HttpClientResponse response =
      await request.close().timeout(const Duration(seconds: 30));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.drain<void>();
        throw HttpException(
          'HTTP ${response.statusCode} while fetching prayer data.',
          uri: uri,
        );
      }
      final String body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 30));
      final dynamic decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Unexpected prayer API response format.');
      }
      return decoded;
    } finally {
      client.close(force: true);
    }
  }
}