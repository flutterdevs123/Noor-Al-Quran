import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../res/responsive/responsive_extensions.dart';
import '../res/responsive/responsive_scroll_body.dart';
import '../res/responsive/responsive_utils.dart';
import '../res/theme/app_theme.dart';
import '../view_model/prayer_qibla_controller.dart';
import 'islamic_calendar_screen.dart';
import 'masnoon_duas_screen.dart';
import 'qibla_finder_screen.dart';

/// Hub screen under the `Others` navigation tab housing Masnoon Duas,
/// Qibla Finder, Digital Tasbih, and the Hijri/Solar Calendar.
class OthersHubScreen extends StatelessWidget {
  const OthersHubScreen({super.key});

  void _openDigitalTasbihSheet(BuildContext context) {
    final PrayerQiblaController ctrl = Get.find<PrayerQiblaController>();
    final TextTheme textTheme = Theme.of(context).textTheme;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext ctx) {
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20.sz, 8.sz, 20.sz, 24.sz),
            child: Obx(() {
              final int count = ctrl.tasbihCount.value;
              final int target = ctrl.tasbihTarget.value;
              final double progress =
              target > 0 ? (count % target) / target : 0.0;

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    'Digital Tasbih',
                    style: textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  12.vSpace,
                  Wrap(
                    spacing: 8.sz,
                    children: <Widget>[
                      ChoiceChip(
                        label: const Text('SubhanAllah (33)'),
                        selected: target == 33 &&
                            ctrl.activeZikrArabic.value.contains('سُبْحَانَ'),
                        onSelected: (_) => ctrl.setTasbihPreset(
                          arabic: 'سُبْحَانَ اللَّهِ',
                          urdu: 'اللہ پاک ہے',
                          target: 33,
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('Alhamdulillah (33)'),
                        selected: target == 33 &&
                            ctrl.activeZikrArabic.value.contains('الْحَمْدُ'),
                        onSelected: (_) => ctrl.setTasbihPreset(
                          arabic: 'الْحَمْدُ لِلَّهِ',
                          urdu: 'سب تعریف اللہ کے لیے ہے',
                          target: 33,
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('AllahuAkbar (34)'),
                        selected: target == 34,
                        onSelected: (_) => ctrl.setTasbihPreset(
                          arabic: 'اللَّهُ أَكْبَرُ',
                          urdu: 'اللہ سب سے بڑا ہے',
                          target: 34,
                        ),
                      ),
                    ],
                  ),
                  18.vSpace,
                  Text(
                    ctrl.activeZikrArabic.value,
                    textDirection: TextDirection.rtl,
                    style: AppTheme.quranTextStyle(
                      context: context,
                      fontSize: 28.sp,
                    ),
                  ),
                  4.vSpace,
                  Text(
                    ctrl.activeZikrUrdu.value,
                    style: textTheme.bodyMedium,
                  ),
                  20.vSpace,
                  GestureDetector(
                    onTap: ctrl.incrementTasbih,
                    child: SizedBox(
                      width: 148.sz,
                      height: 148.sz,
                      child: Stack(
                        alignment: Alignment.center,
                        children: <Widget>[
                          SizedBox.expand(
                            child: CircularProgressIndicator(
                              value: progress == 0 && count > 0 ? 1.0 : progress,
                              strokeWidth: 9.sz,
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                '$count',
                                style: textTheme.headlineMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                'Target: $target',
                                style: textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  18.vSpace,
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      OutlinedButton.icon(
                        onPressed: ctrl.resetTasbih,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Reset'),
                      ),
                      12.hSpace,
                      FilledButton.icon(
                        onPressed: ctrl.incrementTasbih,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Count +1'),
                      ),
                    ],
                  ),
                ],
              );
            }),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Others & Essentials'),
        centerTitle: true,
      ),
      body: ResponsiveScrollBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildHubTile(
              context: context,
              colors: colors,
              textTheme: textTheme,
              icon: Icons.volunteer_activism_rounded,
              title: 'Masnoon Duas',
              subtitle:
              'Authentic daily supplications with Arabic, Urdu & English',
              onTap: () => Get.to<void>(() => const MasnoonDuasScreen()),
            ),
            12.vSpace,
            _buildHubTile(
              context: context,
              colors: colors,
              textTheme: textTheme,
              icon: Icons.explore_rounded,
              title: 'Qibla Finder',
              subtitle:
              'Kaaba direction compass, bearing degrees & distance',
              onTap: () => Get.to<void>(() => const QiblaFinderScreen()),
            ),
            12.vSpace,
            _buildHubTile(
              context: context,
              colors: colors,
              textTheme: textTheme,
              icon: Icons.fingerprint_rounded,
              title: 'Digital Tasbih',
              subtitle: 'Daily Zikr counter with preset & custom targets',
              onTap: () => _openDigitalTasbihSheet(context),
            ),
            12.vSpace,
            _buildHubTile(
              context: context,
              colors: colors,
              textTheme: textTheme,
              icon: Icons.calendar_month_rounded,
              title: 'Islamic & Solar Calendar',
              subtitle:
              'Select any year/month with live Hijri & solar dates',
              onTap: () => Get.to<void>(() => const IslamicCalendarScreen()),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHubTile({
    required BuildContext context,
    required ColorScheme colors,
    required TextTheme textTheme,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 0,
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16.r),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: ListTile(
        contentPadding: ResponsiveUtils.allPadding(14),
        leading: Container(
          width: 46.sz,
          height: 46.sz,
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(12.r),
          ),
          child: Icon(icon, color: colors.onPrimaryContainer),
        ),
        title: Text(
          title,
          style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(subtitle, style: textTheme.bodySmall),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}