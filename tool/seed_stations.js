// بذر محطات تجريبية في Firestore.
// تحذير: بيانات تجريبية بلا ownerId. لا تشغّله على مشروع الإنتاج؛ لإزالة ما أنشأه
// راجع tool/ownerless_stations.js.
// التشغيل:  node tool/seed_stations.js
// يعتمد على اعتماد التطبيق الافتراضي (gcloud/firebase CLI).
const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');

initializeApp({ projectId: 'maak-app-4f605' });
const db = getFirestore();

const stations = [
  {
    id: 'naqaa',
    name: 'محطة النقاء النموذجية',
    city: 'عمّان', region: 'شمال عمّان',
    location: { lat: 32.0225, lng: 35.87 },
    rating: 4.8, ratingCount: 312,
    deliveryFee: 0, minOrderGallons: 5,
    etaMinFrom: 30, etaMinTo: 45,
    isOpen: true, isVerified: true,
  },
  {
    id: 'manzil',
    name: 'مياه المنزل العذبة',
    city: 'عمّان', region: 'غرب عمّان',
    location: { lat: 31.98, lng: 35.86 },
    rating: 4.5, ratingCount: 187,
    deliveryFee: 2, minOrderGallons: 3,
    etaMinFrom: 40, etaMinTo: 50,
    isOpen: true, isVerified: false,
  },
  {
    id: 'safa',
    name: 'محطة الصفا للمياه',
    city: 'عمّان', region: 'وسط البلد',
    location: { lat: 31.9515, lng: 35.9239 },
    rating: 4.2, ratingCount: 96,
    deliveryFee: 1.5, minOrderGallons: 4,
    etaMinFrom: 25, etaMinTo: 40,
    isOpen: false, isVerified: true,
  },
  {
    id: 'yanabee',
    name: 'ينابيع الأردن',
    city: 'عمّان', region: 'شرق عمّان',
    location: { lat: 31.97, lng: 35.96 },
    rating: 4.6, ratingCount: 241,
    deliveryFee: 0, minOrderGallons: 6,
    etaMinFrom: 35, etaMinTo: 55,
    isOpen: true, isVerified: true,
  },
];

// منتجات وتقييمات لكل محطة — تختلف من محطة لأخرى.
const catalog = {
  naqaa: {
    hours: ['08:00', '22:00'],
    products: [
      { id: 'g5', name: 'جالون نبع النقاء 5 لتر', description: 'مياه معدنية معبّأة بالتناضح العكسي', price: 1.5, category: 'gallon', isAvailable: true },
      { id: 'g10', name: 'جالون نبع النقاء 10 لتر', description: 'الحجم العائلي', price: 2.25, category: 'gallon', isAvailable: true },
      { id: 'c330', name: 'كرتونة مياه 330 مل (40 حبة)', description: 'مناسبة للمناسبات والاجتماعات', price: 2.5, category: 'pack', isAvailable: true },
      { id: 'b600', name: 'قارورة 600 مل', description: 'للاستخدام اليومي', price: 0.35, category: 'bottle', isAvailable: true },
    ],
    reviews: [
      { id: 'r1', authorName: 'عمر السالم', rating: 5, comment: 'توصيل سريع جداً والمياه طعمها ولا أطيب. التعامل ممتاز والالتزام بالموعد دقيق.', createdAt: '2025-12-01T10:00:00Z' },
      { id: 'r2', authorName: 'ليان قاسم', rating: 4, comment: 'أسعار منافسة، تأخروا عليّ نصف ساعة مرة واحدة فقط.', createdAt: '2025-11-20T14:30:00Z' },
    ],
  },
  manzil: {
    hours: ['09:00', '21:00'],
    products: [
      { id: 'g5', name: 'جالون المنزل 5 لتر', description: 'مياه شرب نقية', price: 1.25, category: 'gallon', isAvailable: true },
      { id: 'g20', name: 'جالون المنزل 20 لتر', description: 'للعائلات والمكاتب', price: 3.0, category: 'gallon', isAvailable: false },
    ],
    reviews: [
      { id: 'r1', authorName: 'خالد النسور', rating: 4.5, comment: 'خدمة جيدة والأسعار معقولة.', createdAt: '2025-12-10T09:00:00Z' },
    ],
  },
  safa: {
    hours: ['07:00', '20:00'],
    products: [
      { id: 'g5', name: 'جالون الصفا 5 لتر', description: 'مياه مفلترة', price: 1.4, category: 'gallon', isAvailable: true },
      { id: 'c500', name: 'كرتونة 500 مل (24 حبة)', description: '', price: 2.0, category: 'pack', isAvailable: true },
    ],
    reviews: [],
  },
  yanabee: {
    hours: ['08:30', '23:00'],
    products: [
      { id: 'g5', name: 'جالون ينابيع 5 لتر', description: 'مياه ينابيع طبيعية', price: 1.6, category: 'gallon', isAvailable: true },
      { id: 'b1000', name: 'قارورة لتر واحد', description: '', price: 0.5, category: 'bottle', isAvailable: true },
      { id: 'c330', name: 'كرتونة 330 مل (40 حبة)', description: '', price: 2.75, category: 'pack', isAvailable: true },
    ],
    reviews: [
      { id: 'r1', authorName: 'سارة أبو زيد', rating: 5, comment: 'أفضل محطة جرّبتها، المياه باردة دائماً.', createdAt: '2025-12-15T18:00:00Z' },
    ],
  },
};

(async () => {
  const batch = db.batch();

  for (const { id, ...data } of stations) {
    const entry = catalog[id];
    if (entry) {
      data.opensAt = entry.hours[0];
      data.closesAt = entry.hours[1];
    }
    batch.set(db.collection('stations').doc(id), data);

    for (const { id: pid, ...product } of entry?.products ?? []) {
      batch.set(db.collection('stations').doc(id).collection('products').doc(pid), product);
    }
    for (const { id: rid, ...review } of entry?.reviews ?? []) {
      batch.set(db.collection('stations').doc(id).collection('reviews').doc(rid), review);
    }
  }

  await batch.commit();
  const products = Object.values(catalog).reduce((n, c) => n + c.products.length, 0);
  const reviews = Object.values(catalog).reduce((n, c) => n + c.reviews.length, 0);
  console.log(`تم رفع ${stations.length} محطات، ${products} منتج، ${reviews} تقييم.`);
  process.exit(0);
})().catch((e) => { console.error(e); process.exit(1); });
