import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../db/app_database.dart';

class AuthService {
  AuthService._();

  static final AuthService instance = AuthService._();

  static const String _defaultUsername = 'admin';
  static const String _defaultPassword = 'admin123';

  String hashPassword(String password) {
    return sha256.convert(utf8.encode(password)).toString();
  }

  Future<void> ensureDefaultUser() async {
    final db = await AppDatabase.instance.database;
    final count = await db.rawQuery('SELECT COUNT(*) AS c FROM users');
    final existing = (count.first['c'] as int?) ?? 0;
    if (existing > 0) {
      return;
    }

    await db.insert('users', {
      'username': _defaultUsername,
      'password_hash': hashPassword(_defaultPassword),
      'display_name': 'Store Admin',
    });
  }

  Future<String?> login(
      {required String username, required String password}) async {
    final db = await AppDatabase.instance.database;
    final normalized = username.trim().toLowerCase();
    if (normalized.isEmpty || password.isEmpty) {
      return null;
    }

    final rows = await db.query(
      'users',
      where: 'LOWER(username) = ?',
      whereArgs: [normalized],
      limit: 1,
    );

    if (rows.isEmpty) {
      return null;
    }

    final row = rows.first;
    final expected = row['password_hash'] as String;
    final actual = hashPassword(password);
    if (actual != expected) {
      return null;
    }

    return (row['display_name'] as String?)?.trim().isNotEmpty == true
        ? row['display_name'] as String
        : row['username'] as String;
  }
}
