// مزامنة صاحب المحطة ← العميل عبر Firestore بجلستين متزامنتين على المحاكي.
//
// الجلسة A: صاحب المحطة يكتب كما يكتب تطبيقه (saveStation = set+merge لكل
// الحقول، saveProduct = set للمنتج كاملاً).
// الجلسة B: عميل مسجّل يستمع لوثيقة المحطة ومنتجاتها (نفس استعلامَي
// watchOne و watchProducts في التطبيق) طوال الاختبار، بلا إعادة قراءة.
// لكل سيناريو: الكتابة تنجح، الحقل الصحيح فقط تغيّر، مستمع العميل استلم
// التغيير، والزمن من الكتابة حتى الاستلام. بعدها: المحطة الأخرى لم تتغيّر،
// والطلب القديم بلقطته كما هو، وحدود الأمان.
//
// التشغيل: cd tool/rules_test && npm install && npm run test:sync
import {initializeTestEnvironment, assertFails, assertSucceeds} from '@firebase/rules-unit-testing';
import {doc, setDoc, updateDoc, getDoc, deleteDoc, collection, onSnapshot,
  serverTimestamp, runTransaction} from 'firebase/firestore';
import {readFileSync} from 'fs';

const env = await initializeTestEnvironment({projectId: 'demo-maak-sync',
  firestore: {rules: readFileSync(process.env.RULES ?? new URL('../../firestore.rules', import.meta.url), 'utf8')}});
let pass = 0, fail = 0;
const results = [];
const t = async (name, p) => {
  try { await p; pass++; console.log('PASS', name); }
  catch (e) { fail++; console.log('FAIL', name, String(e.message).slice(0, 200)); }
};
const profile = (type, extra = {}) => ({fullName: 'Test', accountType: type, city: 'a', region: 'b', ...extra});

// المحطة كما ينشئها التطبيق ويحفظها Station.toMap.
const stationDoc = (owner, extra = {}) => ({
  ownerId: owner, name: 'محطة النقاء', city: 'العاصمة', region: 'زهران', district: 'قصبة عمان',
  address: 'شارع 1', location: {lat: 31.95, lng: 35.91}, rating: 0, ratingCount: 0,
  deliveryFee: 0.5, minOrderGallons: 2, etaMinFrom: 30, etaMinTo: 45, isOpen: true,
  isVerified: true, blocked: false, imageUrl: '', logoUrl: '', description: 'نبذة',
  opensAt: '08:00', closesAt: '22:00', phone: '0790000000', ...extra,
});
// المنتج كما يحفظه Product.toMap.
const productDoc = (extra = {}) => ({
  name: 'جالون 18 لتر', description: 'مياه', price: 1.5, category: 'gallon', isAvailable: true,
  imageUrl: '', packageSize: 18, sizeUnit: 'لتر', freeShipping: false,
  floorDeliveryAvailable: false, floorDeliveryFee: 0, published: true, ...extra,
});

await env.withSecurityRulesDisabled(async c => {
  const db = c.firestore();
  await setDoc(doc(db, 'admins/admin'), {});
  await setDoc(doc(db, 'users/cust'), profile('customer'));
  await setDoc(doc(db, 'users/own1'), profile('station_owner', {stationId: 'st1'}));
  await setDoc(doc(db, 'users/own2'), profile('station_owner', {stationId: 'st2'}));
  await setDoc(doc(db, 'stations/st1'), stationDoc('own1', {commissionRate: 0.05}));
  await setDoc(doc(db, 'stations/st2'), stationDoc('own2', {name: 'محطة أخرى'}));
  await setDoc(doc(db, 'stations/st1/products/g18'), productDoc());
  await setDoc(doc(db, 'stations/st1/products/c330'), productDoc({name: 'كرتونة', price: 2.5, category: 'pack', packageSize: 330, sizeUnit: 'مل'}));
  await setDoc(doc(db, 'stations/st2/products/x'), productDoc({price: 9}));
  // طلب سابق موصَّل بلقطة أسعاره وقت الطلب.
  await setDoc(doc(db, 'orders/old1'), {customerId: 'cust', stationId: 'st1', status: 'delivered',
    items: [{productId: 'g18', name: 'جالون 18 لتر', price: 1.5, quantity: 4}],
    subtotal: 6, deliveryFee: 0.5, total: 6.5});
});

