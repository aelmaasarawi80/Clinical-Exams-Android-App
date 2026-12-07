import 'package:flutter/material.dart';

import '../../state/app_controller.dart';
import '../theme/app_theme.dart';
import 'analytics_dashboard_screen.dart';
import 'approvals_screen.dart';
import 'exams_dashboard_screen.dart';
import 'roster_screen.dart';
import 'settings_screen.dart';

class HomeShell extends StatefulWidget {
  final AppController controller;

  const HomeShell({super.key, required this.controller});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final canApprove = widget.controller.currentStaff?.canApproveExams == true;
    final pendingApprovalsCount =
        widget.controller.pendingApprovalsForCurrentStaff.length;

    final pages = <Widget>[
      if (canApprove) AnalyticsDashboardScreen(controller: widget.controller),
      if (canApprove) ApprovalsScreen(controller: widget.controller),
      ExamsDashboardScreen(controller: widget.controller),
      RosterScreen(controller: widget.controller),
      SettingsScreen(controller: widget.controller),
    ];

    final safeIndex = _index.clamp(0, pages.length - 1);
    final isTablet = MediaQuery.of(context).size.width >= 900;

    if (isTablet) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              backgroundColor: Colors.white,
              selectedIndex: safeIndex,
              onDestinationSelected: (i) => setState(() => _index = i),
              labelType: NavigationRailLabelType.all,
              indicatorColor: AppTheme.navy.withOpacity(0.12),
              destinations: [
                if (canApprove)
                  const NavigationRailDestination(
                    icon: Icon(Icons.bar_chart_outlined),
                    selectedIcon: Icon(Icons.bar_chart, color: AppTheme.navy),
                    label: Text('Dashboard'),
                  ),
                if (canApprove)
                  NavigationRailDestination(
                    icon: Badge(
                      isLabelVisible: pendingApprovalsCount > 0,
                      label: Text('$pendingApprovalsCount'),
                      child: const Icon(Icons.verified_outlined),
                    ),
                    selectedIcon: Badge(
                      isLabelVisible: pendingApprovalsCount > 0,
                      label: Text('$pendingApprovalsCount'),
                      child: const Icon(Icons.verified, color: AppTheme.navy),
                    ),
                    label: const Text('Approvals'),
                  ),
                const NavigationRailDestination(
                  icon: Icon(Icons.assignment_outlined),
                  selectedIcon: Icon(Icons.assignment, color: AppTheme.navy),
                  label: Text('Exams'),
                ),
                const NavigationRailDestination(
                  icon: Icon(Icons.groups_outlined),
                  selectedIcon: Icon(Icons.groups, color: AppTheme.navy),
                  label: Text('Roster'),
                ),
                const NavigationRailDestination(
                  icon: Icon(Icons.settings_outlined),
                  selectedIcon: Icon(Icons.settings, color: AppTheme.navy),
                  label: Text('Settings'),
                ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: pages[safeIndex]),
          ],
        ),
      );
    }

    return Scaffold(
      body: pages[safeIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: safeIndex,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          if (canApprove)
            const NavigationDestination(
              icon: Icon(Icons.bar_chart_outlined),
              selectedIcon: Icon(Icons.bar_chart),
              label: 'Dashboard',
            ),
          if (canApprove)
            NavigationDestination(
              icon: Badge(
                isLabelVisible: pendingApprovalsCount > 0,
                label: Text('$pendingApprovalsCount'),
                child: const Icon(Icons.verified_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: pendingApprovalsCount > 0,
                label: Text('$pendingApprovalsCount'),
                child: const Icon(Icons.verified),
              ),
              label: 'Approvals',
            ),
          const NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            selectedIcon: Icon(Icons.assignment),
            label: 'Exams',
          ),
          const NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups),
            label: 'Roster',
          ),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
