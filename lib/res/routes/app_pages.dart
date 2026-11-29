import 'package:get/get.dart';
import '../../view/audio_quran_screen.dart';
import '../../view/credits_screen.dart';
import '../../view/home_screen.dart';
import '../../view/islamic_calendar_screen.dart';
import '../../view/main_nav_shell_screen.dart';
import '../../view/masnoon_duas_screen.dart';
import '../../view/others_hub_screen.dart';
import '../../view/qibla_finder_screen.dart';
import '../../view/quran_index_view.dart';
import '../../view/settings_screen.dart';
import '../../view/splash_screen.dart';
import '../../view/surah_reader_screen.dart';
import '../../view_model/home_controller.dart';
import '../../view_model/splash_controller.dart';
import '../constants/app_constants.dart';
import 'app_routes.dart';

/// Application routing table mapping each [AppRoutes] entry to its Screen and lazy Controller.
class AppPages {
  AppPages._();

  static const String initialRoute = AppRoutes.splash;

  static final List<GetPage<dynamic>> pages = <GetPage<dynamic>>[
    GetPage<SplashScreen>(
      name: AppRoutes.splash,
      page: () => const SplashScreen(),
      binding: BindingsBuilder<SplashController>(() {
        Get.lazyPut<SplashController>(() => SplashController());
      }),
      transition: Transition.fadeIn,
      transitionDuration: AppConstants.routeTransitionDuration,
    ),
    GetPage<MainNavShellScreen>(
      name: AppRoutes.mainNav,
      page: () => const MainNavShellScreen(),
      binding: BindingsBuilder<HomeController>(() {
        if (!Get.isRegistered<HomeController>()) {
          Get.lazyPut<HomeController>(() => HomeController());
        }
      }),
      transition: Transition.fadeIn,
      transitionDuration: AppConstants.routeTransitionDuration,
    ),
    GetPage<HomeScreen>(
      name: AppRoutes.home,
      page: () => const HomeScreen(),
      binding: BindingsBuilder<HomeController>(() {
        if (!Get.isRegistered<HomeController>()) {
          Get.lazyPut<HomeController>(() => HomeController());
        }
      }),
      transition: Transition.fadeIn,
      transitionDuration: AppConstants.routeTransitionDuration,
    ),
    GetPage<AudioQuranScreen>(
      name: AppRoutes.audioQuran,
      page: () => const AudioQuranScreen(),
      transition: Transition.rightToLeftWithFade,
      transitionDuration: AppConstants.routeTransitionDuration,
    ),
    GetPage<QuranIndexScreen>(
      name: AppRoutes.quranIndex,
      page: () => const QuranIndexScreen(),
      transition: Transition.rightToLeftWithFade,
      transitionDuration: AppConstants.routeTransitionDuration,
    ),
    GetPage<SurahReaderScreen>(
      name: AppRoutes.surahReader,
      page: () => const SurahReaderScreen(),
      transition: Transition.rightToLeftWithFade,
      transitionDuration: AppConstants.routeTransitionDuration,
    ),
    GetPage<OthersHubScreen>(
      name: AppRoutes.others,
      page: () => const OthersHubScreen(),
      transition: Transition.rightToLeftWithFade,
      transitionDuration: AppConstants.routeTransitionDuration,
    ),
    GetPage<QiblaFinderScreen>(
      name: AppRoutes.qiblaFinder,
      page: () => const QiblaFinderScreen(),
      transition: Transition.rightToLeftWithFade,
      transitionDuration: AppConstants.routeTransitionDuration,
    ),
    GetPage<MasnoonDuasScreen>(
      name: AppRoutes.masnoonDuas,
      page: () => const MasnoonDuasScreen(),
      transition: Transition.rightToLeftWithFade,
      transitionDuration: AppConstants.routeTransitionDuration,
    ),
    GetPage<IslamicCalendarScreen>(
      name: AppRoutes.islamicCalendar,
      page: () => const IslamicCalendarScreen(),
      transition: Transition.rightToLeftWithFade,
      transitionDuration: AppConstants.routeTransitionDuration,
    ),
    GetPage<SettingsScreen>(
      name: AppRoutes.settings,
      page: () => const SettingsScreen(),
      transition: Transition.rightToLeftWithFade,
      transitionDuration: AppConstants.routeTransitionDuration,
    ),
    GetPage<CreditsScreen>(
      name: AppRoutes.credits,
      page: () => const CreditsScreen(),
      transition: Transition.rightToLeftWithFade,
      transitionDuration: AppConstants.routeTransitionDuration,
    ),
  ];
}