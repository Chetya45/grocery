class Product {
  const Product({
    required this.id,
    required this.name,
    required this.sku,
    required this.price,
    required this.stock,
    required this.reorderLevel,
    this.gstRate = 0,
    this.offerPercent = 0,
  });

  final String id;
  final String name;
  final String sku;
  final double price;
  final int stock;
  final int reorderLevel;
  final double gstRate;
  final double offerPercent;

  bool get isLowStock => stock <= reorderLevel;

  Product copyWith({
    String? id,
    String? name,
    String? sku,
    double? price,
    int? stock,
    int? reorderLevel,
    double? gstRate,
    double? offerPercent,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      sku: sku ?? this.sku,
      price: price ?? this.price,
      stock: stock ?? this.stock,
      reorderLevel: reorderLevel ?? this.reorderLevel,
      gstRate: gstRate ?? this.gstRate,
      offerPercent: offerPercent ?? this.offerPercent,
    );
  }

  factory Product.fromMap(Map<String, Object?> map) {
    return Product(
      id: map['id'] as String,
      name: map['name'] as String,
      sku: map['sku'] as String,
      price: (map['price'] as num).toDouble(),
      stock: map['stock'] as int,
      reorderLevel: map['reorder_level'] as int,
      gstRate: ((map['gst_rate'] as num?) ?? 0).toDouble(),
      offerPercent: ((map['offer_percent'] as num?) ?? 0).toDouble(),
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'name': name,
      'sku': sku,
      'price': price,
      'stock': stock,
      'reorder_level': reorderLevel,
      'gst_rate': gstRate,
      'offer_percent': offerPercent,
    };
  }
}

class CartLine {
  const CartLine({
    required this.productId,
    required this.productName,
    required this.qty,
    required this.unitPrice,
    this.gstRate = 0,
    this.offerPercent = 0,
  });

  final String productId;
  final String productName;
  final int qty;
  final double unitPrice;
  final double gstRate;
  final double offerPercent;

  double get offerAmountPerUnit => unitPrice * (offerPercent / 100);
  double get taxableUnitPrice => unitPrice - offerAmountPerUnit;
  double get gstAmountPerUnit => taxableUnitPrice * (gstRate / 100);
  double get effectiveUnitPrice => taxableUnitPrice + gstAmountPerUnit;

  double get baseAmountTotal => qty * unitPrice;
  double get offerAmountTotal => qty * offerAmountPerUnit;
  double get taxableAmountTotal => qty * taxableUnitPrice;
  double get gstAmountTotal => qty * gstAmountPerUnit;
  double get lineTotal => qty * effectiveUnitPrice;

  CartLine copyWith({
    String? productId,
    String? productName,
    int? qty,
    double? unitPrice,
    double? gstRate,
    double? offerPercent,
  }) {
    return CartLine(
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      qty: qty ?? this.qty,
      unitPrice: unitPrice ?? this.unitPrice,
      gstRate: gstRate ?? this.gstRate,
      offerPercent: offerPercent ?? this.offerPercent,
    );
  }
}

class SalesSnapshot {
  const SalesSnapshot({
    required this.todaySales,
    required this.monthSales,
    required this.avgOrderValue,
    required this.transactions,
  });

  final double todaySales;
  final double monthSales;
  final double avgOrderValue;
  final int transactions;
}

class Sale {
  const Sale({
    required this.id,
    required this.createdAt,
    required this.customerName,
    required this.subtotal,
    required this.tax,
    required this.discount,
    required this.total,
    required this.status,
    this.refundedAt,
  });

  final int id;
  final DateTime createdAt;
  final String customerName;
  final double subtotal;
  final double tax;
  final double discount;
  final double total;
  final String status;
  final DateTime? refundedAt;

  bool get isCompleted => status == 'COMPLETED';
}
