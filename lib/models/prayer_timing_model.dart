/// Represents a saved location and its prayer timetable including
/// Sunrise and Sunset, Hijri & Gregorian dates, and notification preferences.
class SavedLocationData {
  final String city;
  final String country;
  final String countryCode;
  final double latitude;
  final double longitude;
  final String methodName;
  final String schoolName;
  final int lastUpdatedEpochMs;

  const SavedLocationData({
    required this.city,
    required this.country,
    required this.countryCode,
    required this.latitude,
    required this.longitude,
    this.methodName = 'Karachi (Hanafi)',
    this.schoolName = 'HANFI',
    this.lastUpdatedEpochMs = 0,
  });

  String get displayLabel =>
      city.isNotEmpty && country.isNotEmpty ? '$city, $country' : city;

  bool get isPakistan =>
      countryCode.toUpperCase() == 'PK' ||
          country.toLowerCase().contains('pakistan');

  SavedLocationData copyWith({
    String? city,
    String? country,
    String? countryCode,
    double? latitude,
    double? longitude,
    String? methodName,
    String? schoolName,
    int? lastUpdatedEpochMs,
  }) {
    return SavedLocationData(
      city: city ?? this.city,
      country: country ?? this.country,
      countryCode: countryCode ?? this.countryCode,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      methodName: methodName ?? this.methodName,
      schoolName: schoolName ?? this.schoolName,
      lastUpdatedEpochMs: lastUpdatedEpochMs ?? this.lastUpdatedEpochMs,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'city': city,
      'country': country,
      'countryCode': countryCode,
      'latitude': latitude,
      'longitude': longitude,
      'methodName': methodName,
      'schoolName': schoolName,
      'lastUpdatedEpochMs': lastUpdatedEpochMs,
    };
  }

  factory SavedLocationData.fromJson(Map<String, dynamic> json) {
    return SavedLocationData(
      city: json['city'] as String? ?? 'Sargodha',
      country: json['country'] as String? ?? 'Pakistan',
      countryCode: json['countryCode'] as String? ?? 'PK',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 32.0836,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 72.6711,
      methodName: json['methodName'] as String? ?? 'Karachi (Hanafi)',
      schoolName: json['schoolName'] as String? ?? 'HANFI',
      lastUpdatedEpochMs: (json['lastUpdatedEpochMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class PrayerScheduleData {
  final String fajr;
  final String sunrise;
  final String dhuhr;
  final String asr;
  final String maghrib;
  final String sunset;
  final String isha;
  final String gregorianDate;
  final String hijriDate;
  final String hijriMonthEn;
  final String hijriMonthAr;
  final String hijriYear;
  final String hijriDay;

  const PrayerScheduleData({
    required this.fajr,
    required this.sunrise,
    required this.dhuhr,
    required this.asr,
    required this.maghrib,
    required this.sunset,
    required this.isha,
    required this.gregorianDate,
    required this.hijriDate,
    required this.hijriMonthEn,
    required this.hijriMonthAr,
    required this.hijriYear,
    required this.hijriDay,
  });

  List<PrayerSlotItem> get orderedSlots => <PrayerSlotItem>[
    PrayerSlotItem(keyName: 'Fajr', label: 'Fajr', time24Or12: fajr),
    PrayerSlotItem(
      keyName: 'Sunrise',
      label: 'Sunrise',
      time24Or12: sunrise,
      isSunEvent: true,
    ),
    PrayerSlotItem(keyName: 'Dhuhr', label: 'Dhuhr', time24Or12: dhuhr),
    PrayerSlotItem(keyName: 'Asr', label: 'Asr', time24Or12: asr),
    PrayerSlotItem(
      keyName: 'Maghrib',
      label: 'Maghrib',
      time24Or12: maghrib,
    ),
    PrayerSlotItem(
      keyName: 'Sunset',
      label: 'Sunset',
      time24Or12: sunset,
      isSunEvent: true,
    ),
    PrayerSlotItem(keyName: 'Isha', label: 'Isha', time24Or12: isha),
  ];

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'fajr': fajr,
      'sunrise': sunrise,
      'dhuhr': dhuhr,
      'asr': asr,
      'maghrib': maghrib,
      'sunset': sunset,
      'isha': isha,
      'gregorianDate': gregorianDate,
      'hijriDate': hijriDate,
      'hijriMonthEn': hijriMonthEn,
      'hijriMonthAr': hijriMonthAr,
      'hijriYear': hijriYear,
      'hijriDay': hijriDay,
    };
  }

  factory PrayerScheduleData.fromJson(Map<String, dynamic> json) {
    return PrayerScheduleData(
      fajr: json['fajr'] as String? ?? '05:15',
      sunrise: json['sunrise'] as String? ?? '06:42',
      dhuhr: json['dhuhr'] as String? ?? '12:05',
      asr: json['asr'] as String? ?? '16:35',
      maghrib: json['maghrib'] as String? ?? '17:04',
      sunset: json['sunset'] as String? ?? '17:04',
      isha: json['isha'] as String? ?? '18:28',
      gregorianDate: json['gregorianDate'] as String? ?? '',
      hijriDate: json['hijriDate'] as String? ?? '',
      hijriMonthEn: json['hijriMonthEn'] as String? ?? '',
      hijriMonthAr: json['hijriMonthAr'] as String? ?? '',
      hijriYear: json['hijriYear'] as String? ?? '',
      hijriDay: json['hijriDay'] as String? ?? '',
    );
  }
}

class PrayerSlotItem {
  final String keyName;
  final String label;
  final String time24Or12;
  final bool isSunEvent;

  const PrayerSlotItem({
    required this.keyName,
    required this.label,
    required this.time24Or12,
    this.isSunEvent = false,
  });
}

class CalendarDayPair {
  final DateTime gregorianDate;
  final String hijriDay;
  final String hijriMonthEn;
  final String hijriMonthAr;
  final String hijriYear;

  const CalendarDayPair({
    required this.gregorianDate,
    required this.hijriDay,
    required this.hijriMonthEn,
    required this.hijriMonthAr,
    required this.hijriYear,
  });

  String get formattedHijriShort => '$hijriDay $hijriMonthEn';
  String get formattedHijriFull => '$hijriDay $hijriMonthEn $hijriYear AH';
}