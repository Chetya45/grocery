import 'dart:io' show Platform;

import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:intl/intl.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

import '../models/store_models.dart';

enum ThermalPaper { mm55, mm80 }

class ThermalPrinterDevice {
  const ThermalPrinterDevice({required this.name, required this.macAddress});

  final String name;
  final String macAddress;
}

class ThermalPrintService {
  ThermalPrintService._();

  static final ThermalPrintService instance = ThermalPrintService._();

  bool get _isSupportedPlatform => Platform.isAndroid || Platform.isIOS;

  Future<List<ThermalPrinterDevice>> getPairedDevices() async {
    if (!_isSupportedPlatform) {
      return const <ThermalPrinterDevice>[];
    }
    final devices = await PrintBluetoothThermal.pairedBluetooths;
    return devices
        .map(
          (d) => ThermalPrinterDevice(
            name: d.name.trim().isEmpty ? 'Unknown printer' : d.name,
            macAddress: d.macAdress,
          ),
        )
        .where((d) => d.macAddress.trim().isNotEmpty)
        .toList();
  }

  Future<String?> printSale({
    required String macAddress,
    required ThermalPaper paper,
    required String invoiceNo,
    required DateTime issuedAt,
    required String customerName,
    required List<CartLine> lines,
    required double discount,
  }) async {
    if (!_isSupportedPlatform) {
      return 'Bluetooth thermal print is supported on Android/iOS only.';
    }

    final permission = await _permissionGranted();
    if (!permission) {
      return 'Bluetooth permission is not granted.';
    }

    final enabled = await PrintBluetoothThermal.bluetoothEnabled;
    if (!enabled) {
      return 'Bluetooth is OFF. Turn it ON and retry.';
    }

    final connected =
        await PrintBluetoothThermal.connect(macPrinterAddress: macAddress);
    if (!connected) {
      return 'Could not connect to selected printer.';
    }

    try {
      final bytes = await _buildTicket(
        paper: paper,
        invoiceNo: invoiceNo,
        issuedAt: issuedAt,
        customerName: customerName,
        lines: lines,
        discount: discount,
      );

      final ok = await PrintBluetoothThermal.writeBytes(bytes);
      if (!ok) {
        return 'Printer did not accept ticket data.';
      }

      return null;
    } finally {
      await PrintBluetoothThermal.disconnect;
    }
  }

  Future<bool> _permissionGranted() async {
    try {
      return await PrintBluetoothThermal.isPermissionBluetoothGranted;
    } catch (_) {
      return true;
    }
  }

  Future<List<int>> _buildTicket({
    required ThermalPaper paper,
    required String invoiceNo,
    required DateTime issuedAt,
    required String customerName,
    required List<CartLine> lines,
    required double discount,
  }) async {
    final profile = await CapabilityProfile.load();
    final generator = Generator(
      paper == ThermalPaper.mm55 ? PaperSize.mm58 : PaperSize.mm80,
      profile,
    );

    final money = NumberFormat.currency(symbol: 'INR ', decimalDigits: 2);
    final base =
        lines.fold<double>(0, (sum, item) => sum + item.baseAmountTotal);
    final offer =
        lines.fold<double>(0, (sum, item) => sum + item.offerAmountTotal);
    final gst = lines.fold<double>(0, (sum, item) => sum + item.gstAmountTotal);
    final total =
        lines.fold<double>(0, (sum, item) => sum + item.lineTotal) - discount;

    final bytes = <int>[];
    bytes.addAll(generator.reset());
    bytes.addAll(
      generator.text(
        'GENERAL STORE',
        styles: const PosStyles(
          bold: true,
          align: PosAlign.center,
          width: PosTextSize.size2,
          height: PosTextSize.size2,
        ),
      ),
    );
    bytes.addAll(generator.text('Invoice: $invoiceNo',
        styles: const PosStyles(align: PosAlign.center)));
    bytes.addAll(
      generator.text(
        DateFormat('dd/MM/yyyy HH:mm').format(issuedAt),
        styles: const PosStyles(align: PosAlign.center),
      ),
    );
    bytes.addAll(generator.hr());
    bytes.addAll(generator.text('Customer: $customerName'));
    bytes.addAll(generator.hr());

    for (final line in lines) {
      bytes.addAll(generator.text(line.productName,
          styles: const PosStyles(bold: true)));
      bytes.addAll(
        generator.text(
          'Qty ${line.qty} x ${money.format(line.unitPrice)}  GST ${line.gstRate.toStringAsFixed(1)}%  Off ${line.offerPercent.toStringAsFixed(1)}%',
        ),
      );
      bytes.addAll(generator.text('Line: ${money.format(line.lineTotal)}'));
      bytes.addAll(generator.text(''));
    }

    bytes.addAll(generator.hr());
    bytes.addAll(generator.text('Base: ${money.format(base)}'));
    bytes.addAll(generator.text('Offer: -${money.format(offer)}'));
    bytes.addAll(generator.text('GST: ${money.format(gst)}'));
    bytes.addAll(generator.text('Discount: -${money.format(discount)}'));
    bytes.addAll(
      generator.text(
        'TOTAL: ${money.format(total)}',
        styles: const PosStyles(
          bold: true,
          width: PosTextSize.size2,
          height: PosTextSize.size2,
        ),
      ),
    );
    bytes.addAll(generator.hr());
    bytes.addAll(generator.text('Thank you!',
        styles: const PosStyles(align: PosAlign.center)));
    bytes.addAll(generator.feed(2));
    bytes.addAll(generator.cut());
    return bytes;
  }
}
