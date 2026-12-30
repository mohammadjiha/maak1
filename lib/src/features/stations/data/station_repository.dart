import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/product.dart';
import '../domain/station.dart';

abstract class StationRepository {
  Stream<List<Station>> watchAll();

  /// يتابع محطة واحدة، فتظهر تعديلات صاحبها فوراً على شاشة العميل.
  Stream<Station?> watchOne(String stationId);

  /// منتجات المحطة كما يضبطها صاحبها.
  Stream<List<Product>> watchProducts(String stationId);

  /// هل آخر نسخة وصلت من وثيقة المحطة من كاش الجهاز (بلا اتصال بالخادم)؟
  /// تعرض الشاشة بها تنبيه «غير متصل» بدل أن توحي بأن الأسعار محدّثة.
  Stream<bool> watchStationFromCache(String stationId);

  /// المحطة كما هي على الخادم الآن (لا من الكاش) — للتحقق لحظة إرسال الطلب.
  /// يرمي خطأ إن لم يتوفر اتصال.
  Future<Station?> fetchStation(String stationId);

  /// منتجات المحطة كما هي على الخادم الآن (لا من الكاش).
  Future<List<Product>> fetchProducts(String stationId);

  /// آراء العملاء، الأحدث أولاً (افتراضياً آخر 20).
  Stream<List<Review>> watchReviews(String stationId, {int limit = 20});

  /// كل تقييمات عميل واحد لهذه المحطة (بلا حدّ عدد) — لمعرفة الطلبات التي
  /// قيّمها مهما قدُمت، لا من آخر 20 تقييماً فقط.
  Stream<List<Review>> watchReviewsBy(String stationId, String authorId);

  /// ينشئ منتجاً (id فارغ) أو يحدّثه — لصاحب المحطة.
  Future<void> saveProduct(String stationId, Product product);

  Future<void> deleteProduct(String stationId, String productId);

  /// يحفظ/يحدّث بيانات المحطة التي تظهر للعميل — لصاحب المحطة.
  Future<void> saveStation(Station station);

  /// يسجّل على المحطة أن صاحبها أكّد بريده؛ تقبله القواعد فقط إن كان مؤكداً.
  Future<void> confirmOwnerEmail(String stationId);

  /// يضيف تقييم عميل للمحطة (بعد الطلب/التوصيل).
  Future<void> submitReview(String stationId, Review review);
}

class FirestoreStationRepository implements StationRepository {
  FirestoreStationRepository(this._firestore);

  final FirebaseFirestore _firestore;

