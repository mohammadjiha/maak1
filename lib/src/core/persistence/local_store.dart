import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/onboarding/application/onboarding_providers.dart';

/// مساحات أسماء التخزين المحلي الموحّد. كل ما يُحفظ لمستخدم يمرّ من هنا،
/// بمفتاح يحمل uid، فلا يقرأ حساب شيئاً لحساب آخر على نفس الجهاز.
///
/// لكل مساحة مدة صلاحية: ما تجاوزها يُعامل كأنه غير موجود ويُحذف.
enum StoreNamespace {
  /// آخر شاشة ذات معنى (معرّفات فقط، لا لقطة بيانات).
  lastScreen(Duration(hours: 24)),

  /// التبويب المختار في الهيكل السفلي.
  tab(Duration(days: 30)),

  /// مسودة إتمام الطلب لكل محطة (الطابق، الملاحظة، طريقة الدفع...).
  checkoutDraft(Duration(days: 7)),

  /// رسالة لم تُرسل في محادثة (طلب، محطة، دعم).
  chatDraft(Duration(days: 7)),

  /// تذكرة دعم جديدة لم تُرسل.
  ticketDraft(Duration(days: 14)),

  /// مسودة منتج (إضافة أو تعديل) عند صاحب المحطة.
  productDraft(Duration(days: 14)),

  /// مسودة تعديل بيانات المحطة.
  stationDraft(Duration(days: 14)),

  /// مسودة عنوان توصيل.
  addressDraft(Duration(days: 7));

  const StoreNamespace(this.ttl);

  final Duration ttl;
}

/// مساحات تُحذف عند تسجيل الخروج الصريح: تخصّ الجلسة النشطة وقد تكشف ما
/// كان المستخدم يفعله أو يكتبه. المسودات الأخرى تبقى مربوطة بحسابه وحده ولا
/// تُستعاد إلا بعد دخوله هو.
const kClearedOnLogout = {
  StoreNamespace.lastScreen,
  StoreNamespace.chatDraft,
  StoreNamespace.ticketDraft,
};

/// نسخة صيغة الغلاف. تغييرها يتجاهل كل المحفوظ القديم بدل قراءته خطأً
/// (مثلاً بعد تحديث يغيّر شكل البيانات).
const kStoreFormatVersion = 1;

const _prefix = 'ls$kStoreFormatVersion';

/// أسماء حقول لا تُحفظ أبداً على الجهاز مهما كان السياق: كلمات مرور، رموز
/// تحقق، بيانات بطاقات. المطابقة على اسم الحقل بعد تبسيطه.
final _sensitiveSuffix = RegExp(
  r'(password|passwd|otp|otpcode|smscode|verificationcode|verificationid|'
  r'cardnumber|cvv|cvc|secret|token|idtoken|refreshtoken|accesstoken)$',
);
const _sensitiveExact = {'pin', 'pan', 'pwd', 'code'};

/// هل [key] اسم حقل حساس؟ (للاختبارات وللحارس).
bool isSensitiveFieldName(String key) {
  final k = key.toLowerCase().replaceAll(RegExp(r'[_\-\s]'), '');
  return _sensitiveExact.contains(k) || _sensitiveSuffix.hasMatch(k);
}

/// يحذف أي حقل حساس من [data] (بعمق). في وضع التطوير يفشل بصوت عالٍ كي
/// يُكتشف الخطأ في المراجعة لا في هاتف عميل.
Map<String, Object?> stripSensitive(Map<String, Object?> data) {
  Object? clean(Object? v) {
    if (v is Map) {
      final out = <String, Object?>{};
      for (final e in v.entries) {
        final k = '${e.key}';
        if (isSensitiveFieldName(k)) {
          assert(false, 'محاولة حفظ حقل حساس على الجهاز: $k');
          continue;
        }
        out[k] = clean(e.value);
      }
      return out;
    }
    if (v is List) return [for (final x in v) clean(x)];
    return v;
  }

  return clean(data) as Map<String, Object?>;
}

/// سجل محفوظ مع وقت حفظه.
@immutable
class StoredEntry {
  const StoredEntry(this.data, this.savedAt);

  final Map<String, Object?> data;
  final DateTime savedAt;
}