const as = uid => env.authenticatedContext(uid, {email_verified: true}).firestore();
const owner = as('own1'), other = as('own2'), cust = as('cust');

// ───── مستمعات العميل (الجلسة B) ─────
const latest = {station: null, products: new Map(), st2: null, st2Events: 0};
const waiters = [];
const check = () => {
  for (let i = waiters.length - 1; i >= 0; i--) {
    if (waiters[i].pred()) { waiters[i].resolve(performance.now()); waiters.splice(i, 1); }
  }
};
const unsub = [
  onSnapshot(doc(cust, 'stations/st1'), s => { latest.station = s.data(); check(); }, e => console.log('listen st1', e.message)),
  onSnapshot(collection(cust, 'stations/st1/products'), s => {
    latest.products = new Map(s.docs.map(d => [d.id, d.data()])); check();
  }, e => console.log('listen products', e.message)),
  onSnapshot(doc(cust, 'stations/st2'), s => { latest.st2 = s.data(); latest.st2Events++; check(); }, e => console.log('listen st2', e.message)),
];
const until = (pred, ms = 5000) => new Promise((resolve, reject) => {
  if (pred()) return resolve(performance.now());
  const w = {pred, resolve};
  waiters.push(w);
  setTimeout(() => { const i = waiters.indexOf(w); if (i >= 0) { waiters.splice(i, 1); reject(new Error('العميل لم يستلم التغيير خلال 5 ث')); } }, ms);
});
await until(() => latest.station && latest.products.size === 2 && latest.st2);
const st2Before = JSON.stringify(latest.st2);
const st2EventsBefore = latest.st2Events;

// كتابة صاحب المحطة كما في التطبيق: وثيقة المحطة كاملة مع merge.
const saveStation = patch => setDoc(doc(owner, 'stations/st1'),
  {...stripAdmin(latest.station), ...patch}, {merge: true});
const stripAdmin = d => { const {isVerified, blocked, rating, ratingCount, commissionRate, ...rest} = d; return rest; };
const saveProduct = (id, patch) => setDoc(doc(owner, `stations/st1/products/${id}`),
  {...productDoc(), ...(latest.products.get(id) ?? {}), ...patch});

// يقيس سيناريو: الكتابة، ثم انتظار ما يراه العميل.
const scenario = async (no, name, write, seen, fields) => {
  const t0 = performance.now();
  try {
    await write();
    const t1 = await until(seen);
    const ms = Math.round(t1 - t0);
    results.push({no, name, ms, ok: true, fields});
    pass++; console.log(`PASS ${no} ${name} — ${ms} ms`);
  } catch (e) {
    results.push({no, name, ms: null, ok: false, fields});
    fail++; console.log(`FAIL ${no} ${name}`, String(e.message).slice(0, 200));
  }
};

