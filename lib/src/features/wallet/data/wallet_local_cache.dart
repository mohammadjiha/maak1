import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/wallet_account.dart';

/// حفظ آخر نسخة معروفة من المحفظة على الجهاز، فتظهر القيم فوراً عند فتح
/// الشاشة قبل وصول التحديث اللحظي من Firebase.
class WalletLocalCache {
  WalletLocalCache(this._prefs);

  final SharedPreferences _prefs;

  static String _key(String uid) => 'wallet_cache_$uid';

  WalletAccount? read(String uid) {
    final raw = _prefs.getString(_key(uid));
    if (raw == null) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return WalletAccount.fromMap(uid, map);
    } catch (error) {
      debugPrint('تعذّر قراءة كاش المحفظة: $error');
      return null;
    }
  }

  Future<void> write(String uid, WalletAccount account) async {
    await _prefs.setString(_key(uid), jsonEncode(account.toMap()));
  }

  Future<void> clear(String uid) async {
    await _prefs.remove(_key(uid));
  }
}
