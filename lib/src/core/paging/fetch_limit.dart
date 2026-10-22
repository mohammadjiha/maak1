import 'package:flutter_riverpod/flutter_riverpod.dart';

/// حجم دفعة الجلب من قاعدة البيانات: 5 عناصر في كل مرة.
const kFetchStep = 5;

/// حدّ الجلب من Firestore لقائمة معيّنة (مفتاحها نص مثل `wallet_tx` أو
/// `reviews_<stationId>`). يبدأ بـ5 ويزيد 5 كلما وصل المستخدم لآخر القائمة.
///
/// المزوّد الذي يراقبه يُعاد بناؤه بحدّ أكبر مع الاحتفاظ بالبيانات السابقة
/// أثناء التحميل، فلا تومض القائمة.
class FetchLimitNotifier extends Notifier<int> {
  FetchLimitNotifier(this.key);

  final String key;

  @override
  int build() => kFetchStep;

  void more() => state += kFetchStep;
}

final fetchLimitProvider =
    NotifierProvider.autoDispose.family<FetchLimitNotifier, int, String>(
  FetchLimitNotifier.new,
);

/// صفحة من قائمة مجلوبة بحدّ: نجلب `limit + 1` لنعرف إن بقي المزيد.
class FetchedPage<T> {
  const FetchedPage(this.all, this.limit);

  final List<T> all;
  final int limit;

  List<T> get items => all.length > limit ? all.sublist(0, limit) : all;
  bool get hasMore => all.length > limit;
}
