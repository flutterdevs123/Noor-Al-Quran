import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../models/prayer_timing_model.dart';
import '../res/responsive/responsive_extensions.dart';
import '../res/responsive/responsive_scroll_body.dart';
import '../res/responsive/responsive_utils.dart';
import '../view_model/prayer_qibla_controller.dart';

/// Displays a Solar calendar grid paired with live-fetched Hijri dates
/// and a Year / Month selector (without -1 / 0 / +1 offset buttons).
class IslamicCalendarScreen extends StatelessWidget {
  const IslamicCalendarScreen({super.key});

  static const List<String> _monthNames = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  @override
  Widget build(BuildContext context) {
    final PrayerQiblaController ctrl = Get.find<PrayerQiblaController>();
    final ColorScheme colors = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Islamic & Solar Calendar'),
        centerTitle: true,
      ),
      body: ResponsiveScrollBody(
        child: Obx(() {
          final int year = ctrl.selectedCalendarYear.value;
          final int month = ctrl.selectedCalendarMonth.value;
          final int daysInMonth = DateUtils.getDaysInMonth(year, month);
          final int firstWeekdayOffset =
              DateTime(year, month, 1).weekday % 7;
          final DateTime today = DateTime.now();

          final List<int> years = List<int>.generate(
            11,
                (int i) => (today.year - 5) + i,
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Year & Month Selector Bar
              Container(
                padding: ResponsiveUtils.allPadding(12),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14.r),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: month,
                        decoration: const InputDecoration(
                          labelText: 'Month',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        items: List<DropdownMenuItem<int>>.generate(
                          12,
                              (int idx) => DropdownMenuItem<int>(
                            value: idx + 1,
                            child: Text(_monthNames[idx]),
                          ),
                        ),
                        onChanged: (int? newMonth) {
                          if (newMonth != null) {
                            ctrl.loadCalendarMonth(year: year, month: newMonth);
                          }
                        },
                      ),
                    ),
                    12.hSpace,
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: year,
                        decoration: const InputDecoration(
                          labelText: 'Year',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        items: years
                            .map(
                              (int y) => DropdownMenuItem<int>(
                            value: y,
                            child: Text('$y'),
                          ),
                        )
                            .toList(),
                        onChanged: (int? newYear) {
                          if (newYear != null) {
                            ctrl.loadCalendarMonth(year: newYear, month: month);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
              14.vSpace,

              if (ctrl.isLoadingCalendar.value)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: daysInMonth + firstWeekdayOffset,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 6.sz,
                    crossAxisSpacing: 6.sz,
                    childAspectRatio: 0.78,
                  ),
                  itemBuilder: (BuildContext _, int idx) {
                    if (idx < firstWeekdayOffset) {
                      return const SizedBox.shrink();
                    }
                    final int dayNum = idx - firstWeekdayOffset + 1;
                    final CalendarDayPair? pair = ctrl.monthlyHijriMap[dayNum];
                    final bool isToday = today.year == year &&
                        today.month == month &&
                        today.day == dayNum;

                    return Container(
                      padding: EdgeInsets.all(4.sz),
                      decoration: BoxDecoration(
                        color: isToday
                            ? colors.primaryContainer
                            : colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(10.r),
                        border: Border.all(
                          color: isToday
                              ? colors.primary
                              : colors.outlineVariant,
                          width: isToday ? 1.5 : 1.0,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Text(
                            '$dayNum',
                            style: textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: isToday
                                  ? colors.onPrimaryContainer
                                  : colors.onSurface,
                            ),
                          ),
                          if (pair != null && pair.hijriDay.isNotEmpty)
                            Text(
                              pair.formattedHijriShort,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: textTheme.labelSmall?.copyWith(
                                fontSize: 9.sp,
                                color: colors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          );
        }),
      ),
    );
  }
}