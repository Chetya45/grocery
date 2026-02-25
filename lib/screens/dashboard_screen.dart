import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_theme.dart';
import '../widgets/sale_item_tile.dart';
import '../widgets/stat_card.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 900;

            return Padding(
              padding: const EdgeInsets.all(20),
              child: isDesktop
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 2, child: _buildMainPanel(context)),
                        const SizedBox(width: 20),
                        Expanded(child: _buildCheckoutPanel(context)),
                      ],
                    )
                  : Column(
                      children: [
                        Expanded(child: _buildMainPanel(context)),
                        const SizedBox(height: 16),
                        _buildCheckoutPanel(context),
                      ],
                    ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildMainPanel(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(context),
          const SizedBox(height: 20),
          const Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SizedBox(
                width: 240,
                child: StatCard(
                  label: 'Today Sales',
                  value: '₹12,860',
                  icon: Icons.point_of_sale,
                ),
              ),
              SizedBox(
                width: 240,
                child: StatCard(
                  label: 'Items in Stock',
                  value: '548',
                  icon: Icons.inventory_2_outlined,
                ),
              ),
              SizedBox(
                width: 240,
                child: StatCard(
                  label: 'Low Stock Alerts',
                  value: '14',
                  icon: Icons.warning_amber_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Current Cart', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),
          const SaleItemTile(name: 'Basmati Rice 5kg', qty: 1, price: 420),
          const SaleItemTile(name: 'Sunflower Oil 1L', qty: 2, price: 165),
          const SaleItemTile(name: 'Detergent Powder', qty: 1, price: 95),
          const SaleItemTile(name: 'Milk 500ml', qty: 4, price: 28),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        Container(
          height: 58,
          width: 58,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE6EBF4)),
          ),
          padding: const EdgeInsets.all(8),
          child: SvgPicture.asset('assets/general_store_billing_logo.svg'),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('General Store Billing', style: textTheme.titleLarge),
              Text('Fast checkout and stock control',
                  style: textTheme.bodyMedium),
            ],
          ),
        ),
        SizedBox(
          width: 220,
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Search item by name / barcode',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (_) {},
          ),
        ),
      ],
    );
  }

  Widget _buildCheckoutPanel(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Checkout Summary', style: textTheme.titleLarge),
            const SizedBox(height: 16),
            _row('Subtotal', '₹957'),
            _row('Tax', '₹43'),
            _row('Discount', '-₹20'),
            const Divider(height: 26),
            _row('Total', '₹980', bold: true),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('Complete Sale'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  elevation: 4,
                  shadowColor: AppColors.accent.withOpacity(0.35),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () {},
                child: const Text('Save as Draft'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              color: const Color(0xFF5D6676),
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              fontSize: bold ? 16 : 14,
            ),
          ),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              color: const Color(0xFF1D2533),
              fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
              fontSize: bold ? 18 : 15,
            ),
          ),
        ],
      ),
    );
  }
}