const S = () => latest.station, P = id => latest.products.get(id);
await scenario('01', 'اسم المحطة', () => saveStation({name: 'النقاء الجديدة'}), () => S().name === 'النقاء الجديدة', 'name');
await scenario('02', 'وصف المحطة', () => saveStation({description: 'نبذة جديدة'}), () => S().description === 'نبذة جديدة', 'description');
await scenario('03', 'شعار المحطة', () => saveStation({logoUrl: 'https://x/logo2.png'}), () => S().logoUrl.endsWith('logo2.png'), 'logoUrl');
await scenario('04', 'صورة الغلاف', () => saveStation({imageUrl: 'https://x/cover2.png'}), () => S().imageUrl.endsWith('cover2.png'), 'imageUrl');
await scenario('05', 'ساعة الفتح', () => saveStation({opensAt: '07:30'}), () => S().opensAt === '07:30', 'opensAt');
await scenario('06', 'ساعة الإغلاق', () => saveStation({closesAt: '23:15'}), () => S().closesAt === '23:15', 'closesAt');
await scenario('07', 'إغلاق مؤقت', () => saveStation({isOpen: false}), () => S().isOpen === false, 'isOpen');
await scenario('08', 'إعادة الفتح', () => saveStation({isOpen: true}), () => S().isOpen === true, 'isOpen');
await scenario('09', 'رسوم التوصيل', () => saveStation({deliveryFee: 1.25}), () => S().deliveryFee === 1.25, 'deliveryFee');
await scenario('10', 'تفعيل التوصيل المجاني', () => saveStation({deliveryFee: 0}), () => S().deliveryFee === 0, 'deliveryFee');
await scenario('11', 'إلغاء التوصيل المجاني', () => saveStation({deliveryFee: 0.75}), () => S().deliveryFee === 0.75, 'deliveryFee');
await scenario('12', 'الحد الأدنى للطلب', () => saveStation({minOrderGallons: 6}), () => S().minOrderGallons === 6, 'minOrderGallons');
await scenario('13', 'وقت التوصيل المتوقع', () => saveStation({etaMinFrom: 20, etaMinTo: 35}), () => S().etaMinFrom === 20 && S().etaMinTo === 35, 'etaMinFrom/etaMinTo');
await scenario('14', 'موقع المحطة والعنوان', () => saveStation({location: {lat: 31.99, lng: 35.88}, city: 'إربد', district: 'قصبة إربد', region: 'الحصن', address: 'شارع 2'}),
  () => S().location.lat === 31.99 && S().city === 'إربد' && S().region === 'الحصن' && S().address === 'شارع 2', 'location/city/district/region/address');
await scenario('—', 'رقم هاتف المحطة', () => saveStation({phone: '0781111111'}), () => S().phone === '0781111111', 'phone');
await scenario('16', 'التوصيل للطابق ورسومه', () => saveProduct('g18', {floorDeliveryAvailable: true, floorDeliveryFee: 0.5}),
  () => P('g18').floorDeliveryAvailable === true && P('g18').floorDeliveryFee === 0.5, 'floorDeliveryAvailable/Fee');
await scenario('18', 'إضافة منتج', () => setDoc(doc(owner, 'stations/st1/products/new1'), productDoc({name: 'قارورة', price: 0.4, category: 'bottle'})),
  () => P('new1')?.name === 'قارورة' && latest.products.size === 3, 'product doc');
await scenario('19', 'اسم المنتج', () => saveProduct('g18', {name: 'جالون معدّل'}), () => P('g18').name === 'جالون معدّل', 'name');
await scenario('20', 'وصف المنتج', () => saveProduct('g18', {description: 'وصف جديد'}), () => P('g18').description === 'وصف جديد', 'description');
await scenario('21', 'سعر المنتج', () => saveProduct('g18', {price: 1.75}), () => P('g18').price === 1.75, 'price');
await scenario('22', 'صورة المنتج', () => saveProduct('g18', {imageUrl: 'https://x/p2.png'}), () => P('g18').imageUrl.endsWith('p2.png'), 'imageUrl');
await scenario('23', 'تصنيف المنتج', () => saveProduct('new1', {category: 'pack'}), () => P('new1').category === 'pack', 'category');
await scenario('24', 'حجم المنتج ووحدته', () => saveProduct('c330', {packageSize: 600, sizeUnit: 'مل'}), () => P('c330').packageSize === 600, 'packageSize/sizeUnit');
await scenario('25', 'توفر المنتج', () => saveProduct('c330', {isAvailable: false}), () => P('c330').isAvailable === false, 'isAvailable');
await scenario('—', 'إخفاء المنتج (مسودة)', () => saveProduct('new1', {published: false}), () => P('new1').published === false, 'published');
await scenario('26', 'حذف منتج', () => deleteDoc(doc(owner, 'stations/st1/products/new1')), () => !latest.products.has('new1') && latest.products.size === 2, 'product doc');

