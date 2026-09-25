import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_snack.dart';
import '../../addresses/presentation/address_list_screen.dart';
import '../application/profile_providers.dart';
import '../domain/user_profile.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key, required this.profile});

  final UserProfile profile;

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _cityController;
  late final TextEditingController _regionController;

  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.profile.fullName);
    _phoneController = TextEditingController(text: widget.profile.phone);
    _emailController = TextEditingController(text: widget.profile.email);
    _cityController = TextEditingController(text: widget.profile.city);
    _regionController = TextEditingController(text: widget.profile.region);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _cityController.dispose();
    _regionController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _isLoading = true);

    final updatedProfile = UserProfile(
      uid: widget.profile.uid,
      fullName: _nameController.text.trim(),
      email: _emailController.text.trim(),
      phone: _phoneController.text.trim(),
      accountType: widget.profile.accountType,
      city: _cityController.text.trim(),
      district: widget.profile.district,
      region: _regionController.text.trim(),
      // موقع التوصيل يُدار من دفتر العناوين؛ نمرّر القيمة الحالية كما هي.
      latitude: widget.profile.latitude,
      longitude: widget.profile.longitude,
      stationId: widget.profile.stationId,
    );

    try {
      await ref.read(profileRepositoryProvider).save(updatedProfile);
      if (mounted) {
        showAppSnack(context, 'تم تحديث البيانات بنجاح!', type: SnackType.success);
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        showAppSnack(context, 'حدث خطأ: $e', type: SnackType.error);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('تعديل البيانات', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(context.scale(16)),
        child: Column(
          children: [
            _buildTextField(
              controller: _nameController,
              label: 'الاسم الكامل',
              icon: Icons.person_outline,
            ),
            SizedBox(height: context.scale(16)),
            _buildTextField(
              controller: _phoneController,
              label: 'رقم الهاتف',
              icon: Icons.phone_outlined,
              keyboardType: TextInputType.phone,
            ),
            SizedBox(height: context.scale(16)),
            _buildTextField(
              controller: _emailController,
              label: 'البريد الإلكتروني',
              icon: Icons.email_outlined,
              keyboardType: TextInputType.emailAddress,
            ),
            SizedBox(height: context.scale(16)),
            _buildTextField(
              controller: _cityController,
              label: 'المحافظة',
              icon: Icons.location_city_outlined,
            ),
            SizedBox(height: context.scale(16)),
            _buildTextField(
              controller: _regionController,
              label: 'المنطقة',
              icon: Icons.place_outlined,
            ),
            SizedBox(height: context.scale(16)),
            // موقع التوصيل صار يُدار من دفتر العناوين فقط (مصدر واحد).
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: ListTile(
                leading: const Icon(Icons.location_on_outlined,
                    color: AppColors.primary),
                title: const Text('عناوين التوصيل',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text(
                    'أضف أو عدّل مواقع التوصيل من دفتر العناوين',
                    style: TextStyle(fontSize: 12)),
                trailing: const Icon(Icons.chevron_left, color: Colors.grey),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AddressListScreen()),
                ),
              ),
            ),
            SizedBox(height: context.scale(32)),
            SizedBox(
              width: double.infinity,
              height: context.scale(54),
              child: ElevatedButton(
                onPressed: _isLoading ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _isLoading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Text(
                        'حفظ التغييرات',
                        style: TextStyle(
                          fontSize: context.scale(16),
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: AppColors.primary),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary),
        ),
      ),
    );
  }
}
