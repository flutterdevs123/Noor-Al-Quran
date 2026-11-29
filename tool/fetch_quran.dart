import 'dart:convert';
import 'dart:io';

/// AlQuran Cloud API base URL.
const String baseUrl = 'https://api.alquran.cloud/v1/quran';

/// Output JSON location.
const String outputPath = 'assets/data/quran_complete.json';

const int expectedSurahs = 114;
const int expectedAyahs = 6236;
const int maxAttempts = 3;

final RegExp _comparisonStrip = RegExp(r'[\u0640\u064B-\u065F\u0670\u06D6-\u06ED]');

/// Removes Arabic diacritics and tatweel only for comparison.
///
/// Original Quran text is never modified by this function.
String normalizeArabicForComparison(String word) {
  return word.replaceAll(_comparisonStrip, '').replaceAll('ٱ', 'ا').trim();
}

const List<String> _expectedBismillah = <String>[
  'بسم',
  'الله',
  'الرحمن',
  'الرحيم',
];

/// Returns true if [words] begin with the four words of the Bismillah.
bool startsWithBismillah(List<String> words) {
  if (words.length < 4) return false;
  for (int i = 0; i < 4; i++) {
    if (normalizeArabicForComparison(words[i]) != _expectedBismillah[i]) {
      return false;
    }
  }
  return true;
}

/// Removes the opening Bismillah from Surah 2-8 and 10-114.
///
/// Only removes it when all four Arabic words match and more text follows.
/// Original Quranic marks in the remaining text are preserved.
String stripBismillah(String text) {
  final String cleanedText = text.replaceAll('\uFEFF', '').trim();
  final List<String> words = cleanedText.split(RegExp(r'\s+'));

  if (words.length > 4 && startsWithBismillah(words)) {
    return words.sublist(4).join(' ').trim();
  }
  return cleanedText;
}

/// Cleans invisible encoding characters and orders Shaddah + Kasrah/Kasratan
/// sequences canonically for display without removing Quranic symbols.
String cleanArabicText(String text) {
  return text
      .replaceAll('\uFEFF', '')
      .replaceAll('\u0651\u0650', '\u0650\u0651')
      .replaceAll('\u0651\u064D', '\u064D\u0651')
      .trim();
}

/// Cleans translation text (BOM + whitespace only).
String cleanTranslation(String text) {
  return text.replaceAll('\uFEFF', '').trim();
}

/// Converts API numeric values safely.
int readInt(dynamic value, String fieldName) {
  if (value is num) {
    return value.toInt();
  }
  throw FormatException('Invalid or missing numeric field: $fieldName');
}

/// Reads a string field safely.
String readString(dynamic value, String fieldName) {
  if (value is String) {
    return value;
  }
  throw FormatException('Invalid or missing text field: $fieldName');
}

/// Downloads and validates JSON from AlQuran Cloud (single attempt).
Future<Map<String, dynamic>> _fetchJsonOnce(
    HttpClient client,
    String url,
    ) async {
  final Uri uri = Uri.parse(url);

  final HttpClientRequest request =
  await client.getUrl(uri).timeout(const Duration(seconds: 60));

  request.headers.set(HttpHeaders.acceptHeader, 'application/json');

  final HttpClientResponse response =
  await request.close().timeout(const Duration(seconds: 120));

  final String body = await response
      .transform(utf8.decoder)
      .join()
      .timeout(const Duration(seconds: 180));

  if (response.statusCode != HttpStatus.ok) {
    throw HttpException(
      'HTTP ${response.statusCode} while downloading $url',
      uri: uri,
    );
  }

  final dynamic decoded = jsonDecode(body);

  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('Invalid API response format.');
  }

  if (decoded['code'] != 200) {
    throw FormatException('API error: ${decoded['status'] ?? 'Unknown error'}');
  }

  return decoded;
}

/// Downloads JSON with a few retries for flaky networks.
Future<Map<String, dynamic>> fetchJson(HttpClient client, String url) async {
  Object? lastError;

  for (int attempt = 1; attempt <= maxAttempts; attempt++) {
    try {
      return await _fetchJsonOnce(client, url);
    } catch (e) {
      lastError = e;
      stdout.writeln('Attempt $attempt/$maxAttempts failed for $url: $e');
      if (attempt < maxAttempts) {
        await Future<void>.delayed(Duration(seconds: attempt * 2));
      }
    }
  }

  throw Exception('Failed to download $url after $maxAttempts attempts: $lastError');
}

