import 'dart:async';

import 'package:flutter/widgets.dart';

import 'local_store.dart';

/// يحفظ مسودة تدريجياً أثناء الكتابة: بعد توقّف قصير عن التعديل، وفوراً
/// عند خروج التطبيق للخلفية. لا يعتمد على نداء إغلاق التطبيق لأن النظام قد
/// يقتل العملية دون أن يستدعيه.
///
/// [collect] يعيد البيانات الحالية للحفظ، أو null إن لم يبقَ ما يستحق
/// الحفظ (عندها تُحذف المسودة).
class DraftAutosaver with WidgetsBindingObserver {
  DraftAutosaver({
    required this.store,
    required this.uid,
    required this.namespace,
    required this.id,
    required this.collect,
    this.version = 1,
    this.debounce = const Duration(milliseconds: 400),
  }) {
    WidgetsBinding.instance.addObserver(this);
  }

  final LocalStore store;
  final String? uid;
  final StoreNamespace namespace;
  final String id;
  final int version;
  final Duration debounce;
  final Map<String, Object?>? Function() collect;

  Timer? _timer;
  bool _disposed = false;

  /// بعد الإرسال أو التجاهل: لا نعيد حفظ ما تخلّص منه المستخدم.
  bool _suspended = false;

  /// السجل المحفوظ إن وُجد (للاستعادة عند الفتح).
  StoredEntry? load() {
    final u = uid;
    if (u == null) return null;
    return store.read(u, namespace, id, version: version);
  }

  /// يُستدعى مع كل تعديل.
  void schedule() {
    if (_disposed || _suspended) return;
    _timer?.cancel();
    _timer = Timer(debounce, flush);
  }

  /// يستأنف الحفظ بعد [discard] (مثلاً بعد فشل إرسال أُعيد نصه للحقل).
  void resume() => _suspended = false;

  Future<void> flush() async {
    _timer?.cancel();
    final u = uid;
    if (u == null || _suspended) return;
    final data = collect();
    if (data == null) {
      await store.remove(u, namespace, id);
    } else {
      await store.write(u, namespace, id, data, version: version);
    }
  }

  /// يحذف المسودة (بعد نجاح الحفظ أو الإرسال، أو «البدء من جديد»).
  Future<void> discard() async {
    _timer?.cancel();
    _suspended = true;
    final u = uid;
    if (u != null) await store.remove(u, namespace, id);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      flush();
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    if (_timer?.isActive ?? false) flush();
    _timer?.cancel();
  }
}

/// مسودة نص واحد (رسالة لم تُرسل): تُعاد للحقل عند فتح الشاشة وتُحفظ مع
/// الكتابة. [clear] بعد الإرسال الناجح.
class TextDraftBinding {
  TextDraftBinding._(this.controller, this._saver);

  factory TextDraftBinding.attach({
    required TextEditingController controller,
    required LocalStore store,
    required String? uid,
    required StoreNamespace namespace,
    required String id,
  }) {
    late final TextDraftBinding binding;
    final saver = DraftAutosaver(
      store: store,
      uid: uid,
      namespace: namespace,
      id: id,
      collect: () {
        final text = controller.text;
        return text.trim().isEmpty ? null : {'text': text};
      },
    );
    binding = TextDraftBinding._(controller, saver);
    final saved = saver.load()?.data['text'];
    if (saved is String && saved.isNotEmpty && controller.text.isEmpty) {
      controller.text = saved;
      binding.restored = true;
    }
    controller.addListener(binding._onChanged);
    return binding;
  }

  final TextEditingController controller;
  final DraftAutosaver _saver;

  /// أُعيد نص محفوظ للحقل عند الفتح.
  bool restored = false;

  void _onChanged() {
    _saver.resume();
    _saver.schedule();
  }

  Future<void> clear() => _saver.discard();

  void dispose() {
    controller.removeListener(_onChanged);
    _saver.dispose();
  }
}
