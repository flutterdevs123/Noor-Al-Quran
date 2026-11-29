import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/daily_inspiration_model.dart';
import '../../models/islamic_date_info_model.dart';
import '../constants/app_strings.dart';
import '../responsive/responsive_extensions.dart';
import '../responsive/responsive_utils.dart';
import '../theme/app_theme.dart';

/// Top hero card displaying:
/// - Special Islamic occasion banner (when applicable)
/// - Live Ayah & Hadith infinite loop with Pause/Resume control
/// - Full-text inspection sheet on tap & Download as Status Image action
/// - Clean bottom Reference bar
class DailyReflectionCarousel extends StatelessWidget {
  final IslamicDateInfoModel dateInfo;
  final List<DailyInspirationModel> items;
  final PageController pageController;
  final int activeIndex;
  final bool isUrdu;
  final bool isLoadingFeed;
  final bool isPaused;
  final bool isSavingStatus;
  final ValueChanged<int> onPageChanged;
  final VoidCallback onUserDragStart;
  final VoidCallback onUserDragEnd;
  final VoidCallback onTogglePause;
  final VoidCallback onRefreshTap;
  final ValueChanged<DailyInspirationModel> onDownloadStatusTap;

  const DailyReflectionCarousel({
    super.key,
    required this.dateInfo,
    required this.items,
    required this.pageController,
    required this.activeIndex,
    required this.isUrdu,
    required this.isLoadingFeed,
    required this.isPaused,
    required this.isSavingStatus,
    required this.onPageChanged,
    required this.onUserDragStart,
    required this.onUserDragEnd,
    required this.onTogglePause,
    required this.onRefreshTap,
    required this.onDownloadStatusTap,
  });

