import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/location/location_service.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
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

  final _mapController = MapController();
  double? _lat;
  double? _lng;
  bool _isLoading = false;
  bool _locating = false;

  bool get _hasLocation => _lat != null && _lng != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.profile.fullName);
    _phoneController = TextEditingController(text: widget.profile.phone);
    _emailController = TextEditingController(text: widget.profile.email);
    _cityController = TextEditingController(text: widget.profile.city);
    _regionController = TextEditingController(text: widget.profile.region);
    _lat = widget.profile.latitude;
    _lng = widget.profile.longitude;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _cityController.dispose();
    _regionController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _useMyLocation() async {
    setState(() => _locating = true);
    final result =
        await ref.read(locationServiceProvider).requestCurrentPosition();
    if (!mounted) return;
    setState(() => _locating = false);
    switch (result) {
      case LocationGranted(:final latitude, :final longitude):
        setState(() {
          _lat = latitude;
          _lng = longitude;
        });
        _mapController.move(LatLng(latitude, longitude), 16);
      case LocationDenied(:final message):
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
    }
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
      latitude: _lat,
      longitude: _lng,
      stationId: widget.profile.stationId,
    );

    try {
      await ref.read(profileRepositoryProvider).save(updatedProfile);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تحديث البيانات بنجاح!')),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('حدث خطأ: $e')),
        );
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
            const Align(
              alignment: Alignment.centerRight,
              child: Text('موقعي على الخريطة',
                  style: TextStyle(
                      fontWeight: FontWeight.bold, color: AppColors.navy)),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _locating ? null : _useMyLocation,
              icon: _locating
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(_hasLocation ? Icons.check_circle : Icons.my_location,
                      size: 18),
              label: Text(
                  _hasLocation ? 'تم تحديد موقعي' : 'استخدم موقعي الحالي'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
                foregroundColor:
                    _hasLocation ? Colors.green.shade700 : AppColors.primary,
                side: BorderSide(
                    color: _hasLocation
                        ? Colors.green.shade600
                        : AppColors.primary),
              ),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                height: 180,
                child: FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter:
                        LatLng(_lat ?? 31.9539, _lng ?? 35.9106),
                    initialZoom: 14,
                    onTap: (_, point) => setState(() {
                      _lat = point.latitude;
                      _lng = point.longitude;
                    }),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://basemaps.cartocdn.com/light_all/{z}/{x}/{y}{r}.png',
                      retinaMode: RetinaMode.isHighDensity(context),
                      userAgentPackageName: 'com.maak.maak',
                    ),
                    if (_hasLocation)
                      MarkerLayer(markers: [
                        Marker(
                          point: LatLng(_lat!, _lng!),
                          width: 44,
                          height: 44,
                          alignment: Alignment.topCenter,
                          child: const Icon(Icons.location_on,
                              color: AppColors.navy, size: 40),
                        ),
                      ]),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _hasLocation
                  ? 'الإحداثيات: ${_lat!.toStringAsFixed(5)}، ${_lng!.toStringAsFixed(5)}'
                  : 'اضغط على الخريطة لتحديد موقعك بدقّة.',
              style: TextStyle(
                  fontSize: 11,
                  color: _hasLocation
                      ? AppColors.textSecondary
                      : Colors.orange.shade800),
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
