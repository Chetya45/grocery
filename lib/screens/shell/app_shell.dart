import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../modules/billing_screen.dart';
import '../modules/inventory_screen.dart';
import '../modules/reports_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.currentUser,
    required this.onLogout,
  });

  final String currentUser;
  final VoidCallback onLogout;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  int _refreshToken = 0;

  static const _titles = ['Billing', 'Inventory', 'Reports'];

  void _notifySaleCompleted() {
    setState(() => _refreshToken++);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      BillingScreen(onSaleCompleted: _notifySaleCompleted),
      InventoryScreen(refreshToken: _refreshToken),
      ReportsScreen(refreshToken: _refreshToken),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final desktop = constraints.maxWidth >= 900;
        return Scaffold(
          resizeToAvoidBottomInset: false,
          appBar: AppBar(
            elevation: 0,
            titleSpacing: 12,
            title: Row(
              children: [
                SizedBox(
                  width: 30,
                  height: 30,
                  child:
                      SvgPicture.asset('assets/general_store_billing_logo.svg'),
                ),
                const SizedBox(width: 10),
                Expanded(
                    child: Text('General Store Software • ${_titles[_index]}')),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Center(
                  child: Text(
                    widget.currentUser,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Logout',
                onPressed: widget.onLogout,
                icon: const Icon(Icons.logout),
              ),
            ],
          ),
          body: desktop ? _desktopBody(pages) : _mobileBody(pages),
          bottomNavigationBar: desktop
              ? null
              : BottomNavigationBar(
                  currentIndex: _index,
                  onTap: (value) => setState(() => _index = value),
                  items: const [
                    BottomNavigationBarItem(
                        icon: Icon(Icons.point_of_sale), label: 'Billing'),
                    BottomNavigationBarItem(
                        icon: Icon(Icons.inventory_2), label: 'Inventory'),
                    BottomNavigationBarItem(
                        icon: Icon(Icons.bar_chart), label: 'Reports'),
                  ],
                ),
        );
      },
    );
  }

  Widget _desktopBody(List<Widget> pages) {
    return Row(
      children: [
        NavigationRail(
          selectedIndex: _index,
          onDestinationSelected: (value) => setState(() => _index = value),
          labelType: NavigationRailLabelType.all,
          destinations: const [
            NavigationRailDestination(
              icon: Icon(Icons.point_of_sale_outlined),
              selectedIcon: Icon(Icons.point_of_sale),
              label: Text('Billing'),
            ),
            NavigationRailDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2),
              label: Text('Inventory'),
            ),
            NavigationRailDestination(
              icon: Icon(Icons.bar_chart_outlined),
              selectedIcon: Icon(Icons.bar_chart),
              label: Text('Reports'),
            ),
          ],
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: pages[_index],
          ),
        ),
      ],
    );
  }

  Widget _mobileBody(List<Widget> pages) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: pages[_index],
    );
  }
}