/// Extracts the Surah list from an API response.
List<dynamic> extractSurahs(Map<String, dynamic> response) {
  final dynamic data = response['data'];

  if (data is! Map<String, dynamic>) {
    throw const FormatException('Invalid Quran data.');
  }

  final dynamic surahs = data['surahs'];

  if (surahs is! List<dynamic> || surahs.length != expectedSurahs) {
    throw const FormatException('Expected exactly 114 Surahs.');
  }

  return surahs;
}

/// Final safety checks before the JSON file is written.
void validateQuran(Map<String, List<Map<String, dynamic>>> output) {
  if (output.length != expectedSurahs) {
    throw const FormatException('Final Quran must contain 114 Surahs.');
  }

  int total = 0;

  for (int s = 1; s <= expectedSurahs; s++) {
    final List<Map<String, dynamic>>? ayahs = output['$s'];

    if (ayahs == null || ayahs.isEmpty) {
      throw FormatException('Surah $s is missing or empty.');
    }

    total += ayahs.length;

    final String firstText = ayahs.first['arabicText'] as String;
    final List<String> firstWords = firstText.split(RegExp(r'\s+'));

    if (s == 1) {
      if (!startsWithBismillah(firstWords)) {
        throw const FormatException('Surah 1 Ayah 1 must contain Bismillah.');
      }
    } else if (s != 9 && startsWithBismillah(firstWords)) {
      throw FormatException('Bismillah was not removed from Surah $s Ayah 1.');
    }

    for (final Map<String, dynamic> ayah in ayahs) {
      if ((ayah['arabicText'] as String).isEmpty) {
        throw FormatException(
          'Empty Arabic text in Surah $s, Ayah ${ayah['numberInSurah']}.',
        );
      }
    }
  }

  if (total != expectedAyahs) {
    throw FormatException('Expected $expectedAyahs Ayahs but found $total.');
  }
}

