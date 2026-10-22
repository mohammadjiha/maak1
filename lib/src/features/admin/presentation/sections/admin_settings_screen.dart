import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../application/admin_providers.dart';
import '../../domain/admin_doc.dart';
import '../widgets/admin_ui.dart';

/// إعدادات المنصّة العامة (config/platform) — تنعكس على التطبيق كله.
class AdminSettingsScreen extends ConsumerStatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  ConsumerState<AdminSettingsScreen> createState() =>
      _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends ConsumerState<AdminSettingsScreen> {
  final _rate = TextEditingController();
  final _min = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _cities = TextEditingController();
  bool _loaded = false;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_rate, _min, _phone, _email, _cities]) {
      c.dispose();
    }
    super.dispose();
  }

  void _load(AdminDoc p) {
    _rate.text = p.number('commissionRate', 10).toString();
    _min.text = p.number('minOrderGallons', 1).round().toString();
    _phone.text = p.str('supportPhone');
    _email.text = p.str('supportEmail');
    _cities.text = p.str('cities');
    _loaded = true;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await runAdminAction(
      context,
      () => ref.read(adminRepositoryProvider)!.merge('config/platform', {
        'commissionRate': double.tryParse(_rate.text) ?? 10,
        'minOrderGallons': int.tryParse(_min.text) ?? 1,
        'supportPhone': _phone.text.trim(),
        'supportEmail': _email.text.trim(),
        'cities': _cities.text.trim(),
      }),
      success: 'حُفظت إعدادات المنصّة',
    );
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(adminDocProvider('config/platform'));
    if (!_loaded && !async.isLoading) {
      _load(async.value ?? const AdminDoc('platform', {}));
    }
    final digits = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))];
    final me = FirebaseAuth.instance.currentUser;

    return AdminPage(
      title: 'إعدادات المنصّة',
      bottom: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: ElevatedButton(
          onPressed: _saving || !_loaded ? null : _save,
          child: const Text('حفظ الإعدادات'),
        ),
      ),
      children: [
        AdminPanel(
          title: 'العمولة والطلبات',
          icon: Icons.percent_rounded,
          child: Column(children: [
            TextField(
              controller: _rate,
              keyboardType: TextInputType.number,
              inputFormatters: digits,
              decoration: const InputDecoration(
                labelText: 'نسبة عمولة المنصّة الافتراضية (%)',
                helperText: 'تُطبّق على كل محطة ليس لها نسبة خاصة',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _min,
              keyboardType: TextInputType.number,
              inputFormatters: digits,
              decoration:
                  const InputDecoration(labelText: 'أقل كمية للطلب (قطع)'),
            ),
          ]),
        ),
        AdminPanel(
          title: 'الدعم والتغطية',
          icon: Icons.support_agent_rounded,
          child: Column(children: [
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'هاتف الدعم'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'بريد الدعم'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _cities,
              decoration: const InputDecoration(
                labelText: 'مدن التغطية',
                helperText: 'افصل بينها بفاصلة، مثال: عمّان، الزرقاء، إربد',
              ),
            ),
          ]),
        ),
        AdminPanel(
          title: 'معلومات',
          icon: Icons.info_outline_rounded,
          child: Column(children: [
            AdminInfoRow('حساب المشرف', me?.email ?? '', ltr: true),
            const AdminInfoRow('المشروع', 'maak-app-4f605', ltr: true),
            const AdminInfoRow('الصلاحية', 'مشرف عام — كل الأقسام'),
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'إضافة مشرف جديد تتم من Firebase Console بإنشاء وثيقة في '
                'admins/{uid} — لا يمكن منحها من داخل التطبيق لأسباب أمنية.',
                style: TextStyle(
                    fontSize: 12, height: 1.6, color: AppColors.textSecondary),
              ),
            ),
          ]),
        ),
      ],
    );
  }
}
