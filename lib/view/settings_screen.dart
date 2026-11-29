import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../repositories/prayer_location_repository.dart';
import '../res/constants/app_constants.dart';
import '../res/responsive/responsive_extensions.dart';
import '../res/responsive/responsive_scroll_body.dart';
import '../res/responsive/responsive_utils.dart';
import '../res/services/settings_service.dart';
import '../res/theme/app_theme.dart';
import '../view_model/prayer_qibla_controller.dart';
import '../view_model/settings_controller.dart';

/// Dedicated Settings screen accessible from the bottom navigation bar.
/// Provides controls for persistent location, prayer alerts, Quran reader
/// modes, typography sliders, theme/language, and saved bookmarks.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  SettingsController _resolveController() {
    return Get.isRegistered<SettingsController>()
        ? Get.find<SettingsController>()
        : Get.put<SettingsController>(SettingsController());
  }

  @override
  Widget build(BuildContext context) {
    final SettingsController controller = _resolveController();
    final SettingsService settings = controller.settingsService;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        centerTitle: true,
      ),
      body: ResponsiveScrollBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildLocationAndFiqhCard(context, controller, textTheme),
            14.vSpace,
            _buildPrayerNotificationsCard(context, controller, settings, textTheme),
            14.vSpace,
            _buildQuranReaderSettingsCard(context, controller, settings, textTheme),
            14.vSpace,
            _buildAppearanceAndLanguageCard(context, controller, settings, textTheme),
            14.vSpace,
            _buildBookmarksAndAboutCard(context, controller, settings, textTheme),
            20.vSpace,
          ],
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required BuildContext context,
    required IconData icon,
    required String title,
    required List<Widget> children,
    Widget? trailing,
  }) {
    final ColorScheme colors = context.colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Container(
      padding: ResponsiveUtils.allPadding(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 36.sz,
                height: 36.sz,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Icon(
                  icon,
                  size: 19.sz,
                  color: colors.onPrimaryContainer,
                ),
              ),
              10.hSpace,
              Expanded(
                child: Text(
                  title,
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          12.vSpace,
          ...children,
        ],
      ),
    );
  }

  Widget _buildLocationAndFiqhCard(
      BuildContext context,
      SettingsController controller,
      TextTheme textTheme,
      ) {
    final PrayerQiblaController? prayerCtrl = controller.prayerController;
    final ColorScheme colors = context.colorScheme;

    if (prayerCtrl == null) {
      return const SizedBox.shrink();
    }

    return Obx(() {
      final loc = prayerCtrl.savedLocation.value;
      final bool isBusy = prayerCtrl.isLoadingPrayer.value;
      final String matchedPreset = PrayerLocationRepository.availableCities
          .contains(loc.displayLabel)
          ? loc.displayLabel
          : PrayerLocationRepository.availableCities.first;

      return _buildSectionCard(
        context: context,
        icon: Icons.location_on_rounded,
        title: 'Location & Prayer Calculation',
        trailing: IconButton(
          tooltip: 'Refresh GPS Location',
          onPressed: isBusy ? null : controller.refreshGpsLocation,
          icon: isBusy
              ? SizedBox(
            width: 18.sz,
            height: 18.sz,
            child: const CircularProgressIndicator(strokeWidth: 2),
          )
              : Icon(Icons.my_location_rounded, color: colors.primary),
        ),
        children: <Widget>[
          Container(
            padding: ResponsiveUtils.symmetricPadding(
              horizontal: 12,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              color: colors.primaryContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(12.r),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  loc.displayLabel,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.onPrimaryContainer,
                  ),
                ),
                2.vSpace,
                Text(
                  'Locked until refreshed • ${loc.methodName}',
                  style: textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          12.vSpace,
          Text('Select City Manually', style: textTheme.labelLarge),
          6.vSpace,
          Container(
            padding: ResponsiveUtils.symmetricPadding(
              horizontal: 12,
              vertical: 2,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12.r),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
                value: matchedPreset,
                items: PrayerLocationRepository.availableCities
                    .map(
                      (String city) => DropdownMenuItem<String>(
                    value: city,
                    child: Text(city, style: textTheme.bodyMedium),
                  ),
                )
                    .toList(),
                onChanged: (String? selected) {
                  if (selected != null) {
                    controller.selectPresetCity(selected);
                  }
                },
              ),
            ),
          ),
          14.vSpace,
          Text('Juristic School (Asr Timing)', style: textTheme.labelLarge),
          8.vSpace,
          SegmentedButton<String>(
            segments: const <ButtonSegment<String>>[
              ButtonSegment<String>(
                value: 'HANFI',
                label: Text('Hanafi'),
              ),
              ButtonSegment<String>(
                value: 'SHAFI',
                label: Text('Shafi\'i / Maliki'),
              ),
            ],
            selected: <String>{loc.schoolName},
            onSelectionChanged: (Set<String> selection) {
              if (selection.isNotEmpty) {
                controller.updateFiqhSchool(selection.first);
              }
            },
          ),
        ],
      );
    });
  }

  Widget _buildPrayerNotificationsCard(
      BuildContext context,
      SettingsController controller,
      SettingsService settings,
      TextTheme textTheme,
      ) {
    return Obx(() {
      return _buildSectionCard(
        context: context,
        icon: Icons.notifications_active_rounded,
        title: 'Prayer Time Notifications',
        children: <Widget>[
          Text(
            'Receive an alert when each obligatory prayer window begins.',
            style: textTheme.bodySmall,
          ),
          8.vSpace,
          ...SettingsController.prayerAlertOrder.map((String prayerName) {
            final bool enabled = settings.isPrayerNotifyEnabled(prayerName);
            return SwitchListTile(
              contentPadding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              title: Text('$prayerName Prayer Alert'),
              subtitle: Text('Notify when $prayerName time starts'),
              value: enabled,
              onChanged: (bool val) =>
                  settings.setPrayerNotifyEnabled(prayerName, val),
            );
          }),
          const Divider(height: 16),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            title: const Text('Daily Tilawat Reminder'),
            subtitle: const Text('Reminder for daily Quran recitation'),
            value: settings.tilawatNotifyMe.value,
            onChanged: settings.setTilawatNotifyMe,
          ),
        ],
      );
    });
  }

  Widget _buildQuranReaderSettingsCard(
      BuildContext context,
      SettingsController controller,
      SettingsService settings,
      TextTheme textTheme,
      ) {
    return Obx(() {
      return _buildSectionCard(
        context: context,
        icon: Icons.menu_book_rounded,
        title: 'Quran Reader & Typography',
        trailing: TextButton(
          onPressed: controller.resetTypographyDefaults,
          child: const Text('Reset'),
        ),
        children: <Widget>[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            title: const Text('Madani Mushaf Mode (15-Line)'),
            subtitle: const Text('Page-by-page Mushaf layout with 3D flip'),
            value: settings.isMushaf16LineMode.value,
            onChanged: settings.setMushaf16LineMode,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            title: const Text('Urdu Translation (اردو ترجمہ)'),
            subtitle: const Text('Fateh Muhammad Jalandhry (Nastaliq)'),
            value: settings.showUrduTranslation.value,
            onChanged: settings.setShowUrduTranslation,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            title: const Text('English Translation'),
            subtitle: const Text('Muhammad Asad'),
            value: settings.showEnglishTranslation.value,
            onChanged: settings.setShowEnglishTranslation,
          ),
          8.vSpace,
          Text(
            'Arabic Font Size (${settings.quranFontSize.value.toInt()} pt)',
            style: textTheme.labelLarge,
          ),
          Slider(
            min: AppConstants.minQuranFontSize,
            max: AppConstants.maxQuranFontSize,
            value: settings.quranFontSize.value,
            onChanged: settings.setQuranFontSize,
          ),
          Text(
            'Arabic Line Spacing (${settings.quranLineHeight.value.toStringAsFixed(2)}x)',
            style: textTheme.labelLarge,
          ),
          Slider(
            min: 1.55,
            max: 2.55,
            value: settings.quranLineHeight.value,
            onChanged: settings.setQuranLineHeight,
          ),
          Text(
            'Translation Font Size (${settings.translationFontSize.value.toInt()} pt)',
            style: textTheme.labelLarge,
          ),
          Slider(
            min: AppConstants.minTranslationFontSize,
            max: AppConstants.maxTranslationFontSize,
            value: settings.translationFontSize.value,
            onChanged: settings.setTranslationFontSize,
          ),
        ],
      );
    });
  }

  Widget _buildAppearanceAndLanguageCard(
      BuildContext context,
      SettingsController controller,
      SettingsService settings,
      TextTheme textTheme,
      ) {
    return Obx(() {
      return _buildSectionCard(
        context: context,
        icon: Icons.palette_outlined,
        title: 'Appearance & Language',
        children: <Widget>[
          Text('Theme Mode', style: textTheme.labelLarge),
          8.vSpace,
          SegmentedButton<ThemeMode>(
            segments: const <ButtonSegment<ThemeMode>>[
              ButtonSegment<ThemeMode>(
                value: ThemeMode.system,
                label: Text('System'),
              ),
              ButtonSegment<ThemeMode>(
                value: ThemeMode.light,
                label: Text('Light'),
              ),
              ButtonSegment<ThemeMode>(
                value: ThemeMode.dark,
                label: Text('Dark'),
              ),
            ],
            selected: <ThemeMode>{settings.themeMode.value},
            onSelectionChanged: (Set<ThemeMode> selection) {
              if (selection.isNotEmpty) {
                controller.updateThemeMode(selection.first);
              }
            },
          ),
          14.vSpace,
          Text('Interface Language', style: textTheme.labelLarge),
          8.vSpace,
          SegmentedButton<String>(
            segments: const <ButtonSegment<String>>[
              ButtonSegment<String>(
                value: 'en',
                label: Text('English'),
              ),
              ButtonSegment<String>(
                value: 'ur',
                label: Text('اردو'),
              ),
            ],
            selected: <String>{settings.currentLocale.value.languageCode},
            onSelectionChanged: (Set<String> selection) {
              if (selection.isNotEmpty) {
                final Locale nextLocale = selection.first == 'ur'
                    ? SettingsService.urduLocale
                    : SettingsService.englishLocale;
                controller.updateLocale(nextLocale);
              }
            },
          ),
        ],
      );
    });
  }

  Widget _buildBookmarksAndAboutCard(
      BuildContext context,
      SettingsController controller,
      SettingsService settings,
      TextTheme textTheme,
      ) {
    return Obx(() {
      final List<String> bookmarks = settings.bookmarkedAyahs;

      return _buildSectionCard(
        context: context,
        icon: Icons.bookmarks_outlined,
        title: 'Saved Bookmarks & App Info',
        children: <Widget>[
          if (bookmarks.isEmpty)
            Text(
              'No bookmarked Ayahs yet. Tap the bookmark icon on any Ayah while reading.',
              style: textTheme.bodySmall,
            )
          else
            Wrap(
              spacing: 8.sz,
              runSpacing: 8.sz,
              children: bookmarks.map((String key) {
                return ActionChip(
                  avatar: const Icon(Icons.bookmark_rounded, size: 16),
                  label: Text('Ayah $key'),
                  onPressed: () => controller.openBookmarkedAyah(key),
                );
              }).toList(),
            ),
          12.vSpace,
          const Divider(height: 1),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.verified_outlined),
            title: const Text('Data Sources & Attributions'),
            subtitle: const Text('Verified Quran, Hadith & Prayer APIs'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: controller.openCreditsScreen,
          ),
        ],
      );
    });
  }
}