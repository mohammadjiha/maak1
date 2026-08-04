import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/product.dart';
import '../domain/station.dart';

abstract class StationRepository {
  Stream<List<Station>> watchAll();

  /// يتابع محطة واحدة، فتظهر تعديلات صاحبها فوراً على شاشة العميل.
  Stream<Station?> watchOne(String stationId);

  /// منتجات المحطة كما يضبطها صاحبها.
  Stream<List<Product>> watchProducts(String stationId);

  Stream<List<Review>> watchReviews(String stationId);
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
  Stream<List<Review>> watchReviews(String stationId) {
    return _firestore
        .collection('stations')
        .doc(stationId)
        .collection('reviews')
        .orderBy('createdAt', descending: true)
        .limit(20)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => Review.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }
}

/// محطات ثابتة لتشغيل الواجهة بدون Firebase.
class DevStationRepository implements StationRepository {
  @override
  Stream<List<Station>> watchAll() => Stream.value(demoStations);

  @override
  Stream<Station?> watchOne(String stationId) => Stream.value(
        demoStations.where((s) => s.id == stationId).firstOrNull,
      );

  @override
  Stream<List<Product>> watchProducts(String stationId) =>
      Stream.value(demoProducts);

  @override
  Stream<List<Review>> watchReviews(String stationId) =>
      Stream.value(demoReviews);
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
    rating: 4.8,
    ratingCount: 312,
    deliveryFee: 0,
    minOrderGallons: 5,
    etaMinFrom: 30,
    etaMinTo: 45,
    isOpen: true,
    isVerified: true,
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
