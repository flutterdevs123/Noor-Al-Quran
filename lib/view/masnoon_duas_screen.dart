import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/masnoon_dua_model.dart';
import '../res/responsive/responsive_extensions.dart';
import '../res/responsive/responsive_scroll_body.dart';
import '../res/responsive/responsive_utils.dart';
import '../res/theme/app_theme.dart';
import '../view_model/prayer_qibla_controller.dart';

/// Displays categorized Masnoon Duas with Arabic, Nastaliq Urdu, and English.
class MasnoonDuasScreen extends StatelessWidget {
  const MasnoonDuasScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final PrayerQiblaController ctrl = Get.find<PrayerQiblaController>();
    final ColorScheme colors = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final List<MasnoonDuaModel> duas = ctrl.masnoonDuas;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Masnoon Duas'),
        centerTitle: true,
      ),
      body: ResponsiveScrollBody(
        child: Column(
          children: duas.map((MasnoonDuaModel dua) {
            return Container(
              margin: EdgeInsets.only(bottom: 12.sz),
              padding: ResponsiveUtils.allPadding(14),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(16.r),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          dua.titleEn,
                          style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.primary,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Copy Dua',
                        visualDensity: VisualDensity.compact,
                        icon: Icon(Icons.copy_rounded, size: 18.sz),
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(
                              text:
                              '${dua.arabicText}\n\n${dua.urduTranslation}\n${dua.englishTranslation}\n(${dua.reference})',
                            ),
                          );
                          Get.snackbar(
                            'Copied',
                            '${dua.titleEn} copied.',
                            snackPosition: SnackPosition.BOTTOM,
                            duration: const Duration(seconds: 2),
                          );
                        },
                      ),
                    ],
                  ),
                  Text(
                    dua.titleUr,
                    textAlign: TextAlign.right,
                    textDirection: TextDirection.rtl,
                    style: GoogleFonts.notoNastaliqUrdu(
                      fontSize: 13.5.sp,
                      height: 1.9,
                    ),
                  ),
                  8.vSpace,
                  Text(
                    dua.arabicText,
                    textAlign: TextAlign.right,
                    textDirection: TextDirection.rtl,
                    style: AppTheme.quranTextStyle(
                      context: context,
                      fontSize: 22.sp,
                      height: 1.9,
                    ),
                  ),
                  10.vSpace,
                  Text(
                    dua.urduTranslation,
                    textAlign: TextAlign.right,
                    textDirection: TextDirection.rtl,
                    style: GoogleFonts.notoNastaliqUrdu(
                      fontSize: 14.5.sp,
                      height: 2.0,
                      color: context.appColors.urduTranslationText,
                    ),
                  ),
                  8.vSpace,
                  Text(
                    dua.englishTranslation,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13.sp,
                      height: 1.5,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  6.vSpace,
                  Text(
                    dua.reference,
                    style: textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}