  @override
  Stream<List<Station>> watchAll() {
    return _firestore.collection('stations').snapshots().map(
          (snapshot) => snapshot.docs
              .map((doc) => Station.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  @override
  Stream<Station?> watchOne(String stationId) {
    return _firestore.collection('stations').doc(stationId).snapshots().map(
          (doc) => doc.exists ? Station.fromMap(doc.id, doc.data()!) : null,
        );
  }

  @override
  Stream<List<Product>> watchProducts(String stationId) {
    return _firestore
        .collection('stations')
        .doc(stationId)
        .collection('products')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => Product.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  @override
  Stream<bool> watchStationFromCache(String stationId) {
    // نفس هدف مستمع watchOne (الـSDK يدمج المستمعَين على الوثيقة نفسها)،
    // فلا قراءات إضافية؛ نطلب تغييرات البيانات الوصفية لنعرف لحظة الانقطاع
    // والعودة.
    return _firestore
        .collection('stations')
        .doc(stationId)
        .snapshots(includeMetadataChanges: true)
        .map((doc) => doc.metadata.isFromCache)
        .distinct();
  }

  @override
  Future<Station?> fetchStation(String stationId) async {
    final doc = await _firestore
        .collection('stations')
        .doc(stationId)
        .get(const GetOptions(source: Source.server));
    return doc.exists ? Station.fromMap(doc.id, doc.data()!) : null;
  }

  @override
  Future<List<Product>> fetchProducts(String stationId) async {
    final snap = await _products(stationId)
        .get(const GetOptions(source: Source.server));
    return [for (final d in snap.docs) Product.fromMap(d.id, d.data())];
  }

  @override
  Stream<List<Review>> watchReviews(String stationId, {int limit = 20}) {
    return _firestore
        .collection('stations')
        .doc(stationId)
        .collection('reviews')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => Review.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  @override
  Stream<List<Review>> watchReviewsBy(String stationId, String authorId) {
    // فلتر مساواة وحده بلا ترتيب: لا يحتاج فهرساً مركّباً.
    return _firestore
        .collection('stations')
        .doc(stationId)
        .collection('reviews')
        .where('authorId', isEqualTo: authorId)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => Review.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  CollectionReference<Map<String, dynamic>> _products(String stationId) =>
      _firestore.collection('stations').doc(stationId).collection('products');

  @override
  Future<void> saveProduct(String stationId, Product product) async {
    if (product.id.isEmpty) {
      await _products(stationId).add(product.toMap());
    } else {
      await _products(stationId).doc(product.id).set(product.toMap());
    }
  }

  @override
  Future<void> deleteProduct(String stationId, String productId) {
    return _products(stationId).doc(productId).delete();
  }

  @override
  Future<void> saveStation(Station station) {
    // حقول الإشراف والتقييم يملكها الخادم/المشرف وحده: لا يكتبها صاحب
    // المحطة (والقواعد ترفض تغييرها)، فنحذفها كي لا يكتب نسخة قديمة منها.
    final data = station.toMap()
      ..remove('isVerified')
      ..remove('blocked')
      ..remove('rating')
      ..remove('ratingCount');
    // الحد الأقصى غير المضبوط يُحذف من الوثيقة (القواعد تعدّ غيابه «بلا
    // حد»)، فالكتابة بالدمج لا تُبقي حداً قديماً ألغاه صاحب المحطة.
    if (station.maxOrderUnits <= 0) data['maxOrderUnits'] = FieldValue.delete();
    if (station.maxOrderSubtotal <= 0) {
      data['maxOrderSubtotal'] = FieldValue.delete();
    }
    return _firestore
        .collection('stations')
        .doc(station.id)
        .set(data, SetOptions(merge: true));
  }

  @override
  Future<void> confirmOwnerEmail(String stationId) => _firestore
      .collection('stations')
      .doc(stationId)
      .update({'ownerEmailVerified': true});

  @override
  Future<void> submitReview(String stationId, Review review) async {
    // نضيف التقييم فقط؛ متوسط تقييم المحطة يُعاد حسابه من الخادم
    // (Cloud Function) لأن العميل لا يملك صلاحية الكتابة على وثيقة المحطة.
    // معرّف الوثيقة = معرّف الطلب: تقييم واحد لكل طلب (تفرضه القواعد).
    final reviews =
        _firestore.collection('stations').doc(stationId).collection('reviews');
    if (review.orderId.isEmpty) {
      await reviews.add(review.toMap());
    } else {
      await reviews.doc(review.orderId).set(review.toMap());
    }
  }
}

/// محطات قابلة للتعديل في الذاكرة لتشغيل الواجهة بدون Firebase.
class DevStationRepository implements StationRepository {
  @override
  Future<void> confirmOwnerEmail(String stationId) async {}

  final Map<String, Station> _stations = {
    for (final s in demoStations) s.id: s,
  };
  final _stationsController = StreamController<List<Station>>.broadcast();

  final _products = <String, List<Product>>{};
  final _controllers = <String, StreamController<List<Product>>>{};
  final _reviews = <String, List<Review>>{};
  final _reviewControllers = <String, StreamController<List<Review>>>{};

  List<Station> get _allStations => _stations.values.toList();

  List<Review> _reviewsFor(String stationId) => _reviews.putIfAbsent(
        stationId,
        () => stationId == 'naqaa' ? [...demoReviews] : <Review>[],
      );

  StreamController<List<Review>> _reviewControllerFor(String stationId) =>
      _reviewControllers.putIfAbsent(
        stationId,
        () => StreamController<List<Review>>.broadcast(),
      );

  List<Product> _listFor(String stationId) => _products.putIfAbsent(
        stationId,
        () => stationId == 'naqaa' ? [...demoProducts] : <Product>[],
      );

  StreamController<List<Product>> _controllerFor(String stationId) =>
      _controllers.putIfAbsent(
        stationId,
        () => StreamController<List<Product>>.broadcast(),
      );

  void _emit(String stationId) =>
      _controllerFor(stationId).add(List.unmodifiable(_listFor(stationId)));

  @override
  Stream<List<Station>> watchAll() async* {
    yield _allStations;
    yield* _stationsController.stream;
  }

  @override
  Stream<Station?> watchOne(String stationId) async* {
    yield _stations[stationId];
    yield* _stationsController.stream.map((_) => _stations[stationId]);
  }

  @override
  Stream<List<Product>> watchProducts(String stationId) async* {
    yield List.unmodifiable(_listFor(stationId));
    yield* _controllerFor(stationId).stream;
  }

  /// وضع التطوير بلا خادم: البيانات في الذاكرة هي المصدر نفسه، فهي محدّثة
  /// دائماً. الاختبارات تضبط [offline] لمحاكاة الانقطاع.
  bool offline = false;
  final _offlineController = StreamController<bool>.broadcast();

  void setOffline(bool value) {
    offline = value;
    _offlineController.add(value);
  }

  @override
  Stream<bool> watchStationFromCache(String stationId) async* {
    yield offline;
    yield* _offlineController.stream;
  }

  @override
  Future<Station?> fetchStation(String stationId) async {
    if (offline) throw StateError('offline');
    return _stations[stationId];
  }

  @override
  Future<List<Product>> fetchProducts(String stationId) async {
    if (offline) throw StateError('offline');
    return List.unmodifiable(_listFor(stationId));
  }

  @override
  Stream<List<Review>> watchReviews(String stationId, {int limit = 20}) async* {
    List<Review> cut(List<Review> l) => List.unmodifiable(l.take(limit));
    yield cut(_reviewsFor(stationId));
    yield* _reviewControllerFor(stationId).stream.map(cut);
  }

  @override
  Stream<List<Review>> watchReviewsBy(
      String stationId, String authorId) async* {
    List<Review> mine(List<Review> l) =>
        List.unmodifiable(l.where((r) => r.authorId == authorId));
    yield mine(_reviewsFor(stationId));
    yield* _reviewControllerFor(stationId).stream.map(mine);
  }

  @override
  Future<void> submitReview(String stationId, Review review) async {
    final list = _reviewsFor(stationId);
    list.insert(0, Review.fromMap('r${DateTime.now().microsecondsSinceEpoch}',
        review.toMap()));
    _reviewControllerFor(stationId).add(List.unmodifiable(list));

    // إعادة حساب متوسط التقييم محلياً.
    final count = list.length;
    final avg = count == 0
        ? 0.0
        : list.fold<double>(0, (total, r) => total + r.rating) / count;
    final station = _stations[stationId];
    if (station != null) {
      _stations[stationId] =
          station.copyWith(rating: avg, ratingCount: count);
      _stationsController.add(_allStations);
    }
  }

  @override
  Future<void> saveProduct(String stationId, Product product) async {
    final list = _listFor(stationId);
    if (product.id.isEmpty) {
      final id = 'p${DateTime.now().microsecondsSinceEpoch}';
      list.insert(0, Product.fromMap(id, product.toMap()));
    } else {
      final index = list.indexWhere((p) => p.id == product.id);
      if (index == -1) {
        list.insert(0, product);
      } else {
        list[index] = product;
      }
    }
    _emit(stationId);
  }

  @override
  Future<void> deleteProduct(String stationId, String productId) async {
    _listFor(stationId).removeWhere((p) => p.id == productId);
    _emit(stationId);
  }

  @override
  Future<void> saveStation(Station station) async {
    _stations[station.id] = station;
    _stationsController.add(_allStations);
  }
}

const demoProducts = <Product>[
  Product(
    id: 'gallon5',
    name: 'جالون نبع النقاء 5 لتر',
    description: 'مياه معدنية معبّأة بالتناضح العكسي',
    price: 1.5,
    category: ProductCategory.gallon,
    isAvailable: true,
  ),
  Product(
    id: 'carton330',
    name: 'كرتونة مياه 330 مل (40 حبة)',
    description: 'مناسبة للمناسبات والاجتماعات',
    price: 2.5,
    category: ProductCategory.pack,
    isAvailable: true,
  ),
];

final demoReviews = <Review>[
  Review(
    id: 'r1',
    authorName: 'عمر السالم',
    rating: 5,
    comment: 'توصيل سريع جداً والمياه طعمها ولا أطيب. التعامل ممتاز.',
    createdAt: DateTime(2025, 12, 1),
  ),
];

/// بيانات تجريبية في عمّان — تُستخدم في وضع التطوير وفي بذر Firestore.
const demoStations = <Station>[
  Station(
    id: 'naqaa',
    name: 'محطة النقاء النموذجية',
    city: 'عمّان',
    region: 'شمال عمّان',
    latitude: 32.0225,
    longitude: 35.8700,
    rating: 4.9,
    ratingCount: 312,
    deliveryFee: 0,
    minOrderGallons: 5,
    etaMinFrom: 30,
    etaMinTo: 45,
    isOpen: true,
    isVerified: true,
    ownerId: 'dev-user',
  ),
  Station(
    id: 'manzil',
    name: 'مياه المنزل العذبة',
    city: 'عمّان',
    region: 'غرب عمّان',
    latitude: 31.9800,
    longitude: 35.8600,
    rating: 4.5,
    ratingCount: 187,
    deliveryFee: 2.0,
    minOrderGallons: 3,
    etaMinFrom: 40,
    etaMinTo: 50,
    isOpen: true,
    isVerified: false,
  ),
  Station(
    id: 'safa',
    name: 'محطة الصفا للمياه',
    city: 'عمّان',
    region: 'وسط البلد',
    latitude: 31.9515,
    longitude: 35.9239,
    rating: 4.2,
    ratingCount: 96,
    deliveryFee: 1.5,
    minOrderGallons: 4,
    etaMinFrom: 25,
    etaMinTo: 40,
    isOpen: false,
    isVerified: true,
  ),
  Station(
    id: 'yanabee',
    name: 'ينابيع الأردن',
    city: 'عمّان',
    region: 'شرق عمّان',
    latitude: 31.9700,
    longitude: 35.9600,
    rating: 4.6,
    ratingCount: 241,
    deliveryFee: 0,
    minOrderGallons: 6,
    etaMinFrom: 35,
    etaMinTo: 55,
    isOpen: true,
    isVerified: true,
  ),
];