/// Main downloader.
Future<void> main() async {
  final HttpClient client = HttpClient();

  client.connectionTimeout = const Duration(seconds: 30);

  try {
    stdout.writeln('');
    stdout.writeln('================================');
    stdout.writeln('       QURAN DOWNLOADER');
    stdout.writeln('================================');
    stdout.writeln('');

    stdout.writeln('Downloading Quran editions...');
    stdout.writeln('1. Uthmani Arabic');
    stdout.writeln('2. Urdu Jalandhry');
    stdout.writeln('3. English Asad');
    stdout.writeln('');

    /// Download all three editions simultaneously.
    final List<Map<String, dynamic>> responses =
    await Future.wait<Map<String, dynamic>>(
      <Future<Map<String, dynamic>>>[
        fetchJson(client, '$baseUrl/quran-uthmani'),
        fetchJson(client, '$baseUrl/ur.jalandhry'),
        fetchJson(client, '$baseUrl/en.asad'),
      ],
    );

    stdout.writeln('All editions downloaded successfully.');
    stdout.writeln('');

    /// Extract Surah lists.
    final List<dynamic> arSurahs = extractSurahs(responses[0]);
    final List<dynamic> urSurahs = extractSurahs(responses[1]);
    final List<dynamic> enSurahs = extractSurahs(responses[2]);

    /// Final Quran data.
    final Map<String, List<Map<String, dynamic>>> output =
    <String, List<Map<String, dynamic>>>{};

    int totalAyahs = 0;

    /// Process all 114 Surahs.
    for (int s = 0; s < expectedSurahs; s++) {
      final Map<String, dynamic> arSurah =
      Map<String, dynamic>.from(arSurahs[s] as Map<dynamic, dynamic>);
      final Map<String, dynamic> urSurah =
      Map<String, dynamic>.from(urSurahs[s] as Map<dynamic, dynamic>);
      final Map<String, dynamic> enSurah =
      Map<String, dynamic>.from(enSurahs[s] as Map<dynamic, dynamic>);

      final int surahNumber = readInt(arSurah['number'], 'surah.number');

      if (surahNumber != s + 1 ||
          readInt(urSurah['number'], 'urdu.surah.number') != surahNumber ||
          readInt(enSurah['number'], 'english.surah.number') != surahNumber) {
        throw FormatException('Surah numbering mismatch at index $s.');
      }

      final List<dynamic> arAyahs = arSurah['ayahs'] as List<dynamic>;
      final List<dynamic> urAyahs = urSurah['ayahs'] as List<dynamic>;
      final List<dynamic> enAyahs = enSurah['ayahs'] as List<dynamic>;

      /// Ensure all editions have the same Ayah count.
      if (arAyahs.length != urAyahs.length ||
          arAyahs.length != enAyahs.length) {
        throw FormatException('Ayah count mismatch in Surah $surahNumber.');
      }

      final List<Map<String, dynamic>> formattedAyahs =
      <Map<String, dynamic>>[];

      /// Process individual Ayahs.
      for (int a = 0; a < arAyahs.length; a++) {
        final Map<String, dynamic> ar =
        Map<String, dynamic>.from(arAyahs[a] as Map<dynamic, dynamic>);
        final Map<String, dynamic> ur =
        Map<String, dynamic>.from(urAyahs[a] as Map<dynamic, dynamic>);
        final Map<String, dynamic> en =
        Map<String, dynamic>.from(enAyahs[a] as Map<dynamic, dynamic>);

        final int numberInSurah = readInt(ar['numberInSurah'], 'numberInSurah');
        final int globalAyahNumber = readInt(ar['number'], 'number');

        /// Verify Ayah numbering across editions.
        if (numberInSurah != a + 1 ||
            readInt(ur['numberInSurah'], 'urdu.numberInSurah') !=
                numberInSurah ||
            readInt(en['numberInSurah'], 'english.numberInSurah') !=
                numberInSurah) {
          throw FormatException(
            'Ayah numbering mismatch: Surah $surahNumber, Ayah ${a + 1}.',
          );
        }

        /// Original Arabic text.
        String arabicText = cleanArabicText(readString(ar['text'], 'text'));

        /// Remove Bismillah from the beginning of
        /// Surahs 2-8 and 10-114, if it exists.
        if (surahNumber != 1 && surahNumber != 9 && numberInSurah == 1) {
          arabicText = stripBismillah(arabicText);
        }

        final String urduTranslation =
        cleanTranslation(readString(ur['text'], 'urdu.text'));

        final String englishTranslation =
        cleanTranslation(readString(en['text'], 'english.text'));

        /// Sajdah information.
        final dynamic sajdaRaw = ar['sajda'];
        final bool hasSajda = sajdaRaw == true || sajdaRaw is Map<dynamic, dynamic>;

        /// Save complete Ayah information.
        formattedAyahs.add(<String, dynamic>{
          'surahNumber': surahNumber,
          'numberInSurah': numberInSurah,
          'globalAyahNumber': globalAyahNumber,
          'arabicText': arabicText,
          'urduTranslation': urduTranslation,
          'englishTranslation': englishTranslation,

          /// Original Madani Mushaf metadata.
          'juz': readInt(ar['juz'], 'juz'),
          'page': readInt(ar['page'], 'page'),
          'ruku': readInt(ar['ruku'], 'ruku'),

          /// Additional reading metadata.
          'hizbQuarter': readInt(ar['hizbQuarter'], 'hizbQuarter'),
          'manzil': readInt(ar['manzil'], 'manzil'),
          'hasSajda': hasSajda,
        });

        totalAyahs++;
      }

      /// Save Surah data.
      output[surahNumber.toString()] = formattedAyahs;

      stdout.writeln(
        'Surah $surahNumber completed (${formattedAyahs.length} Ayahs)',
      );
    }

    /// Validate final Quran data before writing anything to disk.
    validateQuran(output);

    /// Generate JSON.
    final String jsonOutput = const JsonEncoder.withIndent('  ').convert(output);

    /// Save JSON file.
    final File outputFile = File(outputPath);

    await outputFile.parent.create(recursive: true);

    await outputFile.writeAsString(jsonOutput, encoding: utf8, flush: true);

    stdout.writeln('');
    stdout.writeln('================================');
    stdout.writeln('       DOWNLOAD SUCCESSFUL');
    stdout.writeln('================================');
    stdout.writeln('Total Surahs: ${output.length}');
    stdout.writeln('Total Ayahs: $totalAyahs');
    stdout.writeln('Output: ${outputFile.absolute.path}');
    stdout.writeln('');
  } catch (e, stackTrace) {
    stderr.writeln('');
    stderr.writeln('================================');
    stderr.writeln('          DOWNLOAD ERROR');
    stderr.writeln('================================');
    stderr.writeln(e);
    stderr.writeln(stackTrace);

    exitCode = 1;
  } finally {
    client.close(force: true);
  }
}