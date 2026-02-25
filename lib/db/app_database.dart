import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();
  Database? _database;

  Future<Database> get database async {
    if (_database != null) {
      return _database!;
    }
    _database = await _open();
    return _database!;
  }

  Future<Database> _open() async {
    final docDir = await getApplicationDocumentsDirectory();
    final dbPath = p.join(docDir.path, 'general_store.db');
    return openDatabase(
      dbPath,
      version: 5,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE products (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            sku TEXT NOT NULL UNIQUE,
            price REAL NOT NULL,
            stock INTEGER NOT NULL,
            reorder_level INTEGER NOT NULL,
            gst_rate REAL NOT NULL DEFAULT 0,
            offer_percent REAL NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE sales (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            created_at TEXT NOT NULL,
            customer_name TEXT NOT NULL DEFAULT 'Walk-in Customer',
            subtotal REAL NOT NULL,
            tax REAL NOT NULL,
            discount REAL NOT NULL,
            total REAL NOT NULL,
            status TEXT NOT NULL DEFAULT 'COMPLETED',
            refunded_at TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE sale_items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            sale_id INTEGER NOT NULL,
            product_id TEXT NOT NULL,
            product_name TEXT NOT NULL,
            qty INTEGER NOT NULL,
            unit_price REAL NOT NULL,
            gst_rate REAL NOT NULL DEFAULT 0,
            offer_percent REAL NOT NULL DEFAULT 0,
            line_total REAL NOT NULL,
            FOREIGN KEY (sale_id) REFERENCES sales(id)
          )
        ''');
        await db.execute('''
          CREATE TABLE users (
            username TEXT PRIMARY KEY,
            password_hash TEXT NOT NULL,
            display_name TEXT NOT NULL
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            "ALTER TABLE sales ADD COLUMN customer_name TEXT NOT NULL DEFAULT 'Walk-in Customer'",
          );
        }
        if (oldVersion < 3) {
          await db.execute(
            'ALTER TABLE products ADD COLUMN gst_rate REAL NOT NULL DEFAULT 0',
          );
          await db.execute(
            'ALTER TABLE products ADD COLUMN offer_percent REAL NOT NULL DEFAULT 0',
          );
          await db.execute(
            'ALTER TABLE sale_items ADD COLUMN gst_rate REAL NOT NULL DEFAULT 0',
          );
          await db.execute(
            'ALTER TABLE sale_items ADD COLUMN offer_percent REAL NOT NULL DEFAULT 0',
          );
        }
        if (oldVersion < 4) {
          await db.execute(
            "ALTER TABLE sales ADD COLUMN status TEXT NOT NULL DEFAULT 'COMPLETED'",
          );
          await db.execute('ALTER TABLE sales ADD COLUMN refunded_at TEXT');
        }
        if (oldVersion < 5) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS users (
              username TEXT PRIMARY KEY,
              password_hash TEXT NOT NULL,
              display_name TEXT NOT NULL
            )
          ''');
        }
      },
    );
  }
}
