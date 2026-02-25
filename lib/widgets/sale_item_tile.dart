import 'package:flutter/material.dart';

class SaleItemTile extends StatelessWidget {
  const SaleItemTile({
    super.key,
    required this.name,
    required this.qty,
    required this.price,
    this.gstRate = 0,
    this.offerPercent = 0,
    this.onIncrease,
    this.onDecrease,
    this.onDelete,
    this.onEdit,
  });

  final String name;
  final int qty;
  final double price;
  final double gstRate;
  final double offerPercent;
  final VoidCallback? onIncrease;
  final VoidCallback? onDecrease;
  final VoidCallback? onDelete;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final offerAmount = price * (offerPercent / 100);
    final taxable = price - offerAmount;
    final gstAmount = taxable * (gstRate / 100);
    final finalUnit = taxable + gstAmount;
    final total = qty * finalUnit;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE6EBF4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: textTheme.bodyLarge),
          const SizedBox(height: 8),
          Text(
            'Unit ₹${price.toStringAsFixed(2)} | Offer ${offerPercent.toStringAsFixed(1)}% | GST ${gstRate.toStringAsFixed(1)}%',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text('Final unit: ₹${finalUnit.toStringAsFixed(2)}',
                  style: textTheme.bodyMedium),
              const Spacer(),
              Text('Line: ₹${total.toStringAsFixed(2)}',
                  style: textTheme.bodyLarge),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: onDecrease,
                child: const Text('-'),
              ),
              OutlinedButton(
                onPressed: onIncrease,
                child: Text('Qty: $qty +'),
              ),
              OutlinedButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Update'),
              ),
              OutlinedButton.icon(
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('Delete'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
