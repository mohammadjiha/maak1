import 'package:flutter/foundation.dart';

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
  });

  final String id;
  final String name;
  final String description;

  /// السعر بالدينار الأردني.
  final double price;
  final ProductCategory category;
  final bool isAvailable;
  final String imageUrl;

  factory Product.fromMap(String id, Map<String, dynamic> map) {
    return Product(
      id: id,
      name: map['name'] as String? ?? '',
      description: map['description'] as String? ?? '',
      price: (map['price'] as num?)?.toDouble() ?? 0,
      category: ProductCategory.fromId(map['category'] as String?),
      isAvailable: map['isAvailable'] as bool? ?? true,
      imageUrl: map['imageUrl'] as String? ?? '',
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
  });

  final String id;
  final String authorName;
  final double rating;
  final String comment;
  final DateTime? createdAt;

  factory Review.fromMap(String id, Map<String, dynamic> map) {
    return Review(
      id: id,
      authorName: map['authorName'] as String? ?? '',
      rating: (map['rating'] as num?)?.toDouble() ?? 0,
      comment: map['comment'] as String? ?? '',
      createdAt: DateTime.tryParse(map['createdAt'] as String? ?? ''),
    );
  }
}