  void _openFullReflectionSheet(
      BuildContext context,
      DailyInspirationModel item,
      ) {
    final bool wasPaused = isPaused;
    if (!wasPaused) {
      onTogglePause();
    }

    final String translation = item.localizedTranslation(isUrdu: isUrdu);
    final String reference = item.localizedReference(isUrdu: isUrdu);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.58,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          builder: (BuildContext _, ScrollController scrollCtrl) {
            return SafeArea(
              top: false,
              child: Padding(
                padding: ResponsiveUtils.symmetricPadding(
                  horizontal: 18,
                  vertical: 6,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            item.isAyah
                                ? AppStrings.dailyAyahBadge.tr
                                : AppStrings.dailyHadithBadge.tr,
                            style: context.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: isSavingStatus
                              ? null
                              : () {
                            Navigator.of(ctx).pop();
                            onDownloadStatusTap(item);
                          },
                          icon: Icon(Icons.download_rounded, size: 18.sz),
                          label: Text(AppStrings.downloadStatusTooltip.tr),
                        ),
                      ],
                    ),
                    8.vSpace,
                    const Divider(height: 1),
                    Expanded(
                      child: ListView(
                        controller: scrollCtrl,
                        padding: EdgeInsets.symmetric(vertical: 14.sz),
                        children: <Widget>[
                          Text(
                            item.arabicText,
                            textDirection: TextDirection.rtl,
                            textAlign: TextAlign.right,
                            style: item.isAyah
                                ? AppTheme.quranTextStyle(
                              context: context,
                              fontSize: 23.sp,
                              height: 2.0,
                            )
                                : AppTheme.arabicHadithTextStyle(
                              context: context,
                              fontSize: 21.sp,
                              height: 1.9,
                            ),
                          ),
                          16.vSpace,
                          Text(
                            translation,
                            textDirection:
                            isUrdu ? TextDirection.rtl : TextDirection.ltr,
                            textAlign:
                            isUrdu ? TextAlign.right : TextAlign.left,
                            style: isUrdu
                                ? GoogleFonts.notoNastaliqUrdu(
                              fontSize: 16.sp,
                              height: 2.1,
                              letterSpacing: 0,
                              color:
                              context.appColors.urduTranslationText,
                            )
                                : context.textTheme.bodyLarge?.copyWith(
                              height: 1.6,
                            ),
                          ),
                          16.vSpace,
                          Container(
                            padding: ResponsiveUtils.allPadding(12),
                            decoration: BoxDecoration(
                              color: context.colorScheme.primaryContainer
                                  .withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(12.r),
                            ),
                            child: Text(
                              reference,
                              style: context.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: context.colorScheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool hasOccasion = dateInfo.hasSpecialOccasion;
    final double feedHeight = isUrdu ? 268.sz : 236.sz;

    return Container(
      decoration: BoxDecoration(
        gradient: context.appColors.heroGradient,
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(
          color: context.appColors.onHeroSecondary.withValues(alpha: 0.45),
          width: 1,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: context.colorScheme.shadow,
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20.r),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Special Islamic Occasion Strip
            if (hasOccasion) _buildOccasionBanner(context),

            // Main Slide Area
            SizedBox(
              height: feedHeight,
              child: isLoadingFeed && items.isEmpty
                  ? _buildLoadingPlaceholder(context)
                  : _buildTickerBody(context),
            ),

            // Overflow-Safe Bottom Pagination Dots
            if (items.length > 1)
              Padding(
                padding: EdgeInsets.fromLTRB(12.sz, 2.sz, 12.sz, 10.sz),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6.sz,
                  runSpacing: 4.sz,
                  children: List<Widget>.generate(items.length, (int index) {
                    final bool isSelected = index == activeIndex;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      width: isSelected ? 18.sz : 6.sz,
                      height: 6.sz,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? context.appColors.onHeroSecondary
                            : context.appColors.onHeroPrimary
                            .withValues(alpha: 0.30),
                        borderRadius: BorderRadius.circular(4.r),
                      ),
                    );
                  }),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildOccasionBanner(BuildContext context) {
    final String title = dateInfo.localizedOccasionTitle(isUrdu: isUrdu) ?? '';
    final String subtitle =
        dateInfo.localizedOccasionSubtitle(isUrdu: isUrdu) ?? '';

    return Container(
      padding: ResponsiveUtils.symmetricPadding(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: context.appColors.onHeroSecondary.withValues(alpha: 0.16),
        border: Border(
          bottom: BorderSide(
            color: context.appColors.onHeroSecondary.withValues(alpha: 0.28),
            width: 0.8,
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.auto_awesome_rounded,
            size: 16.sz,
            color: context.appColors.onHeroSecondary,
          ),
          8.hSpace,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.labelMedium?.copyWith(
                    color: context.appColors.onHeroSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.labelSmall?.copyWith(
                      color: context.appColors.onHeroPrimary,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingPlaceholder(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          SizedBox(
            width: 24.sz,
            height: 24.sz,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: context.appColors.onHeroSecondary,
            ),
          ),
          10.vSpace,
          Text(
            AppStrings.loadingLiveFeed.tr,
            style: context.textTheme.bodySmall?.copyWith(
              color: context.appColors.onHeroMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTickerBody(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();

    return NotificationListener<ScrollNotification>(
      onNotification: (ScrollNotification notification) {
        if (notification is ScrollStartNotification &&
            notification.dragDetails != null) {
          onUserDragStart();
        } else if (notification is ScrollEndNotification) {
          onUserDragEnd();
        }
        return false;
      },
      child: PageView.builder(
        controller: pageController,
        onPageChanged: (int virtualIndex) {
          onPageChanged(virtualIndex % items.length);
        },
        itemBuilder: (BuildContext context, int virtualIndex) {
          final DailyInspirationModel item = items[virtualIndex % items.length];
          return _buildSlide(context, item);
        },
      ),
    );
  }

  Widget _buildSlide(BuildContext context, DailyInspirationModel item) {
    final String badgeLabel = item.isAyah
        ? AppStrings.dailyAyahBadge.tr
        : AppStrings.dailyHadithBadge.tr;

    final TextStyle arabicStyle = item.isAyah
        ? AppTheme.quranTextStyle(
      context: context,
      fontSize: 20.sp,
      height: 1.85,
    ).copyWith(color: context.appColors.onHeroPrimary)
        : AppTheme.arabicHadithTextStyle(
      context: context,
      fontSize: 19.sp,
      height: 1.75,
    ).copyWith(color: context.appColors.onHeroPrimary);

    final TextStyle translationStyle = isUrdu
        ? GoogleFonts.notoNastaliqUrdu(
      fontSize: 13.5.sp,
      height: 1.95,
      letterSpacing: 0,
      color: context.appColors.onHeroMuted,
    )
        : context.textTheme.bodySmall!.copyWith(
      color: context.appColors.onHeroMuted,
      fontWeight: FontWeight.w500,
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openFullReflectionSheet(context, item),
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(14.sz, 12.sz, 12.sz, 6.sz),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Top Control Row: Ayah/Hadith Badge + Pause/Resume + Download Status + Refresh
            Row(
              children: <Widget>[
                Flexible(
                  child: Container(
                    padding: ResponsiveUtils.symmetricPadding(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: context.appColors.onHeroSecondary
                          .withValues(alpha: 0.20),
                      borderRadius: BorderRadius.circular(20.r),
                      border: Border.all(
                        color: context.appColors.onHeroSecondary
                            .withValues(alpha: 0.75),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          item.isAyah
                              ? Icons.menu_book_rounded
                              : Icons.format_quote_rounded,
                          size: 13.sz,
                          color: context.appColors.onHeroSecondary,
                        ),
                        5.hSpace,
                        Flexible(
                          child: Text(
                            badgeLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.labelSmall?.copyWith(
                              color: context.appColors.onHeroSecondary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                6.hSpace,

                // Pause / Resume Auto-Swipe Button
                _buildActionChipButton(
                  context: context,
                  tooltip: isPaused
                      ? AppStrings.resumeTickerTooltip.tr
                      : AppStrings.pauseTickerTooltip.tr,
                  icon: isPaused
                      ? Icons.play_arrow_rounded
                      : Icons.pause_rounded,
                  label: isPaused
                      ? AppStrings.pausedLabel.tr
                      : AppStrings.liveLabel.tr,
                  isHighlighted: isPaused,
                  onTap: onTogglePause,
                ),
                2.hSpace,

                // Download Status Image to Gallery Button
                IconButton(
                  tooltip: AppStrings.downloadStatusTooltip.tr,
                  onPressed:
                  isSavingStatus ? null : () => onDownloadStatusTap(item),
                  constraints:
                  BoxConstraints.tightFor(width: 32.sz, height: 32.sz),
                  padding: EdgeInsets.zero,
                  icon: isSavingStatus
                      ? SizedBox(
                    width: 15.sz,
                    height: 15.sz,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: context.appColors.onHeroSecondary,
                    ),
                  )
                      : Icon(
                    Icons.download_rounded,
                    size: 19.sz,
                    color: context.appColors.onHeroSecondary,
                  ),
                ),

                // Refresh Live Feed Button
                IconButton(
                  tooltip: AppStrings.refreshFeedTooltip.tr,
                  onPressed: isLoadingFeed ? null : onRefreshTap,
                  constraints:
                  BoxConstraints.tightFor(width: 30.sz, height: 30.sz),
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.refresh_rounded,
                    size: 18.sz,
                    color:
                    context.appColors.onHeroPrimary.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
            8.vSpace,

            // Center Arabic Verse / Hadith Text (Always RTL & Right-Aligned)
            Expanded(
              flex: 3,
              child: SingleChildScrollView(
                physics: isPaused
                    ? const BouncingScrollPhysics()
                    : const NeverScrollableScrollPhysics(),
                child: Text(
                  item.arabicText,
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.right,
                  maxLines: isPaused ? null : 2,
                  overflow:
                  isPaused ? TextOverflow.visible : TextOverflow.ellipsis,
                  style: arabicStyle,
                ),
              ),
            ),
            4.vSpace,

            // Translation Text (Urdu Nastaliq RTL or English LTR)
            Expanded(
              flex: 2,
              child: SingleChildScrollView(
                physics: isPaused
                    ? const BouncingScrollPhysics()
                    : const NeverScrollableScrollPhysics(),
                child: Text(
                  item.localizedTranslation(isUrdu: isUrdu),
                  textDirection: isUrdu ? TextDirection.rtl : TextDirection.ltr,
                  textAlign: isUrdu ? TextAlign.right : TextAlign.left,
                  maxLines: isPaused ? null : 2,
                  overflow:
                  isPaused ? TextOverflow.visible : TextOverflow.ellipsis,
                  style: translationStyle,
                ),
              ),
            ),
            6.vSpace,

            // Dedicated Bottom Reference Bar
            Container(
              padding: ResponsiveUtils.symmetricPadding(
                horizontal: 10,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: context.appColors.onHeroPrimary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10.r),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.bookmark_border_rounded,
                    size: 13.sz,
                    color: context.appColors.onHeroSecondary,
                  ),
                  6.hSpace,
                  Expanded(
                    child: Text(
                      item.localizedReference(isUrdu: isUrdu),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.labelSmall?.copyWith(
                        color: context.appColors.onHeroSecondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  4.hSpace,
                  Icon(
                    Icons.open_in_full_rounded,
                    size: 12.sz,
                    color:
                    context.appColors.onHeroPrimary.withValues(alpha: 0.7),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionChipButton({
    required BuildContext context,
    required String tooltip,
    required IconData icon,
    required String label,
    required bool isHighlighted,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(16.r),
        onTap: onTap,
        child: Container(
          padding: ResponsiveUtils.symmetricPadding(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: isHighlighted
                ? context.appColors.onHeroSecondary
                : context.appColors.onHeroPrimary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(16.r),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                icon,
                size: 14.sz,
                color: isHighlighted
                    ? context.colorScheme.onSecondary
                    : context.appColors.onHeroPrimary,
              ),
              3.hSpace,
              Text(
                label,
                style: context.textTheme.labelSmall?.copyWith(
                  fontSize: 10.5.sp,
                  fontWeight: FontWeight.w700,
                  color: isHighlighted
                      ? context.colorScheme.onSecondary
                      : context.appColors.onHeroPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}