// 31/34) عميل لم يكن على الصفحة: قراءة جديدة تعطي آخر قيمة من الخادم.
const fresh = as('cust');
await t('31/34 فتح المحطة لاحقاً يقرأ آخر نسخة من الخادم', (async () => {
  const s = (await getDoc(doc(fresh, 'stations/st1'))).data();
  if (s.name !== 'النقاء الجديدة' || s.minOrderGallons !== 6 || s.deliveryFee !== 0.75) throw new Error(JSON.stringify(s));
})());

// كل الحقول المقصودة فقط تغيّرت: الحقول الإدارية بقيت.
await t('حقول الإدارة لم تتغيّر بتعديلات صاحب المحطة', (async () => {
  if (S().isVerified !== true || S().commissionRate !== 0.05 || S().rating !== 0) throw new Error(JSON.stringify(S()));
})());
await t('المحطة الأخرى لم تتغيّر ولم يصلها أي حدث', (async () => {
  if (JSON.stringify(latest.st2) !== st2Before || latest.st2Events !== st2EventsBefore) throw new Error('st2 changed');
})());
await t('الطلب السابق بلقطة سعره الأصلية (1.50) رغم تغيّر السعر إلى 1.75', (async () => {
  const o = (await getDoc(doc(cust, 'orders/old1'))).data();
  if (o.items[0].price !== 1.5 || o.total !== 6.5) throw new Error(JSON.stringify(o));
})());

// ───── 28-30) طلب بقيم قديمة يرفضه الخادم ─────
const order = (over = {}) => {
  const items = over.items ?? [{productId: 'g18', name: 'جالون', price: 1.75, quantity: 6}];
  const deliveryFee = over.deliveryFee ?? 0.75;
  const subtotal = items.reduce((s, i) => s + i.price * i.quantity, 0);
  const {items: _i, deliveryFee: _d, ...rest} = over;
  return {orderNumber: 'GH-1', customerId: 'cust', customerName: 'C', stationId: 'st1', stationName: 'S',
    items, statusHistory: [{status: 'pending', at: '2026-12-29T10:00:00.000Z'}],
    deliveryFee, subtotal, total: subtotal + deliveryFee, status: 'pending',
    addressLabel: 'home', addressSummary: 'Amman', addressPhone: '0790000000',
    location: {lat: 31.95, lng: 35.91}, discount: 0, note: '', paymentMethod: 'cash',
    createdAt: '2026-12-29T10:00:00.000Z', serverCreatedAt: serverTimestamp(),
    driverName: 'مندوب', driverPhone: '0791111111', driverCarType: 'مركبة', driverRating: 0,
    stationLocation: {lat: 31.95, lng: 35.91}, ...rest};
};
const place = (id, data) => runTransaction(cust, async tx => {
  const ref = doc(cust, `orders/${id}`);
  if ((await tx.get(ref)).exists()) throw new Error('exists');
  tx.set(ref, data);
});
await t('28 طلب بالسعر القديم (1.50) بعد تغييره يُرفض', assertFails(place('n1', order({items: [{productId: 'g18', name: 'جالون', price: 1.5, quantity: 6}]}))));
await t('09 طلب برسوم التوصيل القديمة يُرفض', assertFails(place('n2', order({deliveryFee: 0.5}))));
await t('25 طلب صنف صار غير متوفر يُرفض', assertFails(place('n3', order({items: [{productId: 'c330', name: 'ك', price: 2.5, quantity: 6}]}))));
await t('26 طلب صنف محذوف يُرفض', assertFails(place('n4', order({items: [{productId: 'new1', name: 'ق', price: 0.4, quantity: 6}]}))));
await t('طلب بالقيم الحالية ينجح', assertSucceeds(place('n5', order())));
await saveStation({isOpen: false});
await until(() => S().isOpen === false);
await t('30 طلب لمحطة أُغلقت والسلة مفتوحة يُرفض', assertFails(place('n6', order())));
await saveStation({isOpen: true});

