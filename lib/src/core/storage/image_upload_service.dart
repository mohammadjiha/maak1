import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

/// يختار صورة من الجهاز ويرفعها إلى Firebase Storage ويعيد رابط التحميل.
class ImageUploadService {
  ImageUploadService(this._picker, this._storage);

  final ImagePicker _picker;
  final FirebaseStorage _storage;

  Future<String?> pickAndUpload({
    required String folder,
    ImageSource source = ImageSource.gallery,
  }) async {
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 1400,
      imageQuality: 80,
    );
    if (picked == null) return null;

    final ext = picked.path.contains('.')
        ? picked.path.split('.').last.toLowerCase()
        : 'jpg';
    final contentType = ext == 'png' ? 'image/png' : 'image/jpeg';
    final ref = _storage
        .ref('$folder/${DateTime.now().millisecondsSinceEpoch}.$ext');

    final bytes = await picked.readAsBytes();
    await ref.putData(bytes, SettableMetadata(contentType: contentType));
    return ref.getDownloadURL();
  }
}

final imageUploadServiceProvider = Provider<ImageUploadService>(
  (ref) => ImageUploadService(ImagePicker(), FirebaseStorage.instance),
);
