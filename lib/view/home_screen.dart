import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import '../models/prayer_timing_model.dart';
import '../res/components/daily_reflection_carousel.dart';
import '../res/constants/app_constants.dart';
import '../res/constants/app_strings.dart';
import '../res/responsive/responsive_extensions.dart';
import '../res/responsive/responsive_scroll_body.dart';
import '../res/responsive/responsive_utils.dart';
import '../res/routes/app_routes.dart';
import '../res/theme/app_theme.dart';
import '../view_model/audio_quran_controller.dart';
import '../view_model/home_controller.dart';
import '../view_model/prayer_qibla_controller.dart';
import '../view_model/quran_reader_controller.dart';
import 'islamic_calendar_screen.dart';
import 'masnoon_duas_screen.dart';
import 'others_hub_screen.dart';
import 'qibla_finder_screen.dart';

/// Main Dashboard screen hosting:
/// - AppBar with Noor Al-Quran title, live Hijri/Gregorian date pill, and theme toggle
/// - Live Ayah/Hadith reflection ticker with status image export
/// - Location-locked Prayer & Sun Timings card (including Sunrise and Sunset)
/// - Audio Tilawat player shortcut & Offline Quran progress shortcut
/// - Quick-access Islamic Essentials (Qibla Finder, Masnoon Duas, Tasbih, Calendar)
class HomeScreen extends GetView<HomeController> {
  const HomeScreen({super.key});

  PrayerQiblaController _resolvePrayerController() {
    return Get.isRegistered<PrayerQiblaController>()
        ? Get.find<PrayerQiblaController>()
        : Get.put<PrayerQiblaController>(
      PrayerQiblaController(),
      permanent: true,
    );
  }

