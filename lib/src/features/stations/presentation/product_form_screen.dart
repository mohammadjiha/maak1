import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/image_upload_field.dart';
import '../../../core/theme/app_colors.dart';
import '../application/product_admin_providers.dart';
import '../domain/product.dart';

class ProductFormScreen extends ConsumerStatefulWidget {
  const ProductFormScreen({super.key, this.product});

  /// null يعني إضافة منتج جديد.
  final Product? product;

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  late final TextEditingController _name;
  late final TextEditingController _size;
  late final TextEditingController _price;
  late final TextEditingController _description;
  late final TextEditingController _floorFee;

  late ProductCategory _category;
  late String _sizeUnit;
  late bool _isAvailable;
  late bool _freeShipping;
  late bool _floorDelivery;
  late String _imageUrl;

  bool get _isEditing => widget.product != null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _name = TextEditingController(text: p?.name ?? '');
    _size = TextEditingController(
        text: (p == null || p.packageSize == 0)
            ? ''
            : Product.trimNum(p.packageSize));
    _price = TextEditingController(
        text: (p == null || p.price == 0) ? '' : p.price.toStringAsFixed(2));
    _description = TextEditingController(text: p?.description ?? '');
    _floorFee = TextEditingController(
        text: (p == null || p.floorDeliveryFee == 0)
            ? ''
            : Product.trimNum(p.floorDeliveryFee));
    _category = p?.category ?? ProductCategory.gallon;
    _sizeUnit = p?.sizeUnit ?? 'لتر';
    _isAvailable = p?.isAvailable ?? true;
    _freeShipping = p?.freeShipping ?? false;
    _floorDelivery = p?.floorDeliveryAvailable ?? false;
    _imageUrl = p?.imageUrl ?? '';
  }

  @override
  void dispose() {
    _name.dispose();
    _size.dispose();
    _price.dispose();
    _description.dispose();
    _floorFee.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(productAdminProvider).isLoading;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.navy),
        title: Text(_isEditing ? 'تعديل المنتج' : 'إضافة منتج جديد',
            style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: AppColors.navy)),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ImageUploadField(
            initialUrl: _imageUrl,
            folder: 'products',
            placeholder: 'إضافة صورة المنتج',
            onChanged: (url) => _imageUrl = url,
          ),
          const SizedBox(height: 16),
          _label('اسم المنتج'),
          _field(_name, hint: 'مثال: مياه معدنية 500 مل'),
          const SizedBox(height: 14),
          _label('الفئة'),
          _categoryDropdown(),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label('سعر الوحدة'),
                    _field(_price,
                        hint: '0.00', suffix: 'د.أ', number: true),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label('حجم العبوة'),
                    _sizeRow(),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _label('وصف المنتج'),
          _field(_description, hint: 'اكتب تفاصيل المنتج هنا...', lines: 3),
          const SizedBox(height: 16),
          _availabilityToggle(),
          const SizedBox(height: 8),
          _switchTile(
            icon: Icons.local_shipping_outlined,
            label: 'شحن مجاني',
            value: _freeShipping,
            onChanged: (v) => setState(() => _freeShipping = v),
          ),
          _switchTile(
            icon: Icons.stairs_outlined,
            label: 'متاح للتوصيل للطوابق',
            value: _floorDelivery,
            onChanged: (v) => setState(() => _floorDelivery = v),
          ),
          if (_floorDelivery) ...[
            const SizedBox(height: 8),
            _label('رسوم التوصيل للطوابق'),
            _field(_floorFee, hint: '0.00', suffix: 'د.أ', number: true),
            const SizedBox(height: 4),
            const Text(
              'تُحسب عند الإضافة عند باب العمارة وليس عند باب المنزل.',
              style: TextStyle(color: Colors.grey, fontSize: 10),
            ),
          ],
          if (_isEditing) ...[
            const SizedBox(height: 16),
            Center(
              child: TextButton.icon(
                onPressed: busy ? null : _delete,
                icon: Icon(Icons.delete_outline,
                    color: Colors.red.shade400, size: 18),
                label: Text('حذف المنتج',
                    style: TextStyle(color: Colors.red.shade400)),
              ),
            ),
          ],
          const SizedBox(height: 8),
        ],
      ),
      bottomNavigationBar: _bottomBar(busy),
    );
  }

  // ــــــــــ مكوّنات ــــــــــ

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Align(
          alignment: Alignment.centerRight,
          child: Text(text,
              style: const TextStyle(
                  color: AppColors.navy,
                  fontSize: 12,
                  fontWeight: FontWeight.bold)),
        ),
      );

  Widget _field(TextEditingController controller,
      {String? hint, String? suffix, bool number = false, int lines = 1}) {
    return TextField(
      controller: controller,
      textAlign: TextAlign.right,
      maxLines: lines,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      inputFormatters: number
          ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))]
          : null,
      decoration: InputDecoration(
        hintText: hint,
        suffixText: suffix,
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary),
        ),
      ),
    );
  }

  Widget _categoryDropdown() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<ProductCategory>(
          value: _category,
          isExpanded: true,
          items: [
            for (final c in ProductCategory.values)
              DropdownMenuItem(value: c, child: Text(c.label)),
          ],
          onChanged: (v) => setState(() => _category = v ?? _category),
        ),
      ),
    );
  }

  Widget _sizeRow() {
    return Row(
      children: [
        SizedBox(
          width: 78,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _sizeUnit,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(value: 'لتر', child: Text('لتر')),
                  DropdownMenuItem(value: 'مل', child: Text('مل')),
                ],
                onChanged: (v) => setState(() => _sizeUnit = v ?? _sizeUnit),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: _field(_size, hint: '0.00', number: true)),
      ],
    );
  }

  Widget _availabilityToggle() {
    Widget seg(String label, bool value) {
      final selected = _isAvailable == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _isAvailable = value),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: selected ? AppColors.navy : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: selected ? Colors.white : Colors.grey,
                    fontWeight: FontWeight.bold,
                    fontSize: 12)),
          ),
        ),
      );
    }

    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: Row(
            children: [
              SizedBox(width: 70, child: seg('نفد', false)),
              SizedBox(width: 70, child: seg('متوفر', true)),
            ],
          ),
        ),
        const Spacer(),
        const Text('حالة التوفر',
            style: TextStyle(
                color: AppColors.navy,
                fontWeight: FontWeight.bold,
                fontSize: 13)),
      ],
    );
  }

  Widget _switchTile({
    required IconData icon,
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Switch(
              value: value, activeColor: AppColors.primary, onChanged: onChanged),
          const Spacer(),
          Text(label,
              style: const TextStyle(
                  color: AppColors.navy,
                  fontWeight: FontWeight.w600,
                  fontSize: 13)),
          const SizedBox(width: 8),
          Icon(icon, color: AppColors.primary, size: 20),
        ],
      ),
    );
  }

  Widget _bottomBar(bool busy) {
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 50,
            width: double.infinity,
            child: ElevatedButton(
              onPressed: busy ? null : () => _save(publish: true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryDark,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Text('عرض على المتجر',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 15)),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 50,
            width: double.infinity,
            child: OutlinedButton(
              onPressed: busy ? null : () => _save(publish: false),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primaryDark,
                side: const BorderSide(color: AppColors.primaryDark),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('حفظ كمسودة',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }

  // ــــــــــ إجراءات ــــــــــ

  Future<void> _save({required bool publish}) async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      _snack('أدخل اسم المنتج');
      return;
    }
    final price = double.tryParse(_price.text.trim()) ?? 0;
    if (price <= 0) {
      _snack('أدخل سعراً صحيحاً');
      return;
    }

    final product = Product(
      id: widget.product?.id ?? '',
      name: name,
      description: _description.text.trim(),
      price: price,
      category: _category,
      isAvailable: _isAvailable,
      imageUrl: _imageUrl,
      packageSize: double.tryParse(_size.text.trim()) ?? 0,
      sizeUnit: _sizeUnit,
      freeShipping: _freeShipping,
      floorDeliveryAvailable: _floorDelivery,
      floorDeliveryFee: double.tryParse(_floorFee.text.trim()) ?? 0,
      published: publish,
    );

    final ok = await ref.read(productAdminProvider.notifier).save(product);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      _snack(publish ? 'تم نشر المنتج على المتجر' : 'حُفظ المنتج كمسودة');
    } else {
      _snack('تعذّر حفظ المنتج، حاول مجدداً');
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('حذف المنتج؟'),
        content: Text('سيُحذف «${widget.product!.name}» نهائياً.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('تراجع')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('حذف')),
        ],
      ),
    );
    if (!(confirmed ?? false)) return;
    final ok =
        await ref.read(productAdminProvider.notifier).delete(widget.product!.id);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      _snack('تم حذف المنتج');
    } else {
      _snack('تعذّر الحذف، حاول مجدداً');
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
