/// Offline data model for authentic Masnoon Duas with Arabic text,
/// Urdu translation, English translation, and source reference.
class MasnoonDuaModel {
  final String id;
  final String category;
  final String titleEn;
  final String titleUr;
  final String arabicText;
  final String urduTranslation;
  final String englishTranslation;
  final String reference;
  final int repeatCount;

  const MasnoonDuaModel({
    required this.id,
    required this.category,
    required this.titleEn,
    required this.titleUr,
    required this.arabicText,
    required this.urduTranslation,
    required this.englishTranslation,
    required this.reference,
    this.repeatCount = 1,
  });
}