// ───── 35) الأمان ─────
await t('35 صاحب محطة أخرى لا يعدّل منتجات st1', assertFails(updateDoc(doc(other, 'stations/st1/products/g18'), {price: 0.01})));
await t('35 صاحب محطة أخرى لا يضيف منتجاً في st1', assertFails(setDoc(doc(other, 'stations/st1/products/evil'), productDoc())));
await t('35 صاحب محطة أخرى لا يحذف منتجات st1', assertFails(deleteDoc(doc(other, 'stations/st1/products/g18'))));
await t('35 صاحب محطة أخرى لا يعدّل بيانات st1', assertFails(updateDoc(doc(other, 'stations/st1'), {deliveryFee: 9})));
await t('العميل لا يغيّر سعر منتج', assertFails(updateDoc(doc(cust, 'stations/st1/products/g18'), {price: 0.01})));
await t('العميل لا يضيف منتجاً', assertFails(setDoc(doc(cust, 'stations/st1/products/evil'), productDoc())));
await t('العميل لا يغيّر حالة فتح المحطة', assertFails(updateDoc(doc(cust, 'stations/st1'), {isOpen: false})));
await t('العميل لا يغيّر رسوم التوصيل', assertFails(updateDoc(doc(cust, 'stations/st1'), {deliveryFee: 0})));
await t('العميل لا يقرأ مستندات التوثيق الخاصة', assertFails(getDoc(doc(cust, 'stations/st1/private/kyc'))));
await t('صاحب المحطة لا يوثّق محطته', assertFails(updateDoc(doc(owner, 'stations/st1'), {isVerified: false})));
await t('صاحب المحطة لا يغيّر عمولته', assertFails(updateDoc(doc(owner, 'stations/st1'), {commissionRate: 0})));
await t('صاحب المحطة لا يكتب قرار المراجعة', assertFails(updateDoc(doc(owner, 'stations/st1'), {reviewStatus: 'approved'})));
// التحقق الجديد من أنواع ما يكتبه صاحب المحطة.
await t('سعر نصّي يُرفض', assertFails(saveProduct('g18', {price: '1.5'})));
await t('سعر سالب يُرفض', assertFails(saveProduct('g18', {price: -1})));
await t('حقل غير معروف في المنتج يُرفض', assertFails(saveProduct('g18', {costPrice: 0.2})));
await t('تصنيف غير معروف يُرفض', assertFails(saveProduct('g18', {category: 'x'})));
await t('منتج بلا اسم يُرفض', assertFails(saveProduct('g18', {name: ''})));
await t('رسوم طابق سالبة تُرفض', assertFails(saveProduct('g18', {floorDeliveryFee: -0.5})));
await t('رسوم توصيل سالبة تُرفض', assertFails(saveStation({deliveryFee: -1})));
await t('رسوم توصيل نصّية تُرفض', assertFails(saveStation({deliveryFee: '1'})));
await t('حد أدنى كسري يُرفض', assertFails(saveStation({minOrderGallons: 2.5})));
await t('isOpen غير منطقي يُرفض', assertFails(saveStation({isOpen: 'yes'})));
// GHA-01: وثيقة محطة واحدة بنوع خاطئ كانت تكسر قائمة المحطات عند كل العملاء.
await t('GHA-01 خط عرض نصّي في موقع المحطة يُرفض', assertFails(saveStation({location: {lat: 'abc', lng: 35.9}})));
await t('GHA-01 موقع المحطة نص بدل خريطة يُرفض', assertFails(saveStation({location: 'عمّان'})));
await t('GHA-01 خط عرض خارج النطاق يُرفض', assertFails(saveStation({location: {lat: 120, lng: 35.9}})));
await t('GHA-01 مفتاح إضافي داخل الموقع يُرفض', assertFails(saveStation({location: {lat: 31.9, lng: 35.9, x: 1}})));
await t('GHA-01 المحافظة رقم بدل نص يُرفض', assertFails(saveStation({city: 5})));
await t('GHA-01 المنطقة خريطة بدل نص تُرفض', assertFails(saveStation({region: {a: 1}})));
await t('GHA-01 اللواء قائمة بدل نص يُرفض', assertFails(saveStation({district: ['x']})));
await t('GHA-01 العنوان التفصيلي رقم يُرفض', assertFails(saveStation({address: 7})));
await t('GHA-01 عنوان أطول من 300 حرف يُرفض', assertFails(saveStation({address: 'ع'.repeat(301)})));
await t('GHA-01 حقل غير معروف في المحطة يُرفض', assertFails(updateDoc(doc(owner, 'stations/st1'), {featured: true})));
await t('GHA-01 صاحب المحطة لا يكتب علامة الحذف بنفسه', assertFails(updateDoc(doc(owner, 'stations/st1'), {deleted: true})));
await t('GHA-01 موقع صحيح كما يكتبه التطبيق ينجح', assertSucceeds(saveStation({location: {lat: 31.97, lng: 35.9}})));
await t('GHA-01 إنشاء محطة بحقل غير معروف يُرفض', (async () => {
  await env.withSecurityRulesDisabled(c => setDoc(doc(c.firestore(), 'users/own3'), profile('station_owner')));
  await assertFails(setDoc(doc(as('own3'), 'stations/own3'), {ownerId: 'own3', name: 'ج', isVerified: false,
    blocked: false, rating: 0, ratingCount: 0, isOpen: true, sortBoost: 99}));
})());
await t('GHA-01 إنشاء محطة كما ينشئها التطبيق ينجح', assertSucceeds(setDoc(doc(as('own3'), 'stations/own3'), {
  name: 'محطة ج', ownerId: 'own3', city: 'العاصمة', district: 'قصبة عمان', region: 'زهران', address: '',
  location: {lat: 0, lng: 0}, rating: 0, ratingCount: 0, deliveryFee: 0, minOrderGallons: 1,
  etaMinFrom: 30, etaMinTo: 45, isOpen: true, isVerified: false, phone: '0790000000',
  createdAt: new Date().toISOString()})));
