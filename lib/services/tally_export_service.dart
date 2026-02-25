import 'dart:io';

import 'package:csv/csv.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/store_models.dart';

class TallyExportResult {
  const TallyExportResult({
    required this.salesRegisterPath,
    required this.partySummaryPath,
    required this.gstSummaryPath,
    required this.saleCount,
    required this.lineCount,
  });

  final String salesRegisterPath;
  final String partySummaryPath;
  final String gstSummaryPath;
  final int saleCount;
  final int lineCount;
}

class TallyExportService {
  TallyExportService._();

  static Future<TallyExportResult> export({
    required List<Sale> sales,
    required Future<List<CartLine>> Function(int saleId) getSaleLines,
    required String Function(int saleId) invoiceNoForSale,
  }) async {
    final ts = DateTime.now();
    final tsToken = _timestampToken(ts);

    final docs = await getApplicationDocumentsDirectory();
    final outDir = Directory(p.join(docs.path, 'tally_exports'));
    if (!await outDir.exists()) {
      await outDir.create(recursive: true);
    }

    final salesRows = <List<dynamic>>[
      const [
        'Date',
        'VoucherType',
        'VoucherNo',
        'PartyName',
        'ItemName',
        'Qty',
        'Rate',
        'BaseAmount',
        'OfferPercent',
        'OfferAmount',
        'GSTPercent',
        'GSTAmount',
        'LineTotal',
        'BillDiscount',
        'BillTotal',
        'Status',
      ],
    ];

    final partyTotals = <String, _PartyAgg>{};
    double taxableTotal = 0;
    double gstTotal = 0;
    double billTotal = 0;

    var lineCount = 0;
    final sortedSales = [...sales]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    for (final sale in sortedSales) {
      final lines = await getSaleLines(sale.id);
      final invoiceNo = invoiceNoForSale(sale.id);
      final date = _dateOnly(sale.createdAt);

      for (final line in lines) {
        lineCount++;
        salesRows.add([
          date,
          sale.isCompleted ? 'Sales' : 'Sales Cancellation',
          invoiceNo,
          sale.customerName,
          line.productName,
          line.qty,
          line.unitPrice.toStringAsFixed(2),
          line.baseAmountTotal.toStringAsFixed(2),
          line.offerPercent.toStringAsFixed(2),
          line.offerAmountTotal.toStringAsFixed(2),
          line.gstRate.toStringAsFixed(2),
          line.gstAmountTotal.toStringAsFixed(2),
          line.lineTotal.toStringAsFixed(2),
          sale.discount.toStringAsFixed(2),
          sale.total.toStringAsFixed(2),
          sale.status,
        ]);

        taxableTotal += line.taxableAmountTotal;
        gstTotal += line.gstAmountTotal;
      }

      final key = sale.customerName.trim().isEmpty
          ? 'Walk-in Customer'
          : sale.customerName.trim();
      final agg = partyTotals.putIfAbsent(key, () => _PartyAgg());
      agg.vouchers += 1;
      agg.taxable += sale.subtotal - sale.tax;
      agg.tax += sale.tax;
      agg.total += sale.total;

      billTotal += sale.total;
    }

    final partyRows = <List<dynamic>>[
      const [
        'PartyName',
        'VoucherCount',
        'TaxableAmount',
        'TaxAmount',
        'GrandTotal',
      ],
    ];

    final partyNames = partyTotals.keys.toList()..sort();
    for (final name in partyNames) {
      final agg = partyTotals[name]!;
      partyRows.add([
        name,
        agg.vouchers,
        agg.taxable.toStringAsFixed(2),
        agg.tax.toStringAsFixed(2),
        agg.total.toStringAsFixed(2),
      ]);
    }

    final gstRows = <List<dynamic>>[
      const ['Metric', 'Amount'],
      ['TaxableAmount', taxableTotal.toStringAsFixed(2)],
      ['TotalGST', gstTotal.toStringAsFixed(2)],
      ['TotalSales', billTotal.toStringAsFixed(2)],
    ];

    final converter = const ListToCsvConverter();

    final salesPath = p.join(outDir.path, 'tally_sales_register_$tsToken.csv');
    final partyPath = p.join(outDir.path, 'tally_party_summary_$tsToken.csv');
    final gstPath = p.join(outDir.path, 'tally_gst_summary_$tsToken.csv');

    await File(salesPath).writeAsString(converter.convert(salesRows));
    await File(partyPath).writeAsString(converter.convert(partyRows));
    await File(gstPath).writeAsString(converter.convert(gstRows));

    return TallyExportResult(
      salesRegisterPath: salesPath,
      partySummaryPath: partyPath,
      gstSummaryPath: gstPath,
      saleCount: sortedSales.length,
      lineCount: lineCount,
    );
  }

  static String _timestampToken(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    final h = d.hour.toString().padLeft(2, '0');
    final min = d.minute.toString().padLeft(2, '0');
    final s = d.second.toString().padLeft(2, '0');
    return '$y$m${day}_$h$min$s';
  }

  static String _dateOnly(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }
}

class _PartyAgg {
  int vouchers = 0;
  double taxable = 0;
  double tax = 0;
  double total = 0;
}
