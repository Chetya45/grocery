import 'package:csv/csv.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../models/store_models.dart';
import '../../services/inventory_export_service.dart';
import '../../services/store_repository.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key, required this.refreshToken});

  final int refreshToken;

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final StoreRepository _repo = StoreRepository.instance;
  final TextEditingController _queryController = TextEditingController();
  late Future<List<Product>> _productsFuture;
  int _rowsPerPage = 20;
  bool _exportingCsv = false;
  bool _exportingPdf = false;

  @override
  void initState() {
    super.initState();
    _productsFuture = _load();
  }

  @override
  void didUpdateWidget(covariant InventoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshToken != oldWidget.refreshToken) {
      setState(() => _productsFuture = _load(query: _queryController.text));
    }
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  Future<List<Product>> _load({String query = ''}) async {
    await _repo.ensureSeeded();
    return _repo.getProducts(query: query);
  }

  Future<void> _reload() async {
    setState(() {
      _productsFuture = _load(query: _queryController.text);
    });
  }

  List<List<dynamic>> _parseCsvRows(String content) {
    final clean = content.replaceFirst("\uFEFF", "").trim();

    List<List<dynamic>> tryParse(String delimiter) {
      return CsvToListConverter(
        shouldParseNumbers: false,
        fieldDelimiter: delimiter,
      ).convert(clean);
    }

    final candidates = <List<List<dynamic>>>[];
    for (final delimiter in const [",", ";", "\t"]) {
      try {
        final parsed = tryParse(delimiter);
        if (parsed.isNotEmpty) {
          candidates.add(parsed);
        }
      } catch (_) {}
    }

    if (candidates.isEmpty) {
      return const <List<dynamic>>[];
    }

    candidates.sort((a, b) {
      final aScore = a.first.length;
      final bScore = b.first.length;
      return bScore.compareTo(aScore);
    });

    return candidates.first;
  }

  double? _parseDecimal(String value) {
    var v = value.trim();
    if (v.isEmpty) {
      return null;
    }

    v = v.replaceAll(RegExp(r"[^0-9,.-]"), "");

    final hasComma = v.contains(",");
    final hasDot = v.contains(".");

    if (hasComma && !hasDot) {
      v = v.replaceAll(",", ".");
    } else if (hasComma && hasDot) {
      v = v.replaceAll(",", "");
    }

    return double.tryParse(v);
  }

  int? _parseIntValue(String value) {
    final d = _parseDecimal(value);
    return d?.round();
  }

  Future<void> _importCsv() async {
    const csvType = XTypeGroup(label: 'csv', extensions: ['csv']);
    final file = await openFile(acceptedTypeGroups: [csvType]);
    if (file == null) {
      return;
    }

    try {
      final content = await file.readAsString();
      final rows = _parseCsvRows(content);
      if (rows.isEmpty) {
        throw const FormatException('CSV is empty or not in valid CSV format');
      }

      final headers = rows.first
          .map((e) => e.toString().trim().toLowerCase().replaceAll(' ', '_'))
          .toList();
      int h(String name) => headers.indexOf(name);

      final nameIdx = h('name');
      final skuIdx = h('sku');
      final priceIdx = h('price');
      var stockIdx = h('stock');
      var reorderIdx = h('reorder_level');
      var gstIdx = h('gst_rate');
      var offerIdx = h('offer_percent');

      if (reorderIdx == -1) {
        reorderIdx = h('reorder');
      }
      if (gstIdx == -1) {
        gstIdx = h('gst');
      }
      if (offerIdx == -1) {
        offerIdx = h('offer');
      }

      if (nameIdx == -1 || skuIdx == -1 || priceIdx == -1) {
        throw const FormatException(
          'Required headers: name, sku, price (optional: stock, reorder_level, gst_rate, offer_percent)',
        );
      }

      if (stockIdx == -1) {
        stockIdx = -2;
      }
      if (reorderIdx == -1) {
        reorderIdx = -2;
      }
      if (gstIdx == -1) {
        gstIdx = -2;
      }
      if (offerIdx == -1) {
        offerIdx = -2;
      }

      var imported = 0;
      var skipped = 0;

      for (var i = 1; i < rows.length; i++) {
        final row = rows[i];

        String field(int idx) {
          if (idx < 0 || idx >= row.length) {
            return '';
          }
          return row[idx].toString().trim();
        }

        final name = field(nameIdx);
        final sku = field(skuIdx);
        final price = _parseDecimal(field(priceIdx));
        final stock = _parseIntValue(field(stockIdx));
        final reorder = _parseIntValue(field(reorderIdx));
        final gst = _parseDecimal(field(gstIdx));
        final offer = _parseDecimal(field(offerIdx));

        if (name.isEmpty || sku.isEmpty || price == null || price <= 0) {
          skipped++;
          continue;
        }

        final product = Product(
          id: 'csv-${DateTime.now().microsecondsSinceEpoch}-$i',
          name: name,
          sku: sku,
          price: price,
          stock: (stock ?? 0).clamp(0, 100000),
          reorderLevel: (reorder ?? 8).clamp(0, 100000),
          gstRate: (gst ?? 0).clamp(0, 50),
          offerPercent: (offer ?? 0).clamp(0, 90),
        );

        await _repo.saveProduct(product);
        imported++;
      }

      await _reload();
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'CSV import complete. Imported: $imported, Skipped: $skipped'),
        ),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('CSV import failed: $e')),
      );
    }
  }

  Future<void> _exportCsv(List<Product> rows) async {
    if (_exportingCsv) {
      return;
    }

    setState(() => _exportingCsv = true);
    try {
      final result = await InventoryExportService.exportCsv(rows);
      if (!mounted) {
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Inventory CSV Exported'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Items: ${result.count}'),
              const SizedBox(height: 8),
              SelectableText(result.path),
            ],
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
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('CSV export failed: $e')));
    } finally {
      if (mounted) {
        setState(() => _exportingCsv = false);
      }
    }
  }

  Future<void> _exportPdf(List<Product> rows) async {
    if (_exportingPdf) {
      return;
    }

    setState(() => _exportingPdf = true);
    try {
      final result = await InventoryExportService.exportPdf(rows);
      if (!mounted) {
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Inventory PDF Exported'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Items: ${result.count}'),
              const SizedBox(height: 8),
              SelectableText(result.path),
            ],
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
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('PDF export failed: $e')));
    } finally {
      if (mounted) {
        setState(() => _exportingPdf = false);
      }
    }
  }

  Future<void> _addOrEditProduct({Product? product}) async {
    final nameController = TextEditingController(text: product?.name ?? '');
    final skuController = TextEditingController(text: product?.sku ?? '');
    final priceController =
        TextEditingController(text: product?.price.toStringAsFixed(2) ?? '');
    final stockController =
        TextEditingController(text: product?.stock.toString() ?? '10');
    final reorderController =
        TextEditingController(text: product?.reorderLevel.toString() ?? '8');
    final gstController =
        TextEditingController(text: product?.gstRate.toStringAsFixed(2) ?? '0');
    final offerController = TextEditingController(
      text: product?.offerPercent.toStringAsFixed(2) ?? '0',
    );

    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) {
        return AlertDialog(
          title: Text(product == null ? 'Add Product' : 'Edit Product'),
          content: SizedBox(
            width: 460,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: nameController,
                      decoration:
                          const InputDecoration(labelText: 'Product name'),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: skuController,
                      decoration:
                          const InputDecoration(labelText: 'SKU / Barcode'),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: priceController,
                      decoration: const InputDecoration(labelText: 'Price'),
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      validator: (v) {
                        final p = double.tryParse(v ?? '');
                        if (p == null || p <= 0) {
                          return 'Enter valid price';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: stockController,
                            decoration:
                                const InputDecoration(labelText: 'Stock'),
                            keyboardType: TextInputType.number,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: reorderController,
                            decoration: const InputDecoration(
                                labelText: 'Reorder level'),
                            keyboardType: TextInputType.number,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: gstController,
                            decoration:
                                const InputDecoration(labelText: 'GST %'),
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            validator: (v) {
                              final gst = double.tryParse(v ?? '');
                              if (gst == null || gst < 0 || gst > 50) {
                                return '0-50 only';
                              }
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: offerController,
                            decoration:
                                const InputDecoration(labelText: 'Offer %'),
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            validator: (v) {
                              final offer = double.tryParse(v ?? '');
                              if (offer == null || offer < 0 || offer > 90) {
                                return '0-90 only';
                              }
                              return null;
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (!formKey.currentState!.validate()) {
                  return;
                }
                Navigator.pop(context, true);
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );

    if (saved != true) {
      return;
    }

    final item = Product(
      id: product?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      name: nameController.text.trim(),
      sku: skuController.text.trim(),
      price: double.parse(priceController.text.trim()),
      stock: int.tryParse(stockController.text.trim()) ?? 0,
      reorderLevel: int.tryParse(reorderController.text.trim()) ?? 8,
      gstRate: (double.tryParse(gstController.text.trim()) ?? 0).clamp(0, 50),
      offerPercent:
          (double.tryParse(offerController.text.trim()) ?? 0).clamp(0, 90),
    );

    try {
      await _repo.saveProduct(item);
      await _reload();
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
                Text('${product == null ? 'Added' : 'Updated'} ${item.name}')),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Save failed: $e')));
    }
  }

  Future<void> _deleteProduct(Product product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Product'),
        content: Text('Delete ${product.name}? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    try {
      await _repo.deleteProduct(product.id);
      await _reload();
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Deleted ${product.name}')));
    } catch (e) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _loadUpTo400Items() async {
    await _repo.ensureDemoProducts(targetCount: 400);
    await _reload();
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Inventory expanded up to 400 items.')),
    );
  }

  Widget _toolbar(List<Product> rows) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: () => _addOrEditProduct(),
          icon: const Icon(Icons.add),
          label: const Text('Add Item'),
        ),
        OutlinedButton.icon(
          onPressed: _importCsv,
          icon: const Icon(Icons.upload_file),
          label: const Text('Import CSV'),
        ),
        OutlinedButton.icon(
          onPressed: _exportingCsv ? null : () => _exportCsv(rows),
          icon: _exportingCsv
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.table_view),
          label: Text(_exportingCsv ? 'Exporting CSV...' : 'Export CSV'),
        ),
        OutlinedButton.icon(
          onPressed: _exportingPdf ? null : () => _exportPdf(rows),
          icon: _exportingPdf
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.picture_as_pdf),
          label: Text(_exportingPdf ? 'Exporting PDF...' : 'Export PDF'),
        ),
        OutlinedButton.icon(
          onPressed: _loadUpTo400Items,
          icon: const Icon(Icons.auto_awesome),
          label: const Text('Load 400 Items'),
        ),
        OutlinedButton.icon(
          onPressed: () => setState(
              () => _productsFuture = _load(query: _queryController.text)),
          icon: const Icon(Icons.refresh),
          label: const Text('Refresh'),
        ),
      ],
    );
  }

  Widget _table(List<Product> rows) {
    final lowStock = rows.where((p) => p.isLowStock).length;
    final source = _ProductDataSource(
      rows,
      onEdit: (p) => _addOrEditProduct(product: p),
      onDelete: _deleteProduct,
    );

    return Column(
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFEAF0FD),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFBFD0F8)),
          ),
          child: Text(
            'Total items: ${rows.length}  |  Low stock: $lowStock',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        Card(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: 1150,
              child: PaginatedDataTable(
                header: const Text('Product Catalog'),
                rowsPerPage: _rowsPerPage,
                availableRowsPerPage: const [10, 20, 50, 100],
                onRowsPerPageChanged: (value) {
                  if (value != null) {
                    setState(() => _rowsPerPage = value);
                  }
                },
                columns: const [
                  DataColumn(label: Text('Name')),
                  DataColumn(label: Text('SKU')),
                  DataColumn(label: Text('Price')),
                  DataColumn(label: Text('GST %')),
                  DataColumn(label: Text('Offer %')),
                  DataColumn(label: Text('Stock')),
                  DataColumn(label: Text('Reorder')),
                  DataColumn(label: Text('Actions')),
                ],
                source: source,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _desktop(FutureBuilder<List<Product>> futureBuilder) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Inventory', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 8),
        Text(
          'Live stock levels with GST and Offer settings.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _queryController,
          decoration: const InputDecoration(
            hintText: 'Filter by name or SKU',
            prefixIcon: Icon(Icons.search),
          ),
          onSubmitted: (value) =>
              setState(() => _productsFuture = _load(query: value)),
        ),
        const SizedBox(height: 12),
        Expanded(child: futureBuilder),
      ],
    );
  }

  Widget _mobile(FutureBuilder<List<Product>> futureBuilder) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Inventory', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 8),
          Text(
            'Live stock levels with GST and Offer settings.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _queryController,
            decoration: const InputDecoration(
              hintText: 'Filter by name or SKU',
              prefixIcon: Icon(Icons.search),
            ),
            onSubmitted: (value) =>
                setState(() => _productsFuture = _load(query: value)),
          ),
          const SizedBox(height: 12),
          SizedBox(height: 700, child: futureBuilder),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final futureBuilder = FutureBuilder<List<Product>>(
      future: _productsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }

        final rows = snapshot.data ?? const <Product>[];

        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _toolbar(rows),
              const SizedBox(height: 12),
              _table(rows),
            ],
          ),
        );
      },
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 900;
        if (isMobile) {
          return _mobile(futureBuilder);
        }
        return _desktop(futureBuilder);
      },
    );
  }
}

class _ProductDataSource extends DataTableSource {
  _ProductDataSource(this.rows, {required this.onEdit, required this.onDelete});

  final List<Product> rows;
  final void Function(Product product) onEdit;
  final void Function(Product product) onDelete;

  @override
  DataRow? getRow(int index) {
    if (index >= rows.length) {
      return null;
    }

    final p = rows[index];
    return DataRow.byIndex(
      index: index,
      cells: [
        DataCell(Text(p.name)),
        DataCell(Text(p.sku)),
        DataCell(Text('₹${p.price.toStringAsFixed(2)}')),
        DataCell(Text(p.gstRate.toStringAsFixed(1))),
        DataCell(Text(p.offerPercent.toStringAsFixed(1))),
        DataCell(Text('${p.stock}')),
        DataCell(Text('${p.reorderLevel}')),
        DataCell(
          Row(
            children: [
              IconButton(
                tooltip: 'Edit',
                onPressed: () => onEdit(p),
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: 'Delete',
                onPressed: () => onDelete(p),
                icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  bool get isRowCountApproximate => false;

  @override
  int get rowCount => rows.length;

  @override
  int get selectedRowCount => 0;
}
