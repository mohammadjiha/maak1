import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../features/auth/application/auth_providers.dart';
import '../theme/app_colors.dart';
import 'image_upload_service.dart';

/// حقل يعرض صورة ويسمح باختيارها من المعرض/الكاميرا ورفعها إلى Storage.
class ImageUploadField extends ConsumerStatefulWidget {
  const ImageUploadField({
    super.key,
    required this.initialUrl,
    required this.folder,
    required this.onChanged,
    this.height = 150,
    this.circle = false,
    this.placeholder = 'إضافة صورة',
  });

  final String initialUrl;

  /// مجلّد الحفظ في Storage (مثل stations/{uid} أو products/{uid}).
  final String folder;
  final ValueChanged<String> onChanged;
  final double height;
  final bool circle;
  final String placeholder;

  @override
  ConsumerState<ImageUploadField> createState() => _ImageUploadFieldState();
}

class _ImageUploadFieldState extends ConsumerState<ImageUploadField> {
  late String _url = widget.initialUrl;
  bool _uploading = false;

  Future<void> _pick(ImageSource source) async {
    if (!ref.read(firebaseReadyProvider)) {
      _snack('رفع الصور يتطلب اتصال Firebase');
      return;
    }
    setState(() => _uploading = true);
    try {
      final url = await ref
          .read(imageUploadServiceProvider)
          .pickAndUpload(folder: widget.folder, source: source);
      if (!mounted) return;
      if (url != null) {
        setState(() => _url = url);
        widget.onChanged(url);
      }
    } catch (error) {
      if (mounted) _snack('تعذّر رفع الصورة، حاول مجدداً');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _chooseSource() {
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('اختيار من المعرض'),
              onTap: () {
                Navigator.pop(context);
                _pick(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('التقاط صورة'),
              onTap: () {
                Navigator.pop(context);
                _pick(ImageSource.camera);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _snack(String m) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    final radius =
        widget.circle ? widget.height / 2 : 14.0;
    final size = widget.circle
        ? Size(widget.height, widget.height)
        : Size(double.infinity, widget.height);

    return Center(
      child: GestureDetector(
        onTap: _uploading ? null : _chooseSource,
        child: Container(
          width: size.width,
          height: size.height,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: Colors.grey.shade300, width: 1.5),
            image: _url.isNotEmpty
                ? DecorationImage(
                    image: NetworkImage(_url), fit: BoxFit.cover)
                : null,
          ),
          child: _uploading
              ? const Center(child: CircularProgressIndicator())
              : _url.isEmpty
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.photo_camera_outlined,
                            size: 32, color: AppColors.primary),
                        const SizedBox(height: 6),
                        Text(widget.placeholder,
                            style: const TextStyle(
                                color: Colors.grey, fontSize: 11)),
                      ],
                    )
                  : Align(
                      alignment: Alignment.bottomLeft,
                      child: Container(
                        margin: const EdgeInsets.all(8),
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.edit,
                            color: Colors.white, size: 16),
                      ),
                    ),
        ),
      ),
    );
  }
}
