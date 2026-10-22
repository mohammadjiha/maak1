import 'package:flutter/services.dart';

/// يحوّل الأرقام العربية-الهندية (٠١٢…) والفارسية (۰۱۲…) إلى أرقام لاتينية.
/// لوحات المفاتيح العربية قد ترسلها، و`digitsOnly` كان يحذفها بصمت فيبدو
/// الحقل كأنه لا يستجيب.
String normalizeDigits(String input) {
  final out = StringBuffer();
  for (final rune in input.runes) {
    if (rune >= 0x0660 && rune <= 0x0669) {
      out.writeCharCode(0x30 + rune - 0x0660);
    } else if (rune >= 0x06F0 && rune <= 0x06F9) {
      out.writeCharCode(0x30 + rune - 0x06F0);
    } else {
      out.writeCharCode(rune);
    }
  }
  return out.toString();
}

/// بديل `FilteringTextInputFormatter.digitsOnly` يقبل الأرقام العربية أيضاً.
class AsciiDigitsFormatter extends TextInputFormatter {
  const AsciiDigitsFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = normalizeDigits(newValue.text).replaceAll(RegExp(r'\D'), '');
    if (digits == newValue.text) return newValue;
    return TextEditingValue(
      text: digits,
      selection: TextSelection.collapsed(offset: digits.length),
    );
  }
}
