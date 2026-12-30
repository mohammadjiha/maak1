import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// هل يجوز أن يكمل التطبيق بلا Firebase بوضع التطوير (محطات وطلبات وهمية في
/// الذاكرة)؟ في نسخة التطوير فقط. في نسخة الإصدار كان العميل يرى محطات غير
/// حقيقية ويرسل «طلباً» ينجح محلياً ولا يصل أحداً (GHA-06).
bool allowDevModeWithoutFirebase({bool releaseMode = kReleaseMode}) =>
    !releaseMode;

/// شاشة تظهر بدل التطبيق إن تعذّر الاتصال بالخادم عند الإقلاع في نسخة
/// الإصدار: رسالة واضحة وزر لإعادة المحاولة، بلا أي بيانات وهمية.
class StartupFailureApp extends StatelessWidget {
  const StartupFailureApp({required this.onRetry, super.key});

  /// يعيد محاولة التهيئة. true = نجحت (والمستدعي يشغّل التطبيق الحقيقي).
  final Future<bool> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: _StartupFailureScreen(onRetry: onRetry),
    );
  }
}

class _StartupFailureScreen extends StatefulWidget {
  const _StartupFailureScreen({required this.onRetry});

  final Future<bool> Function() onRetry;

  @override
  State<_StartupFailureScreen> createState() => _StartupFailureScreenState();
}

class _StartupFailureScreenState extends State<_StartupFailureScreen> {
  bool _busy = false;
  bool _failedAgain = false;

  Future<void> _retry() async {
    if (_busy) return;
    setState(() => _busy = true);
    var ok = false;
    try {
      ok = await widget.onRetry();
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failedAgain = !ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_rounded, size: 56),
                const SizedBox(height: 16),
                Text(
                  'تعذّر الاتصال بالخادم',
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  _failedAgain
                      ? 'ما زال الاتصال متعذّراً. تأكد من الإنترنت وحاول بعد قليل.'
                      : 'تأكد من اتصالك بالإنترنت ثم أعد المحاولة.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _busy ? null : _retry,
                  icon: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded),
                  label: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
