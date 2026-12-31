import 'package:flutter/foundation.dart';
import '../../../core/data/safe_read.dart';

/// تصنيف المنتج داخل المحطة.
enum ProductCategory {
  gallon('جالونات'),
  bottle('قوارير'),
  pack('عبوات');

  const ProductCategory(this.label);

  final String label;

  static ProductCategory fromId(String? id) {
    return values.firstWhere(
      (category) => category.name == id,
      orElse: () => ProductCategory.gallon,
    );
  }
}

@immutable
class Product {
  const Product({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.category,
    required this.isAvailable,
    this.imageUrl = '',
    this.packageSize = 0,
    this.sizeUnit = 'لتر',
    this.freeShipping = false,
    this.floorDeliveryAvailable = false,
    this.floorDeliveryFee = 0,
    this.published = true,
    this.minQuantity = 1,
    this.maxQuantity = 0,
  });

  final String id;
  final String name;
  final String description;

  /// السعر بالدينار الأردني.
  final double price;
  final ProductCategory category;

  /// متوفر (وليس نافداً).
  final bool isAvailable;
  final String imageUrl;

  /// حجم العبوة ووحدته (لتر / مل).
  final double packageSize;
  final String sizeUnit;

  final bool freeShipping;

  /// متاح للتوصيل للطوابق العليا.
  final bool floorDeliveryAvailable;
  final double floorDeliveryFee;

  /// معروض على المتجر (true) أو محفوظ كمسودة/مخفي (false).
  final bool published;

  /// أقل كمية من هذا المنتج في الطلب الواحد (بوحدة البيع: جالون/كرتونة...).
  /// 1 = بلا حد أدنى خاص.
  final int minQuantity;

  /// أقصى كمية في الطلب الواحد. 0 = بلا حد خاص (يبقى الحد التقني 500).
  final int maxQuantity;

  String get sizeLabel =>
      packageSize <= 0 ? '' : '${trimNum(packageSize)} $sizeUnit';

  /// يزيل الكسور الصفرية: 18.0 ← "18"، 13.2 ← "13.2".
  static String trimNum(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  Product copyWith({
    String? name,
    String? description,
    double? price,
    ProductCategory? category,
    bool? isAvailable,
    String? imageUrl,
    double? packageSize,
    String? sizeUnit,
    bool? freeShipping,
    bool? floorDeliveryAvailable,
    double? floorDeliveryFee,
    bool? published,
    int? minQuantity,
    int? maxQuantity,
  }) {
    return Product(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      price: price ?? this.price,
      category: category ?? this.category,
      isAvailable: isAvailable ?? this.isAvailable,
      imageUrl: imageUrl ?? this.imageUrl,
      packageSize: packageSize ?? this.packageSize,
      sizeUnit: sizeUnit ?? this.sizeUnit,
      freeShipping: freeShipping ?? this.freeShipping,
      floorDeliveryAvailable:
          floorDeliveryAvailable ?? this.floorDeliveryAvailable,
      floorDeliveryFee: floorDeliveryFee ?? this.floorDeliveryFee,
      published: published ?? this.published,
      minQuantity: minQuantity ?? this.minQuantity,
      maxQuantity: maxQuantity ?? this.maxQuantity,
    );
  }

  Map<String, dynamic> toMap() => {
    'name': name,
    'description': description,
    'price': price,
    'category': category.name,
    'isAvailable': isAvailable,
    'imageUrl': imageUrl,
    'packageSize': packageSize,
    'sizeUnit': sizeUnit,
    'freeShipping': freeShipping,
    'floorDeliveryAvailable': floorDeliveryAvailable,
    'floorDeliveryFee': floorDeliveryFee,
    'published': published,
    'minQuantity': minQuantity,
    // بلا حد أقصى خاص لا يُكتب الحقل: القواعد تعدّ غيابه «الحد التقني
    // 500» (أرخص من فرع «صفر = بلا حد» في حد تعبيرات الطلب).
    if (maxQuantity > 0) 'maxQuantity': maxQuantity,
  };

  /// يقرأ وثيقة المنتج بلا أن يرمي: قيمة بنوع غير متوقع تُعامل كغائبة، فلا
  /// تكسر وثيقة واحدة قائمة منتجات المحطة كلها.
  factory Product.fromMap(String id, Map<String, dynamic> map) {
    String str(Object? v, [String fallback = '']) => v is String ? v : fallback;
    bool flag(Object? v, bool fallback) => v is bool ? v : fallback;
    double dbl(Object? v) =>
        v is num && v.isFinite ? v.toDouble() : 0;
    int whole(Object? v, int fallback) =>
        v is num && v.isFinite ? v.toInt() : fallback;
    final category = map['category'];
    return Product(
      id: id,
      name: str(map['name']),
      description: str(map['description']),
      price: dbl(map['price']),
      category: ProductCategory.fromId(category is String ? category : null),
      isAvailable: flag(map['isAvailable'], true),
      imageUrl: str(map['imageUrl']),
      packageSize: dbl(map['packageSize']),
      sizeUnit: str(map['sizeUnit'], 'لتر'),
      freeShipping: flag(map['freeShipping'], false),
      floorDeliveryAvailable: flag(map['floorDeliveryAvailable'], false),
      floorDeliveryFee: dbl(map['floorDeliveryFee']),
      published: flag(map['published'], true),
      minQuantity: whole(map['minQuantity'], 1).clamp(1, 500),
      maxQuantity: whole(map['maxQuantity'], 0).clamp(0, 500),
    );
  }
}

@immutable
class Review {
  const Review({
    required this.id,
    required this.authorName,
    required this.rating,
    required this.comment,
    required this.createdAt,
    this.authorId = '',
    this.orderId = '',
    this.authorPhotoUrl = '',
  });

  final String id;
  final String authorId;
  final String authorName;
  final double rating;
  final String comment;
  final DateTime? createdAt;

  /// معرّف الطلب الموصَّل الذي يثبت أهلية العميل للتقييم.
  final String orderId;

  /// صورة كاتب التقييم وقت كتابته (لتظهر لكل من يقرأ التقييم).
  final String authorPhotoUrl;

  Map<String, dynamic> toMap() => {
    'authorId': authorId,
    'authorName': authorName,
    'rating': rating,
    'comment': comment,
    'orderId': orderId,
    'authorPhotoUrl': authorPhotoUrl,
    'createdAt': (createdAt ?? DateTime.now().toUtc()).toIso8601String(),
  };

  factory Review.fromMap(String id, Map<String, dynamic> map) {
    return Review(
      id: id,
      authorId: readAs<String>(map['authorId']) ?? '',
      authorName: readAs<String>(map['authorName']) ?? '',
      rating: readNum(map['rating'])?.toDouble() ?? 0,
      comment: readAs<String>(map['comment']) ?? '',
      orderId: readAs<String>(map['orderId']) ?? '',
      authorPhotoUrl: readAs<String>(map['authorPhotoUrl']) ?? '',
      createdAt: DateTime.tryParse(readAs<String>(map['createdAt']) ?? ''),
    );
  }
}