  void _openIslamicCalendar() {
    Get.to<void>(() => const IslamicCalendarScreen());
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final PrayerQiblaController prayerCtrl = _resolvePrayerController();

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 12.sz,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 30.sz,
              height: 30.sz,
              decoration: BoxDecoration(
                gradient: context.appColors.heroGradient,
                borderRadius: BorderRadius.circular(9.r),
              ),
              child: Icon(
                Icons.menu_book_rounded,
                size: 17.sz,
                color: context.appColors.onHeroPrimary,
              ),
            ),
            8.hSpace,
            Flexible(
              child: Text(
                AppConstants.appName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          // Live Hijri & Solar Date Pill -> Opens Year/Month Calendar
          Obx(() {
            final bool isUrdu = controller.settingsService.isUrdu;
            final PrayerScheduleData? liveSchedule =
                prayerCtrl.prayerSchedule.value;
            final String hijriLabel = (liveSchedule != null &&
                liveSchedule.hijriDate.trim().isNotEmpty)
                ? liveSchedule.hijriDate
                : controller.todayDateInfo.value.formattedHijri(isUrdu: isUrdu);
            final String solarLabel =
            DateFormat('EEE, d MMM yyyy').format(DateTime.now());

            return Tooltip(
              message: AppStrings.openCalendarTooltip.tr,
              child: InkWell(
                borderRadius: BorderRadius.circular(12.r),
                onTap: _openIslamicCalendar,
                child: Container(
                  constraints: BoxConstraints(maxWidth: 168.sz),
                  padding: ResponsiveUtils.symmetricPadding(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: context.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12.r),
                    border: Border.all(
                      color: context.colorScheme.primary.withValues(alpha: 0.25),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Flexible(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: <Widget>[
                            Text(
                              hijriLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.textTheme.labelSmall?.copyWith(
                                fontSize: 9.5.sp,
                                fontWeight: FontWeight.w700,
                                color: context.colorScheme.onPrimaryContainer,
                              ),
                            ),
                            Text(
                              solarLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.textTheme.labelSmall?.copyWith(
                                fontSize: 8.5.sp,
                                color: context.colorScheme.onPrimaryContainer
                                    .withValues(alpha: 0.82),
                              ),
                            ),
                          ],
                        ),
                      ),
                      5.hSpace,
                      Icon(
                        Icons.calendar_month_rounded,
                        size: 16.sz,
                        color: context.colorScheme.onPrimaryContainer,
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
          2.hSpace,

          // Theme Mode Toggle Button
          IconButton(
            tooltip: isDark
                ? AppStrings.switchToLightTheme.tr
                : AppStrings.switchToDarkTheme.tr,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.all(6.sz),
            constraints: BoxConstraints(
              minWidth: 34.sz,
              minHeight: 34.sz,
            ),
            onPressed: () => controller.toggleTheme(context),
            icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              size: 19.sz,
            ),
          ),
          6.hSpace,
        ],
      ),
      body: ResponsiveScrollBody(
        onRefresh: () async {
          await Future.wait<void>(<Future<void>>[
            controller.loadLiveDailyFeed(forceRefresh: true),
            prayerCtrl.refreshPrayerScheduleOnly(),
          ]);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // 1. Live Ayah & Hadith Reflection Carousel
            Obx(
                  () => DailyReflectionCarousel(
                dateInfo: controller.todayDateInfo.value,
                items: controller.dailyFeed.toList(),
                pageController: controller.tickerPageController,
                activeIndex: controller.currentSlideIndex.value,
                isUrdu: controller.settingsService.isUrdu,
                isLoadingFeed: controller.isFeedLoading.value,
                isPaused: controller.isTickerPaused.value,
                isSavingStatus: controller.isSavingStatus.value,
                onPageChanged: controller.onTickerPageChanged,
                onUserDragStart: controller.pauseAutoSlideOnDrag,
                onUserDragEnd: controller.resumeAutoSlideAfterDrag,
                onTogglePause: controller.toggleTickerPause,
                onRefreshTap: () =>
                    controller.loadLiveDailyFeed(forceRefresh: true),
                onDownloadStatusTap: (item) =>
                    controller.saveItemAsStatusImage(context, item),
              ),
            ),
            14.vSpace,

            // 2. Location-Locked Prayer & Sun Timings Card (Fajr, Sunrise, Dhuhr, Asr, Maghrib, Sunset, Isha)
            _buildPrayerAndSunCard(context, prayerCtrl),
            14.vSpace,

            // 3. Audio Tilawat Player Bar Card
            _buildAudioTilawatCard(context),
            12.vSpace,

            // 4. Offline Quran Recitation Card
            _buildOfflineQuranCard(context),
            12.vSpace,

            // 5. Quran Tilawat Correction Module Card
            _buildQuranCorrectionCard(context),
            16.vSpace,

            // 6. Islamic Essentials Section
            Text(
              AppStrings.islamicEssentialsTitle.tr,
              style: context.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            10.vSpace,
            _buildIslamicEssentialsRow(context),
            24.vSpace,
          ],
        ),
      ),
    );
  }

  /// Displays saved location (kept locked until refreshed), next prayer countdown,
  /// and all 7 daily slots including Sunrise and Sunset.
  Widget _buildPrayerAndSunCard(
      BuildContext context,
      PrayerQiblaController prayerCtrl,
      ) {
    final ColorScheme colors = context.colorScheme;
    final TextTheme textTheme = context.textTheme;

    return Obx(() {
      final loc = prayerCtrl.savedLocation.value;
      final PrayerScheduleData? schedule = prayerCtrl.prayerSchedule.value;
      final String nextLabel = prayerCtrl.nextPrayerLabel.value;
      final String countdown = prayerCtrl.nextPrayerCountdown.value;
      final bool isLoading = prayerCtrl.isLoadingPrayer.value;

      final List<PrayerSlotItem> slots = schedule?.orderedSlots ??
          const <PrayerSlotItem>[
            PrayerSlotItem(keyName: 'Fajr', label: 'Fajr', time24Or12: '--:--'),
            PrayerSlotItem(
              keyName: 'Sunrise',
              label: 'Sunrise',
              time24Or12: '--:--',
              isSunEvent: true,
            ),
            PrayerSlotItem(
              keyName: 'Dhuhr',
              label: 'Dhuhr',
              time24Or12: '--:--',
            ),
            PrayerSlotItem(keyName: 'Asr', label: 'Asr', time24Or12: '--:--'),
            PrayerSlotItem(
              keyName: 'Maghrib',
              label: 'Maghrib',
              time24Or12: '--:--',
            ),
            PrayerSlotItem(
              keyName: 'Sunset',
              label: 'Sunset',
              time24Or12: '--:--',
              isSunEvent: true,
            ),
            PrayerSlotItem(keyName: 'Isha', label: 'Isha', time24Or12: '--:--'),
          ];

      return Container(
        padding: ResponsiveUtils.allPadding(14),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(18.r),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Header Row: Saved Location + Refresh GPS Button + Next Prayer Countdown
            Row(
              children: <Widget>[
                Icon(
                  Icons.location_on_rounded,
                  size: 17.sz,
                  color: colors.primary,
                ),
                4.hSpace,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        loc.displayLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Next: $nextLabel in $countdown',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh Device Location',
                  visualDensity: VisualDensity.compact,
                  onPressed:
                  isLoading ? null : prayerCtrl.refreshDeviceGpsLocation,
                  icon: isLoading
                      ? SizedBox(
                    width: 16.sz,
                    height: 16.sz,
                    child: const CircularProgressIndicator(strokeWidth: 2),
                  )
                      : Icon(
                    Icons.my_location_rounded,
                    size: 18.sz,
                    color: colors.primary,
                  ),
                ),
              ],
            ),
            10.vSpace,

            // Horizontal Scrollable Strip for Fajr, Sunrise, Dhuhr, Asr, Maghrib, Sunset, Isha
            SizedBox(
              height: 76.sz,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: slots.length,
                separatorBuilder: (_, __) => 8.hSpace,
                itemBuilder: (BuildContext _, int index) {
                  final PrayerSlotItem slot = slots[index];
                  final bool isUpcoming = !slot.isSunEvent &&
                      slot.keyName.toLowerCase() == nextLabel.toLowerCase();

                  final Color tileBg = isUpcoming
                      ? colors.primaryContainer
                      : slot.isSunEvent
                      ? colors.secondaryContainer.withValues(alpha: 0.45)
                      : colors.surfaceContainerHighest
                      .withValues(alpha: 0.5);

                  final Color borderClr = isUpcoming
                      ? colors.primary
                      : slot.isSunEvent
                      ? colors.secondary.withValues(alpha: 0.55)
                      : colors.outlineVariant;

                  return Container(
                    width: 76.sz,
                    padding: ResponsiveUtils.symmetricPadding(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: tileBg,
                      borderRadius: BorderRadius.circular(14.r),
                      border: Border.all(
                        color: borderClr,
                        width: isUpcoming ? 1.4 : 0.9,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(
                          _iconForPrayerSlot(slot.keyName),
                          size: 16.sz,
                          color: isUpcoming
                              ? colors.primary
                              : slot.isSunEvent
                              ? colors.secondary
                              : colors.onSurfaceVariant,
                        ),
                        3.vSpace,
                        Text(
                          slot.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelSmall?.copyWith(
                            fontSize: 10.sp,
                            fontWeight: FontWeight.w700,
                            color: isUpcoming
                                ? colors.onPrimaryContainer
                                : colors.onSurface,
                          ),
                        ),
                        2.vSpace,
                        Text(
                          slot.time24Or12,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelSmall?.copyWith(
                            fontSize: 10.5.sp,
                            fontWeight: FontWeight.w800,
                            color: isUpcoming
                                ? colors.primary
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      );
    });
  }

  IconData _iconForPrayerSlot(String keyName) {
    switch (keyName) {
      case 'Fajr':
        return Icons.nights_stay_outlined;
      case 'Sunrise':
        return Icons.wb_twilight_rounded;
      case 'Dhuhr':
        return Icons.wb_sunny_rounded;
      case 'Asr':
        return Icons.sunny_snowing;
      case 'Maghrib':
        return Icons.nights_stay_rounded;
      case 'Sunset':
        return Icons.wb_twilight_outlined;
      case 'Isha':
      default:
        return Icons.bedtime_rounded;
    }
  }

  Widget _buildAudioTilawatCard(BuildContext context) {
    final AudioQuranController audioCtrl = Get.find<AudioQuranController>();

    return Obx(() {
      final activeSurah = audioCtrl.currentSurah.value;
      final bool isPlaying = audioCtrl.isPlaying.value;

      return Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16.r),
          onTap: () => Get.toNamed<void>(AppRoutes.audioQuran),
          child: Padding(
            padding: ResponsiveUtils.allPadding(14),
            child: Row(
              children: <Widget>[
                Container(
                  width: 48.sz,
                  height: 48.sz,
                  decoration: BoxDecoration(
                    gradient: context.appColors.heroGradient,
                    borderRadius: BorderRadius.circular(14.r),
                  ),
                  child: Icon(
                    isPlaying
                        ? Icons.graphic_eq_rounded
                        : Icons.headphones_rounded,
                    size: 24.sz,
                    color: context.appColors.onHeroSecondary,
                  ),
                ),
                12.hSpace,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        activeSurah != null
                            ? 'Surah ${activeSurah.englishName} (${activeSurah.arabicName})'
                            : AppStrings.audioTilawatTitle.tr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.titleMedium,
                      ),
                      3.vSpace,
                      Text(
                        activeSurah != null
                            ? audioCtrl.selectedQari.value.name
                            : AppStrings.audioTilawatSubtitle.tr,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                8.hSpace,
                Container(
                  padding: ResponsiveUtils.symmetricPadding(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: context.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(20.r),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 16.sz,
                        color: context.colorScheme.onPrimaryContainer,
                      ),
                      2.hSpace,
                      Text(
                        isPlaying ? 'Playing' : AppStrings.openPlayerLabel.tr,
                        style: context.textTheme.labelSmall?.copyWith(
                          color: context.colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }

  Widget _buildOfflineQuranCard(BuildContext context) {
    final QuranReaderController quranCtrl = Get.find<QuranReaderController>();

    return Obx(() {
      final int surah = controller.settingsService.lastReadSurah.value;
      final int ayah = controller.settingsService.lastReadAyah.value;

      return Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16.r),
          onTap: () => Get.toNamed<void>(AppRoutes.quranIndex),
          child: Padding(
            padding: ResponsiveUtils.allPadding(14),
            child: Row(
              children: <Widget>[
                Container(
                  width: 48.sz,
                  height: 48.sz,
                  decoration: BoxDecoration(
                    color: context.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(14.r),
                  ),
                  child: Icon(
                    Icons.menu_book_rounded,
                    size: 24.sz,
                    color: context.colorScheme.onPrimaryContainer,
                  ),
                ),
                12.hSpace,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        AppStrings.offlineQuranTitle.tr,
                        style: context.textTheme.titleMedium,
                      ),
                      3.vSpace,
                      Text(
                        AppStrings.offlineQuranSubtitle.tr,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                8.hSpace,
                InkWell(
                  borderRadius: BorderRadius.circular(12.r),
                  onTap: () => quranCtrl.openSurah(
                    surahNumber: surah,
                    initialAyah: ayah,
                  ),
                  child: Container(
                    padding: ResponsiveUtils.symmetricPadding(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: context.colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                    child: Column(
                      children: <Widget>[
                        Text(
                          AppStrings.continueReadingLabel.tr,
                          style: context.textTheme.labelSmall?.copyWith(
                            fontSize: 10.sp,
                            color: context.colorScheme.onSecondaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '$surah:$ayah',
                          style: context.textTheme.labelMedium?.copyWith(
                            color: context.colorScheme.onSecondaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }

  Widget _buildQuranCorrectionCard(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16.r),
        onTap: () {},
        child: Padding(
          padding: ResponsiveUtils.allPadding(14),
          child: Row(
            children: <Widget>[
              Container(
                width: 48.sz,
                height: 48.sz,
                decoration: BoxDecoration(
                  color: context.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(14.r),
                ),
                child: Icon(
                  Icons.mic_rounded,
                  size: 24.sz,
                  color: context.colorScheme.onPrimaryContainer,
                ),
              ),
              12.hSpace,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Wrap(
                      spacing: 8.sz,
                      runSpacing: 4.sz,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          AppStrings.featureTilawatTitle.tr,
                          style: context.textTheme.titleMedium,
                        ),
                        Container(
                          padding: ResponsiveUtils.symmetricPadding(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: context.colorScheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(8.r),
                          ),
                          child: Text(
                            AppStrings.comingSoon.tr,
                            style: context.textTheme.labelSmall?.copyWith(
                              color: context.colorScheme.onSecondaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    3.vSpace,
                    Text(
                      AppStrings.featureTilawatSubtitle.tr,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              8.hSpace,
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 15.sz,
                color: context.appColors.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIslamicEssentialsRow(BuildContext context) {
    final List<({String title, IconData icon, VoidCallback onTap})> tools =
    <({String title, IconData icon, VoidCallback onTap})>[
      (
      title: AppStrings.toolQiblaTitle.tr,
      icon: Icons.explore_rounded,
      onTap: () => Get.to<void>(() => const QiblaFinderScreen()),
      ),
      (
      title: AppStrings.toolTasbihTitle.tr,
      icon: Icons.fingerprint_rounded,
      onTap: () => Get.to<void>(() => const OthersHubScreen()),
      ),
      (
      title: AppStrings.toolDuasTitle.tr,
      icon: Icons.volunteer_activism_rounded,
      onTap: () => Get.to<void>(() => const MasnoonDuasScreen()),
      ),
    ];

    return Row(
      children: List<Widget>.generate(tools.length, (int index) {
        final tool = tools[index];
        return Expanded(
          child: Padding(
            padding: EdgeInsetsDirectional.only(
              end: index < tools.length - 1 ? 10.sz : 0,
            ),
            child: Card(
              child: InkWell(
                borderRadius: BorderRadius.circular(16.r),
                onTap: tool.onTap,
                child: Padding(
                  padding: ResponsiveUtils.symmetricPadding(
                    horizontal: 8,
                    vertical: 14,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Container(
                        width: 40.sz,
                        height: 40.sz,
                        decoration: BoxDecoration(
                          color: context.colorScheme.primaryContainer,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          tool.icon,
                          size: 20.sz,
                          color: context.colorScheme.onPrimaryContainer,
                        ),
                      ),
                      8.vSpace,
                      Text(
                        tool.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: context.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}