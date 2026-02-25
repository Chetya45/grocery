import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart';

import '../data/mock_data.dart';
import '../db/app_database.dart';
import '../models/store_models.dart';

class StoreRepository {
  StoreRepository._();

  static final StoreRepository instance = StoreRepository._();

  Future<void> ensureSeeded() async {
    final db = await AppDatabase.instance.database;
    final count = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM products'),
    );
    if ((count ?? 0) > 0) {
      return;
    }

    final batch = db.batch();
    for (final p in products) {
      batch.insert('products', p.toMap());
    }
    await batch.commit(noResult: true);
  }

  Future<List<Product>> getProducts({String query = ''}) async {
    final db = await AppDatabase.instance.database;
    final q = query.trim().toLowerCase();
    final maps = q.isEmpty
        ? await db.query('products', orderBy: 'name ASC')
        : await db.query(
            'products',
            where: 'LOWER(name) LIKE ? OR LOWER(sku) LIKE ?',
            whereArgs: ['%$q%', '%$q%'],
            orderBy: 'name ASC',
          );
    return maps.map(Product.fromMap).toList();
  }

  Future<void> saveProduct(Product product) async {
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      final byId = await txn.query(
        'products',
        where: 'id = ?',
        whereArgs: [product.id],
        limit: 1,
      );
      if (byId.isNotEmpty) {
        await txn.update(
          'products',
          product.toMap(),
          where: 'id = ?',
          whereArgs: [product.id],
        );
        return;
      }

      final bySku = await txn.query(
        'products',
        where: 'LOWER(sku) = ?',
        whereArgs: [product.sku.toLowerCase()],
        limit: 1,
      );
      if (bySku.isNotEmpty) {
        final existingId = bySku.first['id'] as String;
        await txn.update(
          'products',
          product.copyWith(id: existingId).toMap(),
          where: 'id = ?',
          whereArgs: [existingId],
        );
        return;
      }

      await txn.insert('products', product.toMap());
    });
  }

  Future<void> deleteProduct(String productId) async {
    final db = await AppDatabase.instance.database;
    final used = Sqflite.firstIntValue(
      await db.rawQuery(
        'SELECT COUNT(*) FROM sale_items WHERE product_id = ?',
        [productId],
      ),
    );
    if ((used ?? 0) > 0) {
      throw StateError('Cannot delete. This item exists in past invoices.');
    }

    await db.delete('products', where: 'id = ?', whereArgs: [productId]);
  }

  Future<void> ensureDemoProducts({int targetCount = 400}) async {
    final cappedTarget = targetCount.clamp(1, 400);
    final db = await AppDatabase.instance.database;
    final currentCount = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM products'),
    );
    final existing = currentCount ?? 0;
    if (existing >= cappedTarget) {
      return;
    }

    final batch = db.batch();
    for (var i = existing + 1; i <= cappedTarget; i++) {
      batch.insert(
        'products',
        {
          'id': 'auto-$i',
          'name': 'Store Item $i',
          'sku': 'SKU-${i.toString().padLeft(4, '0')}',
          'price': 20 + (i % 180),
          'stock': 10 + (i % 90),
          'reorder_level': 8,
          'gst_rate': (i % 3) * 6,
          'offer_percent': i % 5 == 0 ? 5 : 0,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<Product?> findProductByCode(String code) async {
    final db = await AppDatabase.instance.database;
    final normalized = code.trim().toLowerCase();
    if (normalized.isEmpty) {
      return null;
    }
    final maps = await db.query(
      'products',
      where: 'LOWER(sku) = ? OR LOWER(name) = ?',
      whereArgs: [normalized, normalized],
      limit: 1,
    );
    if (maps.isEmpty) {
      return null;
    }
    return Product.fromMap(maps.first);
  }

  Future<int> completeSale({
    required String customerName,
    required List<CartLine> lines,
    required double taxRate,
    required double discount,
  }) async {
    if (lines.isEmpty) {
      throw ArgumentError('Cart must not be empty.');
    }

    final db = await AppDatabase.instance.database;
    final subtotal =
        lines.fold<double>(0, (sum, item) => sum + item.baseAmountTotal);
    final calculatedTax =
        lines.fold<double>(0, (sum, item) => sum + item.gstAmountTotal);
    final fallbackTax =
        lines.fold<double>(0, (sum, item) => sum + item.taxableAmountTotal) *
            taxRate;
    final tax = calculatedTax > 0 ? calculatedTax : fallbackTax;
    final total =
        lines.fold<double>(0, (sum, item) => sum + item.lineTotal) - discount;

    return db.transaction((txn) async {
      for (final line in lines) {
        final result = await txn.query(
          'products',
          columns: ['stock'],
          where: 'id = ?',
          whereArgs: [line.productId],
          limit: 1,
        );
        if (result.isEmpty) {
          throw StateError('Product not found for ${line.productName}.');
        }
        final currentStock = result.first['stock'] as int;
        if (currentStock < line.qty) {
          throw StateError('Insufficient stock for ${line.productName}.');
        }

        await txn.update(
          'products',
          {'stock': currentStock - line.qty},
          where: 'id = ?',
          whereArgs: [line.productId],
        );
      }

      final saleId = await txn.insert('sales', {
        'created_at': DateTime.now().toIso8601String(),
        'customer_name': customerName,
        'subtotal': subtotal,
        'tax': tax,
        'discount': discount,
        'total': total,
        'status': 'COMPLETED',
      });

      final batch = txn.batch();
      for (final line in lines) {
        batch.insert('sale_items', {
          'sale_id': saleId,
          'product_id': line.productId,
          'product_name': line.productName,
          'qty': line.qty,
          'unit_price': line.unitPrice,
          'gst_rate': line.gstRate,
          'offer_percent': line.offerPercent,
          'line_total': line.lineTotal,
        });
      }
      await batch.commit(noResult: true);

      return saleId;
    });
  }

  Future<void> cancelSale(int saleId) async {
    final db = await AppDatabase.instance.database;

    await db.transaction((txn) async {
      final sales = await txn.query(
        'sales',
        where: 'id = ?',
        whereArgs: [saleId],
        limit: 1,
      );
      if (sales.isEmpty) {
        throw StateError('Sale not found.');
      }

      final status = (sales.first['status'] as String?) ?? 'COMPLETED';
      if (status != 'COMPLETED') {
        throw StateError('This sale is already $status.');
      }

      final lines = await txn.query(
        'sale_items',
        where: 'sale_id = ?',
        whereArgs: [saleId],
      );

      for (final line in lines) {
        final productId = line['product_id'] as String;
        final qty = line['qty'] as int;

        final product = await txn.query(
          'products',
          columns: ['stock'],
          where: 'id = ?',
          whereArgs: [productId],
          limit: 1,
        );

        if (product.isNotEmpty) {
          final stock = product.first['stock'] as int;
          await txn.update(
            'products',
            {'stock': stock + qty},
            where: 'id = ?',
            whereArgs: [productId],
          );
        }
      }

      await txn.update(
        'sales',
        {
          'status': 'CANCELLED',
          'refunded_at': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [saleId],
      );
    });
  }

  Future<List<Sale>> getRecentSales({int limit = 150}) async {
    final db = await AppDatabase.instance.database;
    final maps = await db.query(
      'sales',
      orderBy: 'datetime(created_at) DESC',
      limit: limit,
    );

    return maps.map((m) {
      return Sale(
        id: m['id'] as int,
        createdAt:
            DateTime.tryParse(m['created_at'] as String) ?? DateTime.now(),
        customerName: (m['customer_name'] as String?) ?? 'Walk-in Customer',
        subtotal: (m['subtotal'] as num).toDouble(),
        tax: (m['tax'] as num).toDouble(),
        discount: (m['discount'] as num).toDouble(),
        total: (m['total'] as num).toDouble(),
        status: (m['status'] as String?) ?? 'COMPLETED',
        refundedAt: m['refunded_at'] == null
            ? null
            : DateTime.tryParse(m['refunded_at'] as String),
      );
    }).toList();
  }

  Future<List<CartLine>> getSaleLines(int saleId) async {
    final db = await AppDatabase.instance.database;
    final maps = await db.query(
      'sale_items',
      where: 'sale_id = ?',
      whereArgs: [saleId],
      orderBy: 'id ASC',
    );

    return maps
        .map(
          (m) => CartLine(
            productId: m['product_id'] as String,
            productName: m['product_name'] as String,
            qty: m['qty'] as int,
            unitPrice: (m['unit_price'] as num).toDouble(),
            gstRate: ((m['gst_rate'] as num?) ?? 0).toDouble(),
            offerPercent: ((m['offer_percent'] as num?) ?? 0).toDouble(),
          ),
        )
        .toList();
  }

  Future<SalesSnapshot> getSalesSnapshot() async {
    final db = await AppDatabase.instance.database;
    final now = DateTime.now();
    final dayStart = DateTime(now.year, now.month, now.day).toIso8601String();
    final monthStart = DateTime(now.year, now.month).toIso8601String();

    final today = Sqflite.firstIntValue(
      await db.rawQuery(
        "SELECT CAST(COALESCE(SUM(total), 0) AS INTEGER) FROM sales WHERE created_at >= ? AND status = 'COMPLETED'",
        [dayStart],
      ),
    );

    final month = Sqflite.firstIntValue(
      await db.rawQuery(
        "SELECT CAST(COALESCE(SUM(total), 0) AS INTEGER) FROM sales WHERE created_at >= ? AND status = 'COMPLETED'",
        [monthStart],
      ),
    );

    final txns = Sqflite.firstIntValue(
      await db
          .rawQuery("SELECT COUNT(*) FROM sales WHERE status = 'COMPLETED'"),
    );

    final avg = Sqflite.firstIntValue(
      await db.rawQuery(
        "SELECT CAST(COALESCE(AVG(total), 0) AS INTEGER) FROM sales WHERE status = 'COMPLETED'",
      ),
    );

    return SalesSnapshot(
      todaySales: (today ?? 0).toDouble(),
      monthSales: (month ?? 0).toDouble(),
      avgOrderValue: (avg ?? 0).toDouble(),
      transactions: txns ?? 0,
    );
  }

  String newInvoiceNumber(int saleId) {
    final day = DateFormat('yyyyMMdd').format(DateTime.now());
    return 'INV-$day-${saleId.toString().padLeft(4, '0')}';
  }
}
