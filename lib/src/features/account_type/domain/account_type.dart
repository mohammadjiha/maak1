import 'package:flutter/material.dart';

/// نوع الحساب الذي يختاره المستخدم عند أول استخدام.
enum AccountType {
  customer(
    id: 'customer',
    title: 'عميل',
    description: 'اطلب المياه من المحطات القريبة وتابع التوصيل بكل سهولة.',
    icon: Icons.person_outline,
  ),
  stationOwner(
    id: 'station_owner',
    title: 'صاحب محطة',
    description: 'استقبل الطلبات وأدر منتجاتك ومبيعاتك بكفاءة واحترافية.',
    icon: Icons.storefront_outlined,
  );

  const AccountType({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
  });

  final String id;
  final String title;
  final String description;
  final IconData icon;

  static AccountType? fromId(String? id) {
    if (id == null) return null;
    for (final type in values) {
      if (type.id == id) return type;
    }
    return null;
  }
}
