import 'dart:io';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/store_models.dart';

class InventoryExportResult {
  const InventoryExportResult({
    required this.path,
    required this.count,
  });

  final String path;
  final int count;
}

class InventoryExportService {
  InventoryExportService._();

  static Future<InventoryExportResult> exportCsv(List<Product> products) async {
    final dir = await _ensureDir();
    final name = 'inventory_${_timestamp()}.csv';
    final filePath = p.join(dir.path, name);

    final rows = <List<dynamic>>[
      const [
        'name',
        'sku',
        'price',
        'stock',
        'reorder_level',
        'gst_rate',
        'offer_percent',
      ],
      ...products.map(
        (p) => [
          p.name,
          p.sku,
          p.price.toStringAsFixed(2),
          p.stock,
          p.reorderLevel,
          p.gstRate.toStringAsFixed(2),
          p.offerPercent.toStringAsFixed(2),
        ],
      ),
    ];

    final csv = const ListToCsvConverter().convert(rows);
    await File(filePath).writeAsString(csv);
    return InventoryExportResult(path: filePath, count: products.length);
  }

  static Future<InventoryExportResult> exportPdf(List<Product> products) async {
    final dir = await _ensureDir();
    final name = 'inventory_${_timestamp()}.pdf';
    final filePath = p.join(dir.path, name);

    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(20),
        build: (_) => [
          pw.Text(
            'Inventory Report',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 18),
          ),
          pw.SizedBox(height: 6),
          pw.Text('Total items: ${products.length}'),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: const [
              'Name',
              'SKU',
              'Price',
              'Stock',
              'Reorder',
              'GST%',
              'Offer%'
            ],
            headerStyle: pw.TextStyle(
              color: PdfColors.white,
              fontWeight: pw.FontWeight.bold,
            ),
            headerDecoration:
                const pw.BoxDecoration(color: PdfColor.fromInt(0xFF1E5EFF)),
            data: products
                .map(
                  (p) => [
                    p.name,
                    p.sku,
                    p.price.toStringAsFixed(2),
                    '${p.stock}',
                    '${p.reorderLevel}',
                    p.gstRate.toStringAsFixed(1),
                    p.offerPercent.toStringAsFixed(1),
                  ],
                )
                .toList(),
          ),
        ],
      ),
    );

    final Uint8List bytes = await pdf.save();
    await File(filePath).writeAsBytes(bytes, flush: true);
    return InventoryExportResult(path: filePath, count: products.length);
  }

  static Future<Directory> _ensureDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'inventory_exports'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static String _timestamp() {
    final d = DateTime.now();
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    final h = d.hour.toString().padLeft(2, '0');
    final min = d.minute.toString().padLeft(2, '0');
    final s = d.second.toString().padLeft(2, '0');
    return '$y$m${day}_$h$min$s';
  }
}
