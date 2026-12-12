import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../providers/hesabaty_providers.dart';
import '../widgets/voice_expense_sheet.dart';
import 'home_screen.dart';
import 'iou_screen.dart';
import 'settings_screen.dart';
import 'summary_screen.dart';

/// Root navigation shell with 4 Arabic RTL tabs and a prominent voice mic FAB.
class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  int _currentIndex = 0;

  static const List<Widget> _pages = <Widget>[
    HomeScreen(),
    IouScreen(),
    SummaryScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final activeDebtorsCount = ref.watch(
      hesabatyProvider.select((s) => s.activeDebtorsCount),
    );

    return Scaffold(
      body: SafeArea(
        child: IndexedStack(
          index: _currentIndex,
          children: _pages,
        ),
      ),
      floatingActionButton: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: AppColors.emerald.withValues(alpha: 0.35),
              blurRadius: 18,
              spreadRadius: 2,
            ),
          ],
        ),
        child: FloatingActionButton(
          onPressed: () => VoiceExpenseSheet.show(context),
          backgroundColor: AppColors.emerald,
          foregroundColor: AppColors.background,
          tooltip: 'تسجيل مصروف بالصوت',
          child: const Icon(Icons.mic_rounded, size: 28),
        ),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border, width: 1)),
        ),
        child: NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: (index) =>
              setState(() => _currentIndex = index),
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'الرئيسية',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: activeDebtorsCount > 0,
                backgroundColor: AppColors.sky,
                textColor: AppColors.background,
                label: Text('$activeDebtorsCount'),
                child: const Icon(Icons.people_outline_rounded),
              ),
              selectedIcon: Badge(
                isLabelVisible: activeDebtorsCount > 0,
                backgroundColor: AppColors.sky,
                textColor: AppColors.background,
                label: Text('$activeDebtorsCount'),
                child: const Icon(Icons.people_alt_rounded),
              ),
              label: 'فلوس ليا',
            ),
            const NavigationDestination(
              icon: Icon(Icons.pie_chart_outline_rounded),
              selectedIcon: Icon(Icons.pie_chart_rounded),
              label: 'ملخص الحساب',
            ),
            const NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings_rounded),
              label: 'الإعدادات والنسخ',
            ),
          ],
        ),
      ),
    );
  }
}
