import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../res/responsive/responsive_extensions.dart';
import '../res/responsive/responsive_scroll_body.dart';
import '../res/responsive/responsive_utils.dart';
import '../view_model/prayer_qibla_controller.dart';

/// Qibla direction compass screen showing bearing to Kaaba, distance,
/// and saved location coordinates.
class QiblaFinderScreen extends StatelessWidget {
  const QiblaFinderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final PrayerQiblaController ctrl = Get.find<PrayerQiblaController>();
    final ColorScheme colors = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Qibla Finder'),
        centerTitle: true,
        actions: <Widget>[
          IconButton(
            tooltip: 'Refresh GPS Location',
            onPressed: ctrl.refreshDeviceGpsLocation,
            icon: const Icon(Icons.my_location_rounded),
          ),
        ],
      ),
      body: ResponsiveScrollBody(
        child: Obx(() {
          final double bearing = ctrl.qiblaBearingDegrees;
          final double heading = ctrl.compassHeading.value;
          final double dialAngleRad = (bearing - heading) * math.pi / 180.0;
          final double distKm = ctrl.distanceToKaabaKm;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Text(
                ctrl.savedLocation.value.displayLabel,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              4.vSpace,
              Text(
                'Qibla Bearing: ${bearing.toStringAsFixed(1)}°  •  ${distKm.toStringAsFixed(0)} km to Makkah',
                style: textTheme.bodySmall,
              ),
              24.vSpace,
              Container(
                width: 240.sz,
                height: 240.sz,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colors.surfaceContainerLow,
                  border: Border.all(color: colors.primary, width: 2.5),
                ),
                child: Transform.rotate(
                  angle: dialAngleRad,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(
                        Icons.navigation_rounded,
                        size: 46.sz,
                        color: colors.primary,
                      ),
                      8.vSpace,
                      Container(
                        padding: ResponsiveUtils.symmetricPadding(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: colors.primaryContainer,
                          borderRadius: BorderRadius.circular(10.r),
                        ),
                        child: Text(
                          'KAABAH',
                          style: textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              20.vSpace,
              if (!ctrl.hasCompassSensor.value)
                Text(
                  'Magnetometer unavailable on this device; showing static bearing to Kaabah.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall,
                )
              else
                Text(
                  'Hold your device flat and rotate until the indicator points straight up.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall,
                ),
            ],
          );
        }),
      ),
    );
  }
}