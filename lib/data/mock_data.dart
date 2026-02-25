import '../models/store_models.dart';

const products = <Product>[
  Product(
    id: 'p1',
    name: 'Basmati Rice 5kg',
    sku: 'RIC-5K-001',
    price: 420,
    stock: 24,
    reorderLevel: 8,
  ),
  Product(
    id: 'p2',
    name: 'Sunflower Oil 1L',
    sku: 'OIL-1L-004',
    price: 165,
    stock: 12,
    reorderLevel: 10,
  ),
  Product(
    id: 'p3',
    name: 'Detergent Powder',
    sku: 'DTR-500-009',
    price: 95,
    stock: 30,
    reorderLevel: 10,
  ),
  Product(
    id: 'p4',
    name: 'Milk 500ml',
    sku: 'MLK-500-101',
    price: 28,
    stock: 6,
    reorderLevel: 10,
  ),
  Product(
    id: 'p5',
    name: 'Toor Dal 1kg',
    sku: 'DAL-1K-321',
    price: 145,
    stock: 19,
    reorderLevel: 7,
  ),
  Product(
    id: 'p6',
    name: 'Wheat Flour 10kg',
    sku: 'FLT-10K-080',
    price: 510,
    stock: 5,
    reorderLevel: 6,
  ),
];

const cartLines = <CartLine>[
  CartLine(
      productId: 'p1', productName: 'Basmati Rice 5kg', qty: 1, unitPrice: 420),
  CartLine(
      productId: 'p2', productName: 'Sunflower Oil 1L', qty: 2, unitPrice: 165),
  CartLine(
      productId: 'p3', productName: 'Detergent Powder', qty: 1, unitPrice: 95),
  CartLine(productId: 'p4', productName: 'Milk 500ml', qty: 4, unitPrice: 28),
];
