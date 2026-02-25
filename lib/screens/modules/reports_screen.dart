import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import '../../models/store_models.dart';
import '../../services/invoice_service.dart';
import '../../services/store_repository.dart';
import '../../services/tally_export_service.dart';
import '../../services/thermal_print_service.dart';

enum _DateFilter { all, today, week, month }

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, required this.refreshToken});

  final int refreshToken;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final StoreRepository _repo = StoreRepository.instance;
  final TextEditingController _searchController = TextEditingController();
  late Future<_ReportData> _future;
  _DateFilter _dateFilter = _DateFilter.all;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ReportsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshToken != oldWidget.refreshToken) {
      setState(() => _future = _load());
    }
  }

  Future<_ReportData> _load() async {
    await _repo.ensureSeeded();
    final snapshot = await _repo.getSalesSnapshot();
    final products = await _repo.getProducts();
    final lowStock = products.where((p) => p.isLowStock).length;
    final recentSales = await _repo.getRecentSales(limit: 300);
    return _ReportData(
      todaySales: snapshot.todaySales,
      monthSales: snapshot.monthSales,
      avgOrderValue: snapshot.avgOrderValue,
      transactions: snapshot.transactions,
      lowStockItems: lowStock,
      recentSales: recentSales,
    );
  }

  List<Sale> _applyFilters(List<Sale> all) {
    final query = _searchController.text.trim().toLowerCase();
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final startOfWeek = startOfToday.subtract(Duration(days: now.weekday - 1));
    final startOfMonth = DateTime(now.year, now.month);

    return all.where((sale) {
      if (_dateFilter == _DateFilter.today &&
          sale.createdAt.isBefore(startOfToday)) {
        return false;
      }
      if (_dateFilter == _DateFilter.week &&
          sale.createdAt.isBefore(startOfWeek)) {
        return false;
      }
      if (_dateFilter == _DateFilter.month &&
          sale.createdAt.isBefore(startOfMonth)) {
        return false;
      }

      if (query.isEmpty) {
        return true;
      }
      final invoice = _repo.newInvoiceNumber(sale.id).toLowerCase();
      final customer = sale.customerName.toLowerCase();
      final date1 =
          DateFormat('dd/MM/yyyy').format(sale.createdAt).toLowerCase();
      final date2 =
          DateFormat('dd MMM yyyy').format(sale.createdAt).toLowerCase();
      return invoice.contains(query) ||
          customer.contains(query) ||
          date1.contains(query) ||
          date2.contains(query);
    }).toList();
  }

  Future<void> _exportTally(List<Sale> sales) async {
    if (_exporting) {
      return;
    }
    if (sales.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No transactions to export.')),
      );
      return;
    }

    setState(() => _exporting = true);
    try {
      final result = await TallyExportService.export(
        sales: sales,
        getSaleLines: _repo.getSaleLines,
        invoiceNoForSale: _repo.newInvoiceNumber,
      );
      if (!mounted) {
        return;
      }

      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Tally Export Complete'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Vouchers: ${result.saleCount}'),
                Text('Line items: ${result.lineCount}'),
                const SizedBox(height: 10),
                const Text('Files generated:'),
                const SizedBox(height: 6),
                SelectableText(result.salesRegisterPath),
                const SizedBox(height: 6),
                SelectableText(result.partySummaryPath),
                const SizedBox(height: 6),
                SelectableText(result.gstSummaryPath),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Export failed: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  Future<void> _cancelSale(Sale sale) async {
    if (!sale.isCompleted) {
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Refund / Cancel Bill'),
        content: Text(
            'Cancel ${_repo.newInvoiceNumber(sale.id)} and restore stock?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('No'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Yes, Cancel'),
          ),
        ],
      ),
    );

    if (ok != true) {
      return;
    }

    try {
      await _repo.cancelSale(sale.id);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cancelled ${_repo.newInvoiceNumber(sale.id)}')),
      );
      setState(() => _future = _load());
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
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
    required Sale sale,
    required List<CartLine> lines,
    required ThermalPaper paper,
  }) async {
    final devices = await ThermalPrintService.instance.getPairedDevices();
    if (!mounted) {
      return;
    }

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
      invoiceNo: _repo.newInvoiceNumber(sale.id),
      issuedAt: sale.createdAt,
      customerName: sale.customerName,
      lines: lines,
      discount: sale.discount,
    );

    if (!mounted) {
      return;
    }

    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text(
              'Printed ${_repo.newInvoiceNumber(sale.id)} on ${selected.name}.')),
    );
  }

  Future<void> _showSaleDetails(Sale sale) async {
    final lines = await _repo.getSaleLines(sale.id);
    if (!mounted) {
      return;
    }

    final dateFmt = DateFormat('dd MMM yyyy, hh:mm a');
    final moneyFmt = NumberFormat.currency(symbol: '₹', decimalDigits: 2);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: 0.92,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Invoice ${_repo.newInvoiceNumber(sale.id)}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text('Customer: ${sale.customerName}'),
              Text('Date: ${dateFmt.format(sale.createdAt)}'),
              Text('Status: ${sale.status}'),
              const SizedBox(height: 12),
              Expanded(
                child: lines.isEmpty
                    ? const Center(
                        child: Text('No line items found for this sale.'))
                    : ListView.separated(
                        itemCount: lines.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, index) {
                          final line = lines[index];
                          return ListTile(
                            title: Text(line.productName),
                            subtitle: Text(
                              'Qty ${line.qty} x ${moneyFmt.format(line.unitPrice)} | Offer ${line.offerPercent.toStringAsFixed(1)}% | GST ${line.gstRate.toStringAsFixed(1)}%',
                            ),
                            trailing: Text(moneyFmt.format(line.lineTotal)),
                          );
                        },
                      ),
              ),
              const Divider(),
              _sumRow('Subtotal', moneyFmt.format(sale.subtotal)),
              _sumRow('Tax', moneyFmt.format(sale.tax)),
              _sumRow('Discount', moneyFmt.format(sale.discount)),
              _sumRow('Total', moneyFmt.format(sale.total), bold: true),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    onPressed: () async {
                      final bytes = await InvoiceService.buildInvoicePdf(
                        invoiceNo: _repo.newInvoiceNumber(sale.id),
                        issuedAt: sale.createdAt,
                        customerName: sale.customerName,
                        lines: lines,
                        taxRate: 0,
                        discount: sale.discount,
                      );
                      if (!mounted) {
                        return;
                      }
                      await _printWithFallback(
                        bytes: bytes,
                        invoiceNo: _repo.newInvoiceNumber(sale.id),
                      );
                    },
                    icon: const Icon(Icons.receipt_long),
                    label: const Text('Print A4'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final bytes = await InvoiceService.buildThermalInvoicePdf(
                        invoiceNo: _repo.newInvoiceNumber(sale.id),
                        issuedAt: sale.createdAt,
                        customerName: sale.customerName,
                        lines: lines,
                        taxRate: 0,
                        discount: sale.discount,
                      );
                      if (!mounted) {
                        return;
                      }
                      await _printWithFallback(
                        bytes: bytes,
                        invoiceNo: _repo.newInvoiceNumber(sale.id),
                      );
                    },
                    icon: const Icon(Icons.print),
                    label: const Text('Print Thermal PDF'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _printViaBluetooth(
                      sale: sale,
                      lines: lines,
                      paper: ThermalPaper.mm55,
                    ),
                    icon: const Icon(Icons.bluetooth_connected),
                    label: const Text('BT 55mm'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _printViaBluetooth(
                      sale: sale,
                      lines: lines,
                      paper: ThermalPaper.mm80,
                    ),
                    icon: const Icon(Icons.bluetooth_connected),
                    label: const Text('BT 80mm'),
                  ),
                  if (sale.isCompleted)
                    OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.pop(context);
                        await _cancelSale(sale);
                      },
                      icon: const Icon(Icons.undo, color: Colors.redAccent),
                      label: const Text('Refund / Cancel'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_ReportData>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }

        final data = snapshot.data!;
        final filteredSales = _applyFilters(data.recentSales);

        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Reports',
                  style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 8),
              Text(
                'Business insights and transaction history.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _metricCard(
                      'Today Sales', '₹${data.todaySales.toStringAsFixed(0)}'),
                  _metricCard(
                      'Month Sales', '₹${data.monthSales.toStringAsFixed(0)}'),
                  _metricCard('Avg Order Value',
                      '₹${data.avgOrderValue.toStringAsFixed(0)}'),
                  _metricCard('Transactions', '${data.transactions}'),
                  _metricCard('Low Stock Items', '${data.lowStockItems}'),
                ],
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'Transactions',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const Spacer(),
                          ElevatedButton.icon(
                            onPressed: _exporting
                                ? null
                                : () => _exportTally(filteredSales),
                            icon: _exporting
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : const Icon(Icons.file_download),
                            label: Text(_exporting
                                ? 'Exporting...'
                                : 'Export Tally CSV'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          hintText: 'Search by invoice / customer / date',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                          ),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          _filterChip('All', _DateFilter.all),
                          _filterChip('Today', _DateFilter.today),
                          _filterChip('This Week', _DateFilter.week),
                          _filterChip('This Month', _DateFilter.month),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (filteredSales.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Text('No matching transactions.'),
                        )
                      else
                        ...filteredSales.map(
                          (sale) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.receipt),
                            title: Text(_repo.newInvoiceNumber(sale.id)),
                            subtitle: Text(
                              '${sale.customerName} • ${DateFormat('dd MMM, hh:mm a').format(sale.createdAt)}',
                            ),
                            trailing: Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: sale.isCompleted
                                        ? const Color(0xFFE8F5E9)
                                        : const Color(0xFFFFEBEE),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    sale.status,
                                    style: TextStyle(
                                      color: sale.isCompleted
                                          ? const Color(0xFF1B5E20)
                                          : const Color(0xFFB71C1C),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Text(
                                  '₹${sale.total.toStringAsFixed(0)}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700),
                                ),
                                OutlinedButton(
                                  onPressed: () => _showSaleDetails(sale),
                                  child: const Text('View Bill'),
                                ),
                                if (sale.isCompleted)
                                  OutlinedButton(
                                    onPressed: () => _cancelSale(sale),
                                    child: const Text('Refund/Cancel'),
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _filterChip(String label, _DateFilter value) {
    final selected = _dateFilter == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _dateFilter = value),
    );
  }

  Widget _metricCard(String title, String value) {
    return SizedBox(
      width: 240,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(color: Color(0xFF5D6676))),
              const SizedBox(height: 6),
              Text(
                value,
                style:
                    const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sumRow(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Text(label,
              style: TextStyle(
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
          const Spacer(),
          Text(value,
              style: TextStyle(
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
        ],
      ),
    );
  }
}

class _ReportData {
  const _ReportData({
    required this.todaySales,
    required this.monthSales,
    required this.avgOrderValue,
    required this.transactions,
    required this.lowStockItems,
    required this.recentSales,
  });

  final double todaySales;
  final double monthSales;
  final double avgOrderValue;
  final int transactions;
  final int lowStockItems;
  final List<Sale> recentSales;
}