await t('منتج صحيح كما يكتبه التطبيق ينجح', assertSucceeds(saveProduct('g18', {price: 2})));
await t('منتجات المحطة الافتراضية عند إنشائها (الحقول الأساسية) تنجح',
  assertSucceeds(setDoc(doc(owner, 'stations/st1/products/def1'), {name: 'جالون مياه 18 لتر', description: 'مياه معدنية معبّأة', price: 1.5, category: 'gallon', isAvailable: true})));
await t('صاحب المحطة يحذف منتجه', assertSucceeds(deleteDoc(doc(owner, 'stations/st1/products/def1'))));
await t('المشرف يعدّل المنتج بلا قيود', assertSucceeds(updateDoc(doc(as('admin'), 'stations/st1/products/g18'), {note: 'x'})));
// محطة أوقفها المشرف: صاحبها لا يعدّل منتجاتها.
await env.withSecurityRulesDisabled(c => updateDoc(doc(c.firestore(), 'stations/st2'), {blocked: true}));
await t('صاحب محطة موقوفة لا يعدّل منتجاتها', assertFails(updateDoc(doc(other, 'stations/st2/products/x'), {price: 1})));

unsub.forEach(u => u());
const lat = results.filter(r => r.ok).map(r => r.ms).sort((a, b) => a - b);
const pct = p => lat[Math.min(lat.length - 1, Math.floor(p * lat.length))];
console.log(`\nزمن المزامنة (كتابة A ← استلام B) على المحاكي المحلي: ${lat.length} سيناريو، ` +
  `الوسيط ${pct(0.5)} ms، p95 ${pct(0.95)} ms، الأقصى ${lat[lat.length - 1]} ms`);
console.log('JSON ' + JSON.stringify(results));
console.log(`\n${pass} passed, ${fail} failed`);
await env.cleanup();
process.exit(fail ? 1 : 0);
