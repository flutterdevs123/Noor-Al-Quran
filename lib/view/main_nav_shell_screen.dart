import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../res/responsive/responsive_extensions.dart';
import 'audio_quran_screen.dart';
import 'home_screen.dart';
import 'others_hub_screen.dart';
import 'quran_index_view.dart';
import 'settings_screen.dart';

/// Dedicated reusable bottom navigation shell screen rendering the selected
/// destination screen class for each of the 5 tabs:
/// 0 -> HomeScreen
/// 1 -> QuranIndexView (Offline Quran)
/// 2 -> AudioQuranScreen (Tilawat Audio)
/// 3 -> OthersHubScreen (Masnoon Duas, Qibla Finder, Tasbih, Calendar)
/// 4 -> SettingsScreen
class MainNavShellScreen extends StatefulWidget {
  final int initialIndex;

  const MainNavShellScreen({super.key, this.initialIndex = 0});

  @override
  State<MainNavShellScreen> createState() => _MainNavShellScreenState();
}

class _MainNavShellScreenState extends State<MainNavShellScreen> {
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    final dynamic argIndex = Get.arguments is int ? Get.arguments as int : null;
    _currentIndex = argIndex ?? widget.initialIndex;
  }

  List<Widget> _buildScreensForIndex() {
    return <Widget>[
      const HomeScreen(),
      const QuranIndexView(),
      const AudioQuranScreen(),
      const OthersHubScreen(),
      const SettingsScreen(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> screens = _buildScreensForIndex();
    final int safeIndex = _currentIndex.clamp(0, screens.length - 1);

    return Scaffold(
      body: IndexedStack(
        index: safeIndex,
        children: screens,
      ),
      bottomNavigationBar: NoorBottomNavBar(
        currentIndex: safeIndex,
        onSelectIndex: (int idx) {
          setState(() => _currentIndex = idx);
        },
      ),
    );
  }
}

/// Reusable bottom navigation bar widget shared across screens.
class NoorBottomNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onSelectIndex;

  const NoorBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onSelectIndex,
  });

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return NavigationBar(
      selectedIndex: currentIndex,
      onDestinationSelected: onSelectIndex,
      height: 66.sz,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      backgroundColor: colors.surfaceContainerLow,
      indicatorColor: colors.primaryContainer,
      labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>((
          Set<WidgetState> states,
          ) {
        final bool selected = states.contains(WidgetState.selected);
        return textTheme.labelSmall?.copyWith(
          fontSize: 10.5.sp,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? colors.primary : colors.onSurfaceVariant,
        );
      }),
      destinations: const <NavigationDestination>[
        NavigationDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home_rounded),
          label: 'Home',
        ),
        NavigationDestination(
          icon: Icon(Icons.menu_book_outlined),
          selectedIcon: Icon(Icons.menu_book_rounded),
          label: 'Quran',
        ),
        NavigationDestination(
          icon: Icon(Icons.headphones_outlined),
          selectedIcon: Icon(Icons.headphones_rounded),
          label: 'Audio',
        ),
        NavigationDestination(
          icon: Icon(Icons.grid_view_outlined),
          selectedIcon: Icon(Icons.grid_view_rounded),
          label: 'Others',
        ),
        NavigationDestination(
          icon: Icon(Icons.settings_outlined),
          selectedIcon: Icon(Icons.settings_rounded),
          label: 'Settings',
        ),
      ],
    );
  }
}