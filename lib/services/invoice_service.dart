import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/store_models.dart';

class InvoiceService {
  static Future<pw.ThemeData>? _pdfThemeFuture;

  static Future<pw.ThemeData> _loadTheme() async {
    try {
      return pw.ThemeData.withFont(
        base: pw.Font.ttf(await rootBundle.load('assets/OpenSans-Regular.ttf')),
        bold: pw.Font.ttf(await rootBundle.load('assets/OpenSans-Bold.ttf')),
        italic:
            pw.Font.ttf(await rootBundle.load('assets/OpenSans-Italic.ttf')),
        boldItalic: pw.Font.ttf(
            await rootBundle.load('assets/OpenSans-BoldItalic.ttf')),
      );
    } catch (_) {
      return pw.ThemeData.base();
    }
  }

  static Future<Uint8List> buildInvoicePdf({
    required String invoiceNo,
    required DateTime issuedAt,
    required String customerName,
    required List<CartLine> lines,
    required double taxRate,
    required double discount,
  }) async {
    final theme = await (_pdfThemeFuture ??= _loadTheme());
    final pdf = pw.Document(theme: theme);
    final money = NumberFormat.currency(symbol: 'INR ', decimalDigits: 2);

    final base =
        lines.fold<double>(0, (sum, item) => sum + item.baseAmountTotal);
    final offer =
        lines.fold<double>(0, (sum, item) => sum + item.offerAmountTotal);
    final tax = lines.fold<double>(0, (sum, item) => sum + item.gstAmountTotal);
    final fallbackTax = (base - offer) * taxRate;
    final finalTax = tax > 0 ? tax : fallbackTax;
    final total = (base - offer) + finalTax - discount;

    pdf.addPage(
      pw.Page(
        margin: const pw.EdgeInsets.all(28),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'GENERAL STORE BILLING',
                      style: pw.TextStyle(
                        fontSize: 20,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColor.fromHex('1E5EFF'),
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text('Invoice #: $invoiceNo'),
                    pw.Text(
                        'Issued: ${DateFormat('dd MMM yyyy, hh:mm a').format(issuedAt)}'),
                    pw.Text('Customer: $customerName'),
                  ],
                ),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 10, vertical: 6),
                  decoration: pw.BoxDecoration(
                    borderRadius: pw.BorderRadius.circular(4),
                    color: PdfColor.fromHex('EAF0FD'),
                  ),
                  child: pw.Text('PAID'),
                ),
              ],
            ),
            pw.SizedBox(height: 20),
            pw.TableHelper.fromTextArray(
              headers: const [
                'Item',
                'Qty',
                'Unit',
                'Offer%',
                'GST%',
                'Line Total'
              ],
              headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontWeight: pw.FontWeight.bold,
              ),
              headerDecoration:
                  const pw.BoxDecoration(color: PdfColor.fromInt(0xFF1E5EFF)),
              cellAlignment: pw.Alignment.centerLeft,
              data: lines
                  .map(
                    (line) => [
                      line.productName,
                      line.qty.toString(),
                      money.format(line.unitPrice),
                      line.offerPercent.toStringAsFixed(1),
                      line.gstRate.toStringAsFixed(1),
                      money.format(line.lineTotal),
                    ],
                  )
                  .toList(),
            ),
            pw.Spacer(),
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.SizedBox(
                width: 280,
                child: pw.Column(
                  children: [
                    _sumRow('Base Amount', money.format(base)),
                    _sumRow('Offer Discount', money.format(offer)),
                    _sumRow('GST', money.format(finalTax)),
                    _sumRow('Bill Discount', money.format(discount)),
                    pw.Divider(),
                    _sumRow('Total', money.format(total), bold: true),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return pdf.save();
  }

  static Future<Uint8List> buildThermalInvoicePdf({
    required String invoiceNo,
    required DateTime issuedAt,
    required String customerName,
    required List<CartLine> lines,
    required double taxRate,
    required double discount,
  }) async {
    final theme = await (_pdfThemeFuture ??= _loadTheme());
    final pdf = pw.Document(theme: theme);
    final money = NumberFormat.currency(symbol: 'INR ', decimalDigits: 2);

    final base =
        lines.fold<double>(0, (sum, item) => sum + item.baseAmountTotal);
    final offer =
        lines.fold<double>(0, (sum, item) => sum + item.offerAmountTotal);
    final tax = lines.fold<double>(0, (sum, item) => sum + item.gstAmountTotal);
    final fallbackTax = (base - offer) * taxRate;
    final finalTax = tax > 0 ? tax : fallbackTax;
    final total = (base - offer) + finalTax - discount;

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        margin: const pw.EdgeInsets.all(10),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Center(
              child: pw.Text(
                'GENERAL STORE',
                style:
                    pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 14),
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Text('Invoice: $invoiceNo'),
            pw.Text('Date: ${DateFormat('dd/MM/yyyy HH:mm').format(issuedAt)}'),
            pw.Text('Customer: $customerName'),
            pw.Divider(),
            ...lines.map(
              (line) => pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 4),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(line.productName),
                    pw.Text(
                      'Qty ${line.qty}  Unit ${money.format(line.unitPrice)}  Offer ${line.offerPercent.toStringAsFixed(1)}%  GST ${line.gstRate.toStringAsFixed(1)}%',
                    ),
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text(
                            'Final unit ${money.format(line.effectiveUnitPrice)}'),
                        pw.Text(money.format(line.lineTotal)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            pw.Divider(),
            _sumRow('Base', money.format(base)),
            _sumRow('Offer', money.format(offer)),
            _sumRow('GST', money.format(finalTax)),
            _sumRow('Discount', money.format(discount)),
            pw.Divider(),
            _sumRow('TOTAL', money.format(total), bold: true),
            pw.SizedBox(height: 8),
            pw.Center(child: pw.Text('Thank you for shopping!')),
          ],
        ),
      ),
    );

    return pdf.save();
  }

  static pw.Widget _sumRow(String k, String v, {bool bold = false}) {
    final style = pw.TextStyle(
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal);
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [pw.Text(k, style: style), pw.Text(v, style: style)],
      ),
    );
  }
}
