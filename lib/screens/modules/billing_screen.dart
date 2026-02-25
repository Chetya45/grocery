import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

import '../../models/store_models.dart';
import '../../services/invoice_service.dart';
import '../../services/store_repository.dart';
import '../../services/thermal_print_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/sale_item_tile.dart';
import '../../widgets/stat_card.dart';

class CompleteSaleIntent extends Intent {
  const CompleteSaleIntent();
}

class FocusSearchIntent extends Intent {
  const FocusSearchIntent();
}

class AddItemIntent extends Intent {
  const AddItemIntent();
}

class BillingScreen extends StatefulWidget {
  const BillingScreen({super.key, required this.onSaleCompleted});

  final VoidCallback onSaleCompleted;

  @override
  State<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends State<BillingScreen> {
  final StoreRepository _repo = StoreRepository.instance;
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _customerController =
      TextEditingController(text: 'Walk-in Customer');
  final FocusNode _searchFocusNode = FocusNode();

  late List<CartLine> _cart;
  bool _loading = false;
  SalesSnapshot _snapshot = const SalesSnapshot(
    todaySales: 0,
    monthSales: 0,
    avgOrderValue: 0,
    transactions: 0,
  );

  static const double _taxRateFallback = 0;
  static const double _billDiscount = 0;

  @override
  void initState() {
    super.initState();
    _cart = <CartLine>[];
    _bootstrap();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _customerController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    await _repo.ensureSeeded();
    await _refreshSnapshot();
  }

  Future<void> _refreshSnapshot() async {
    final snap = await _repo.getSalesSnapshot();
    if (mounted) {
      setState(() => _snapshot = snap);
    }
  }

  void _increaseQty(int index) {
    final line = _cart[index];
    setState(() => _cart[index] = line.copyWith(qty: line.qty + 1));
  }

  void _decreaseQty(int index) {
    final line = _cart[index];
    if (line.qty <= 1) {
      _removeLine(index);
      return;
    }
    setState(() => _cart[index] = line.copyWith(qty: line.qty - 1));
  }

  void _removeLine(int index) {
    setState(() => _cart.removeAt(index));
  }

  Future<void> _editQty(int index) async {
    final line = _cart[index];
    final controller = TextEditingController(text: line.qty.toString());

    final qty = await showDialog<int>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Update Quantity'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Quantity'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.pop(context, int.tryParse(controller.text.trim())),
            child: const Text('Update'),
          ),
        ],
      ),
    );

    if (qty == null || qty <= 0) {
      return;
    }

    setState(() => _cart[index] = line.copyWith(qty: qty));
  }

  Future<void> _addItemFromSearch() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      return;
    }

    final product = await _repo.findProductByCode(query);
    if (product == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No product found for this code/name.')),
        );
      }
      return;
    }

    final index = _cart.indexWhere((line) => line.productId == product.id);
    setState(() {
      if (index == -1) {
        _cart = [
          ..._cart,
          CartLine(
            productId: product.id,
            productName: product.name,
            qty: 1,
            unitPrice: product.price,
            gstRate: product.gstRate,
            offerPercent: product.offerPercent,
          ),
        ];
      } else {
        final existing = _cart[index];
        _cart[index] = existing.copyWith(qty: existing.qty + 1);
      }
      _searchController.clear();
    });
    _searchFocusNode.requestFocus();
  }

  Future<void> _printWithFallback({
    required Uint8List bytes,
    required String invoiceNo,
  }) async {
    try {
      final opened =
          await Printing.layoutPdf(onLayout: (_) async => bytes).timeout(
        const Duration(seconds: 20),
        onTimeout: () => false,
      );
      if (!opened) {
        await Printing.sharePdf(
          bytes: bytes,
          filename: 'invoice_$invoiceNo.pdf',
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content:
                    Text('Print dialog timed out, opened share/save instead.')),
          );
        }
      }
    } catch (_) {
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'invoice_$invoiceNo.pdf',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Print dialog failed, opened share/save instead.')),
        );
      }
    }
  }

  Future<void> _printViaBluetooth({
    required String invoiceNo,
    required String customerName,
    required List<CartLine> lines,
    required ThermalPaper paper,
  }) async {
    final devices = await ThermalPrintService.instance.getPairedDevices();
    if (!mounted) return;

    if (devices.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('No paired Bluetooth printer found. Pair printer first.')),
      );
      return;
    }

    final selected = await showModalBottomSheet<ThermalPrinterDevice>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Select Bluetooth Printer'),
              subtitle: Text('Paired printers on this device'),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: devices.length,
                itemBuilder: (_, index) {
                  final d = devices[index];
                  return ListTile(
                    leading: const Icon(Icons.print),
                    title: Text(d.name),
                    subtitle: Text(d.macAddress),
                    onTap: () => Navigator.pop(context, d),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );

    if (selected == null) {
      return;
    }

    final error = await ThermalPrintService.instance.printSale(
      macAddress: selected.macAddress,
      paper: paper,
      invoiceNo: invoiceNo,
      issuedAt: DateTime.now(),
      customerName: customerName,
      lines: lines,
      discount: _billDiscount,
    );

    if (!mounted) return;

    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Printed $invoiceNo on ${selected.name}.')),
    );
  }

  Future<void> _showPrintOptions({
    required String invoiceNo,
    required String customerName,
    required List<CartLine> lines,
  }) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.bluetooth_connected),
              title: const Text('Bluetooth Thermal 55mm'),
              onTap: () => Navigator.pop(context, 'bt55'),
            ),
            ListTile(
              leading: const Icon(Icons.bluetooth_connected),
              title: const Text('Bluetooth Thermal 80mm'),
              onTap: () => Navigator.pop(context, 'bt80'),
            ),
            ListTile(
              leading: const Icon(Icons.receipt_long),
              title: const Text('Print A4 PDF'),
              onTap: () => Navigator.pop(context, 'a4'),
            ),
            ListTile(
              leading: const Icon(Icons.print),
              title: const Text('Print Thermal PDF 80mm'),
              onTap: () => Navigator.pop(context, 'thermal'),
            ),
            ListTile(
              leading: const Icon(Icons.close),
              title: const Text('Skip for now'),
              onTap: () => Navigator.pop(context, 'skip'),
            ),
          ],
        ),
      ),
    );

    if (choice == null || choice == 'skip') {
      return;
    }

    if (choice == 'bt55' || choice == 'bt80') {
      await _printViaBluetooth(
        invoiceNo: invoiceNo,
        customerName: customerName,
        lines: lines,
        paper: choice == 'bt55' ? ThermalPaper.mm55 : ThermalPaper.mm80,
      );
      return;
    }

    late Future<Uint8List> bytesFuture;
    if (choice == 'thermal') {
      bytesFuture = InvoiceService.buildThermalInvoicePdf(
        invoiceNo: invoiceNo,
        issuedAt: DateTime.now(),
        customerName: customerName,
        lines: lines,
        taxRate: _taxRateFallback,
        discount: _billDiscount,
      );
    } else {
      bytesFuture = InvoiceService.buildInvoicePdf(
        invoiceNo: invoiceNo,
        issuedAt: DateTime.now(),
        customerName: customerName,
        lines: lines,
        taxRate: _taxRateFallback,
        discount: _billDiscount,
      );
    }
    final bytes = await bytesFuture;
    unawaited(_printWithFallback(bytes: bytes, invoiceNo: invoiceNo));
  }

  Future<void> _completeSale() async {
    if (_cart.isEmpty || _loading) {
      return;
    }

    final customerName = _customerController.text.trim().isEmpty
        ? 'Walk-in Customer'
        : _customerController.text.trim();

    setState(() => _loading = true);
    try {
      final saleId = await _repo.completeSale(
        customerName: customerName,
        lines: _cart,
        taxRate: _taxRateFallback,
        discount: _billDiscount,
      );
      final lines = await _repo.getSaleLines(saleId);
      final invoiceNo = _repo.newInvoiceNumber(saleId);
      unawaited(_showPrintOptions(
        invoiceNo: invoiceNo,
        customerName: customerName,
        lines: lines,
      ));

      if (mounted) {
        setState(() => _cart = []);
      }
      await _refreshSnapshot();
      widget.onSaleCompleted();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sale completed. Invoice $invoiceNo ready.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.keyF, control: true):
            FocusSearchIntent(),
        SingleActivator(LogicalKeyboardKey.keyN, control: true):
            AddItemIntent(),
        SingleActivator(LogicalKeyboardKey.enter, control: true):
            CompleteSaleIntent(),
      },
      child: Actions(
        actions: {
          FocusSearchIntent: CallbackAction<FocusSearchIntent>(
            onInvoke: (_) => _searchFocusNode.requestFocus(),
          ),
          AddItemIntent: CallbackAction<AddItemIntent>(
            onInvoke: (_) => _addItemFromSearch(),
          ),
          CompleteSaleIntent: CallbackAction<CompleteSaleIntent>(
            onInvoke: (_) => _completeSale(),
          ),
        },
        child: Focus(
          autofocus: true,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 980;
              return wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _buildBillingMain(context)),
                        const SizedBox(width: 16),
                        Expanded(
                          child: SingleChildScrollView(
                            child: _buildCheckoutCard(context),
                          ),
                        ),
                      ],
                    )
                  : SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildBillingMainContent(context),
                          const SizedBox(height: 12),
                          _buildCheckoutCard(context),
                        ],
                      ),
                    );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildBillingMain(BuildContext context) {
    return SingleChildScrollView(child: _buildBillingMainContent(context));
  }

  Widget _buildBillingMainContent(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Billing', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 8),
        Text(
          'Barcode or SKU flow: Ctrl+F focus, Ctrl+N add line, Ctrl+Enter complete sale.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _customerController,
          decoration: const InputDecoration(
            labelText: 'Customer name',
            prefixIcon: Icon(Icons.person_outline),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _searchController,
          focusNode: _searchFocusNode,
          decoration: const InputDecoration(
            hintText: 'Scan barcode / enter SKU or exact product name',
            prefixIcon: Icon(Icons.qr_code_scanner),
            suffixIcon: Icon(Icons.keyboard),
          ),
          onSubmitted: (_) => _addItemFromSearch(),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: 250,
              child: StatCard(
                label: 'Today Sales',
                value: '₹${_snapshot.todaySales.toStringAsFixed(0)}',
                icon: Icons.point_of_sale,
              ),
            ),
            SizedBox(
              width: 250,
              child: StatCard(
                label: 'Transactions',
                value: '${_snapshot.transactions}',
                icon: Icons.receipt_long,
              ),
            ),
            SizedBox(
              width: 250,
              child: StatCard(
                label: 'Avg Order',
                value: '₹${_snapshot.avgOrderValue.toStringAsFixed(0)}',
                icon: Icons.payments_outlined,
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text('Current Cart', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        if (_cart.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child:
                Text('Cart is empty. Add products using barcode/SKU search.'),
          ),
        ..._cart.asMap().entries.map(
              (entry) => SaleItemTile(
                name: entry.value.productName,
                qty: entry.value.qty,
                price: entry.value.unitPrice,
                gstRate: entry.value.gstRate,
                offerPercent: entry.value.offerPercent,
                onIncrease: () => _increaseQty(entry.key),
                onDecrease: () => _decreaseQty(entry.key),
                onEdit: () => _editQty(entry.key),
                onDelete: () => _removeLine(entry.key),
              ),
            ),
      ],
    );
  }

  Widget _buildCheckoutCard(BuildContext context) {
    final base =
        _cart.fold<double>(0, (sum, item) => sum + item.baseAmountTotal);
    final offer =
        _cart.fold<double>(0, (sum, item) => sum + item.offerAmountTotal);
    final gst = _cart.fold<double>(0, (sum, item) => sum + item.gstAmountTotal);
    final total = _cart.fold<double>(0, (sum, item) => sum + item.lineTotal) -
        _billDiscount;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Checkout Summary',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 14),
            _row('Base Amount', base),
            _row('Offer Discount', -offer),
            _row('GST', gst),
            _row('Bill Discount', -_billDiscount),
            const Divider(height: 24),
            _row('Total', total, bold: true),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _loading ? null : _completeSale,
                icon: _loading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.check_circle_outline),
                label: Text(_loading ? 'Processing...' : 'Complete Sale'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  elevation: 5,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _loading ? null : () => setState(() => _cart = []),
                child: const Text('Clear Cart'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, double value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(label),
          const Spacer(),
          Text(
            '₹${value.toStringAsFixed(2)}',
            style:
                TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
