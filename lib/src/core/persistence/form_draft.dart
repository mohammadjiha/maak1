import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/application/auth_providers.dart';
import '../theme/app_colors.dart';
import 'draft_autosaver.dart';
import 'local_store.dart';

/// بصمة ثابتة لقيم مرجعية (منتج أو محطة كما هي في Firebase لحظة بدء
/// المسودة). إن اختلفت عند الاستعادة فقد تغيّر الأصل أثناء الانقطاع.
String fingerprintOf(Map<String, Object?> values) {
  final sorted = Map.fromEntries(
    values.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
  );
  final text = jsonEncode(sorted, toEncodable: (v) => v.toString());
  // FNV-1a بسيط يكفي لكشف التغيير (ليس للأمان).
  var hash = 0x811c9dc5;
  for (final unit in text.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16);
}

/// مسودة نموذج كامل (منتج، بيانات محطة، عنوان...) قابلة للاستعادة:
///
/// - تُحفظ تلقائياً مع التعديل فقط (نموذج لم يتغيّر عن أصله لا مسودة له).
/// - عند فتح النموذج ووجود مسودة: لا تُطبَّق بصمت، بل يُعرض شريط
///   «لديك مسودة غير محفوظة» مع «استعادة» أو «تجاهل».
/// - إن تغيّر الأصل في Firebase منذ بدء المسودة يُنبَّه المستخدم ليراجع.
/// - لا تُحفظ ولا تُنشر أي قيمة على الخادم من هنا أبداً: الحفظ زر المستخدم.
mixin FormDraftMixin<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  DraftAutosaver? _formDraft;
  Map<String, Object?> _initialValues = const {};
  String _baseFingerprint = '';

  /// مسودة محفوظة لم يقرّر المستخدم بشأنها بعد.
  Map<String, Object?>? pendingDraft;

  /// الأصل تغيّر منذ بدء المسودة المعروضة.
  bool draftConflict = false;
  Object? _pendingBase;

  /// القيم الحالية للنموذج (بلا أي حقل حساس).
  Map<String, Object?> draftValues();

  /// يطبّق قيم مسودة على حقول النموذج.
  void applyDraft(Map<String, Object?> values);

  /// يُستدعى في initState بعد تهيئة الحقول من الأصل.
  void initFormDraft({
    required StoreNamespace namespace,
    required String id,
    Map<String, Object?> base = const {},
    List<TextEditingController> controllers = const [],
  }) {
    _initialValues = draftValues();
    _baseFingerprint = fingerprintOf(base);
    final saver = DraftAutosaver(
      store: ref.read(localStoreProvider),
      uid: ref.read(authRepositoryProvider).currentUserId,
      namespace: namespace,
      id: id,
      collect: _collect,
    );
    _formDraft = saver;
    final saved = saver.load()?.data;
    final values = saved?['values'];
    if (values is Map) {
      pendingDraft = Map<String, Object?>.from(values);
      _pendingBase = saved?['base'];
      draftConflict = _pendingBase != _baseFingerprint;
    }
    for (final c in controllers) {
      c.addListener(saver.schedule);
    }
  }

  Map<String, Object?>? _collect() {
    // لم يقرّر بعد: لا نمسح مسودته ولا نستبدلها بقيم الأصل.
    final pending = pendingDraft;
    if (pending != null) {
      return {'values': pending, 'base': _pendingBase};
    }
    final values = draftValues();
    if (jsonEncode(values) == jsonEncode(_initialValues)) return null;
    return {'values': values, 'base': _baseFingerprint};
  }

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _formDraft?.schedule();
  }

  void restoreFormDraft() {
    final pending = pendingDraft;
    if (pending == null) return;
    setState(() {
      applyDraft(pending);
      pendingDraft = null;
    });
  }

  void dismissFormDraft() {
    setState(() {
      pendingDraft = null;
      draftConflict = false;
    });
    _formDraft?.discard();
    _formDraft?.resume();
  }

  /// بعد حفظ ناجح على الخادم.
  Future<void> clearFormDraft() async => _formDraft?.discard();

  void disposeFormDraft() => _formDraft?.dispose();

  /// شريط الاختيار يُعرض أعلى النموذج ما دامت هناك مسودة معلّقة.
  Widget draftBanner() {
    if (pendingDraft == null) return const SizedBox.shrink();
    return FormDraftBanner(
      conflict: draftConflict,
      onRestore: restoreFormDraft,
      onDiscard: dismissFormDraft,
    );
  }
}

class FormDraftBanner extends StatelessWidget {
  const FormDraftBanner({
    super.key,
    required this.conflict,
    required this.onRestore,
    required this.onDiscard,
  });

  final bool conflict;
  final VoidCallback onRestore;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('form-draft-banner'),
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
      decoration: BoxDecoration(
        color: conflict ? AppColors.dangerSoft : AppColors.water50,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'لديك مسودة غير محفوظة',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            conflict
                ? 'تغيّرت البيانات المحفوظة منذ بدأت هذه المسودة. إن استعدتها '
                      'راجع كل الحقول قبل الحفظ، فالحفظ يستبدل القيم الحالية.'
                : 'أكمل من حيث توقفت. لن يُحفظ أو يُنشر شيء قبل أن تضغط زر '
                      'الحفظ بنفسك.',
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.6,
              color: AppColors.textSecondary,
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: onDiscard,
                child: const Text('تجاهل المسودة'),
              ),
              TextButton(
                key: const ValueKey('restore-form-draft'),
                onPressed: onRestore,
                child: const Text('استعادة المسودة'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