/// التخزين المحلي الموحّد للحالة القابلة للاستعادة (لا للبيانات المرجعية:
/// تلك مصدرها Firebase دائماً).
///
/// المفتاح: `ls1.<uid>.<namespace>.<id>`، والقيمة غلاف JSON:
/// `{"v": نسخة البيانات, "at": وقت الحفظ, "d": البيانات}`.
class LocalStore {
  LocalStore(this._prefs, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final SharedPreferences? _prefs;
  final DateTime Function() _clock;

  /// نسخة في الذاكرة حين لا يتوفر SharedPreferences (بعض الاختبارات).
  final Map<String, String> _memory = {};

  static String keyOf(String uid, StoreNamespace ns, String id) =>
      '$_prefix.$uid.${ns.name}.$id';

  static String _nsPrefix(String uid, StoreNamespace ns) =>
      '$_prefix.$uid.${ns.name}.';

  String? _get(String key) => _prefs?.getString(key) ?? _memory[key];

  Iterable<String> get _keys => _prefs?.getKeys() ?? _memory.keys;

  Future<void> _remove(String key) async {
    _memory.remove(key);
    await _prefs?.remove(key);
  }

  /// يقرأ سجلاً صالحاً، أو null إن لم يوجد أو انتهت صلاحيته أو تغيّرت
  /// نسخة بياناته أو تلف. ما لا يصلح يُحذف.
  StoredEntry? read(
    String uid,
    StoreNamespace ns,
    String id, {
    int version = 1,
  }) {
    if (uid.isEmpty) return null;
    final key = keyOf(uid, ns, id);
    final raw = _get(key);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map || json['v'] != version || json['d'] is! Map) {
        _remove(key);
        return null;
      }
      final at = DateTime.fromMillisecondsSinceEpoch(json['at'] as int);
      if (_clock().difference(at) > ns.ttl) {
        _remove(key);
        return null;
      }
      return StoredEntry(Map<String, Object?>.from(json['d'] as Map), at);
    } catch (_) {
      _remove(key);
      return null;
    }
  }

  /// يحفظ [data] (بعد حذف أي حقل حساس منه).
  Future<void> write(
    String uid,
    StoreNamespace ns,
    String id,
    Map<String, Object?> data, {
    int version = 1,
  }) async {
    if (uid.isEmpty) return;
    final key = keyOf(uid, ns, id);
    final raw = jsonEncode({
      'v': version,
      'at': _clock().millisecondsSinceEpoch,
      'd': stripSensitive(data),
    });
    if (_prefs == null) {
      _memory[key] = raw;
    } else {
      await _prefs.setString(key, raw);
    }
  }

  Future<void> remove(String uid, StoreNamespace ns, String id) =>
      _remove(keyOf(uid, ns, id));

  /// معرّفات السجلات المحفوظة لـ[uid] في [ns].
  List<String> idsIn(String uid, StoreNamespace ns) {
    final p = _nsPrefix(uid, ns);
    return [
      for (final k in _keys)
        if (k.startsWith(p)) k.substring(p.length),
    ];
  }

  /// يحذف سجلات [uid] في [namespaces] (كلها إن لم تُحدَّد).
  Future<void> clearUser(String uid, {Set<StoreNamespace>? namespaces}) async {
    final targets = namespaces ?? StoreNamespace.values.toSet();
    final keys = [
      for (final k in _keys.toList())
        if (targets.any((ns) => k.startsWith(_nsPrefix(uid, ns)))) k,
    ];
    for (final k in keys) {
      await _remove(k);
    }
  }

  /// يحذف كل سجل منتهي الصلاحية أو تالف، لكل الحسابات. يُستدعى مرة عند
  /// الإقلاع كي لا يكبر التخزين بلا حد.
  Future<int> purgeExpired() async {
    var removed = 0;
    final byName = StoreNamespace.values.asNameMap();
    for (final k in _keys.toList()) {
      if (!k.startsWith('$_prefix.')) continue;
      final parts = k.split('.');
      // ls1 . uid . ns . id (المعرّف قد يحوي نقاطاً).
      final ns = parts.length >= 4 ? byName[parts[2]] : null;
      var drop = ns == null;
      if (!drop) {
        try {
          final json = jsonDecode(_get(k) ?? '') as Map;
          final at = DateTime.fromMillisecondsSinceEpoch(json['at'] as int);
          drop = _clock().difference(at) > ns.ttl;
        } catch (_) {
          drop = true;
        }
      }
      if (drop) {
        await _remove(k);
        removed++;
      }
    }
    return removed;
  }
}

final localStoreProvider = Provider<LocalStore>((ref) {
  SharedPreferences? prefs;
  try {
    prefs = ref.watch(sharedPreferencesProvider);
  } catch (_) {
    prefs = null;
  }
  return LocalStore(prefs);
});
