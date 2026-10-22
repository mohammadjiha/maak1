import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/responsive/responsive.dart';
import '../../../../core/theme/app_colors.dart';
import 'digit_input.dart';

/// ستة مربّعات لإدخال رمز التحقق، مع انتقال تلقائي بين الخانات
/// ودعم لصق الرمز كاملاً.
class OtpInput extends StatefulWidget {
  const OtpInput({
    super.key,
    required this.onCompleted,
    required this.onChanged,
    this.length = 6,
    this.hasError = false,
  });

  final int length;
  final bool hasError;
  final ValueChanged<String> onCompleted;
  final ValueChanged<String> onChanged;

  @override
  State<OtpInput> createState() => OtpInputState();
}

class OtpInputState extends State<OtpInput> {
  late final List<TextEditingController> _controllers = List.generate(
    widget.length,
    (_) => TextEditingController(),
  );
  late final List<FocusNode> _nodes = List.generate(
    widget.length,
    (_) => FocusNode(),
  );

  String get value => _controllers.map((c) => c.text).join();

  /// يمسح كل الخانات ويعيد التركيز للأولى — يُستدعى بعد رمز خاطئ.
  void clear() {
    for (final controller in _controllers) {
      controller.clear();
    }
    widget.onChanged('');
    _nodes.first.requestFocus();
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    for (final node in _nodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _handleChanged(int index, String text) {
    final digits = normalizeDigits(text).replaceAll(RegExp(r'\D'), '');

    if (digits.length > 1) {
      // وصل أكثر من رقم دفعة واحدة (لصق أو قراءة تلقائية للرمز): نوزّعها
      // ابتداءً من هذه الخانة بدل الاكتفاء بأولها.
      _fillFrom(index, digits);
    } else if (digits.isNotEmpty && index < widget.length - 1) {
      _nodes[index + 1].requestFocus();
    }

    widget.onChanged(value);
    if (value.length == widget.length) {
      _nodes[index].unfocus();
      widget.onCompleted(value);
    }
  }

  void _fillFrom(int start, String digits) {
    for (var i = 0; i < digits.length && start + i < widget.length; i++) {
      _controllers[start + i].text = digits[i];
    }
    final next = (start + digits.length).clamp(0, widget.length - 1);
    _nodes[next].requestFocus();
  }

  KeyEventResult _handleKey(int index, KeyEvent event) {
    // Backspace على خانة فارغة يرجّع التركيز للخانة السابقة.
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.backspace &&
        _controllers[index].text.isEmpty &&
        index > 0) {
      _controllers[index - 1].clear();
      _nodes[index - 1].requestFocus();
      widget.onChanged(value);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    // الرمز يُقرأ من اليسار لليمين حتى داخل واجهة عربية.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: List.generate(widget.length, (index) {
          return Flexible(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: _OtpBox(
                controller: _controllers[index],
                focusNode: _nodes[index],
                hasError: widget.hasError,
                onChanged: (text) => _handleChanged(index, text),
                onKeyEvent: (event) => _handleKey(index, event),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _OtpBox extends StatelessWidget {
  const _OtpBox({
    required this.controller,
    required this.focusNode,
    required this.hasError,
    required this.onChanged,
    required this.onKeyEvent,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool hasError;
  final ValueChanged<String> onChanged;
  final KeyEventResult Function(KeyEvent) onKeyEvent;

  @override
  Widget build(BuildContext context) {
    final filled = controller.text.isNotEmpty;
    return AspectRatio(
      aspectRatio: 0.85,
      child: Focus(
        onKeyEvent: (_, event) => onKeyEvent(event),
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          textAlign: TextAlign.center,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          onChanged: onChanged,
          inputFormatters: const [AsciiDigitsFormatter()],
          style: TextStyle(
            fontSize: context.scale(22),
            fontWeight: FontWeight.w700,
            color: hasError ? AppColors.dangerInk : AppColors.navy,
          ),
          cursorColor: AppColors.primary,
          decoration: InputDecoration(
            counterText: '',
            filled: true,
            // الخانة الممتلئة تأخذ لوناً سماوياً فيظهر التقدّم بصرياً.
            fillColor: hasError
                ? AppColors.dangerSoft
                : filled
                    ? AppColors.water50
                    : AppColors.surface,
            contentPadding: EdgeInsets.zero,
            enabledBorder: _border(
              hasError
                  ? AppColors.danger
                  : filled
                      ? AppColors.water200
                      : AppColors.border,
            ),
            focusedBorder: _border(
                hasError ? AppColors.danger : AppColors.primary,
                width: 1.8),
            border: _border(AppColors.border),
          ),
        ),
      ),
    );
  }

  OutlineInputBorder _border(Color color, {double width = 1.2}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: color, width: width),
    );
  }
}
