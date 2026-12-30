// دوال الطلب على المحاكي (Firestore + Functions): لقطة العمولة، وإلغاء طلب
// صاحب المحطة من محطته (GHA-03).
// لقطة العمولة: عند تسليم الطلب تكتب دالة
// snapshotCommission النسبة يومها ومبلغها على الطلب، فلا يغيّر تعديل النسبة
// لاحقاً ديون الماضي (GHA-05)، ويحسب حذف الحساب ولوحة المشرف وتطبيق صاحب
// المحطة نفس الدين من كل الطلبات الموصّلة (GHA-02). والتطبيقات لا تكتب هذه
// الحقول بنفسها.
// التشغيل: cd tool/rules_test && npm ci && npm run test:server
import {initializeTestEnvironment, assertFails, assertSucceeds} from '@firebase/rules-unit-testing';
import {doc, setDoc, updateDoc, getDoc, deleteDoc, arrayUnion} from 'firebase/firestore';
import firebase from 'firebase/compat/app';
import 'firebase/compat/firestore';
import {readFileSync} from 'fs';
import {createRequire} from 'module';

const require = createRequire(import.meta.url);
const commission = require('../../functions/commission.js');

const env = await initializeTestEnvironment({projectId: 'demo-maak',
  firestore: {host: '127.0.0.1', port: 8080,
    rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8')}});
let pass = 0, fail = 0;
const t = async (name, p) => {
  try { await p; pass++; console.log('PASS', name); }
  catch (e) { fail++; console.log('FAIL', name, String(e && e.message).slice(0, 200)); }
};
const ok = (name, cond, extra = '') => {
  if (cond) { pass++; console.log('PASS', name); } else { fail++; console.log('FAIL', name, extra); }
};
const near = (a, b) => Math.abs(a - b) < 1e-6;

// ـــ الدوال الصافية ـــ
ok('نسبة المحطة تُقدَّم على نسبة المنصّة', commission.resolveRate(0.05, 12) === 0.05);
ok('بلا نسبة للمحطة: نسبة المنصّة المئوية', near(commission.resolveRate(undefined, 12), 0.12));
ok('نسبة صفر للمحطة = غير مضبوطة', near(commission.resolveRate(0, 12), 0.12));
ok('بلا أي نسبة: 10%', commission.resolveRate(null, null) === 0.10);
ok('قيم غير صالحة تُتجاهل', commission.resolveRate('0.5', -3) === 0.10 && commission.resolveRate(5, 500) === 0.10);
ok('مبلغ العمولة مقرّب للفلس', commission.snapshotFields(10.5555, 0.1).commissionAmount === 1.056);
ok('لقطة طلب موجودة تُقدَّم على النسبة الحالية',
  commission.orderCommission({total: 100, commissionAmount: 10}, 0.05) === 10);
ok('طلب قديم بلا لقطة: الإجمالي × النسبة الحالية',
  commission.orderCommission({total: 100}, 0.05) === 5);
ok('التجريبي والملغى لا يدخلان', commission.deliveredCommission([
  {status: 'delivered', total: 10, commissionAmount: 1},
  {status: 'delivered', total: 50, isTest: true},
  {status: 'cancelled', total: 70},
  {status: 'delivered', total: 20},
], 0.1) === 3);
ok('لقطة واحدة فقط عند التسليم', commission.needsSnapshot({status: 'arrived'}, {status: 'delivered'})
  && !commission.needsSnapshot({status: 'delivered'}, {status: 'delivered'})
  && !commission.needsSnapshot({status: 'arrived'}, {status: 'delivered', isTest: true})
  && !commission.needsSnapshot({status: 'arrived'}, {status: 'delivered', commissionAmount: 1}));

// ـــ على المحاكي ـــ
const profile = (type, extra = {}) => ({fullName: 'Test', accountType: type, city: 'a', region: 'b', ...extra});
const order = (id, total, extra = {}) => ({customerId: 'cust', stationId: 'stC', stationName: 'C',
  status: 'arrived', items: [{productId: 'p', name: 'جالون', price: total, quantity: 1}],
  subtotal: total, deliveryFee: 0, total, statusHistory: [{status: 'pending'}, {status: 'arrived'}],
  ...extra});
await env.withSecurityRulesDisabled(async c => {
  const db = c.firestore();
  await setDoc(doc(db, 'admins/admin'), {});
  await setDoc(doc(db, 'config/platform'), {commissionRate: 10});
  await setDoc(doc(db, 'users/cust'), profile('customer'));
  await setDoc(doc(db, 'users/ownC'), profile('station_owner', {stationId: 'stC'}));
  await setDoc(doc(db, 'stations/stC'), {ownerId: 'ownC', name: 'C', isVerified: true, blocked: false,
    isOpen: true, rating: 0, ratingCount: 0, commissionRate: 0.10});
  await setDoc(doc(db, 'orders/c1'), order('c1', 100));
  await setDoc(doc(db, 'orders/c2'), order('c2', 40));
  await setDoc(doc(db, 'orders/cTest'), order('cTest', 500, {isTest: true}));
  // طلب سُلّم قبل وجود اللقطة (بيانات قديمة).
  await setDoc(doc(db, 'orders/cOld'), order('cOld', 30, {status: 'delivered'}));
  await setDoc(doc(db, 'settlements/s1'), {ownerId: 'ownC', stationId: 'stC', amount: 5});
});
const as = uid => env.authenticatedContext(uid, {email_verified: true}).firestore();
const cust = as('cust'), owner = as('ownC');
const read = async id => {
  let d;
  await env.withSecurityRulesDisabled(async c => { d = (await getDoc(doc(c.firestore(), `orders/${id}`))).data(); });
  return d;
};
const waitFor = async (id, pred, ms = 15000) => {
  const end = Date.now() + ms;
  while (Date.now() < end) {
    const d = await read(id);
    if (pred(d)) return d;
    await new Promise(r => setTimeout(r, 250));
  }
  return read(id);
};
const deliver = (db, id) => updateDoc(doc(db, `orders/${id}`), {status: 'delivered', deliveredBy: 'customer',
  statusHistory: arrayUnion({status: 'delivered'})});

await t('العميل يؤكد استلام الطلب', assertSucceeds(deliver(cust, 'c1')));
const c1 = await waitFor('c1', d => typeof d.commissionAmount === 'number');
ok('الخادم كتب لقطة العمولة 10% من 100 = 10', c1.commissionAmount === 10 && c1.commissionRate === 0.1
  && c1.commissionBase === 100 && c1.deliveredAt, JSON.stringify(c1));

// المشرف يخفّض النسبة إلى 5% ثم يُسلَّم طلب جديد.
await env.withSecurityRulesDisabled(c => updateDoc(doc(c.firestore(), 'stations/stC'), {commissionRate: 0.05}));
await t('تسليم طلب بعد تغيير النسبة', assertSucceeds(deliver(cust, 'c2')));
const c2 = await waitFor('c2', d => typeof d.commissionAmount === 'number');
ok('الطلب الجديد بالنسبة الجديدة 5% من 40 = 2', c2.commissionAmount === 2 && c2.commissionRate === 0.05, JSON.stringify(c2));
const c1After = await read('c1');
ok('لقطة الطلب الأول لم تتغيّر بتغيير النسبة (10)', c1After.commissionAmount === 10);

await env.withSecurityRulesDisabled(c => updateDoc(doc(c.firestore(), 'orders/cTest'), {status: 'delivered'}));
await new Promise(r => setTimeout(r, 2500));
ok('الطلب التجريبي بلا لقطة عمولة', typeof (await read('cTest')).commissionAmount !== 'number');

// الدين كما يحسبه حذف الحساب (صفحة الويب ولوحة المشرف): 10 + 2 + (30 × 5%) − 5.
// الصلاحيات ليست موضوع هذا الفحص: نقرأ بواجهة compat نفسها بقواعد معطّلة.
globalThis.firebase = firebase;
const GhaithPurge = new Function(
  `${readFileSync(new URL('../../hosting/account/purge.js', import.meta.url), 'utf8')}\nreturn GhaithPurge;`)();
let debt = -1;
await env.withSecurityRulesDisabled(async c => {
  debt = await GhaithPurge.unpaidCommission(c.firestore(), 'ownC', 'stC');
});
ok('دين حذف الحساب = 10 + 2 + 1.5 − 5 = 8.5', near(debt, 8.5), String(debt));

// ـــ التطبيقات لا تكتب حقول العمولة ـــ
await env.withSecurityRulesDisabled(c => setDoc(doc(c.firestore(), 'orders/c3'), order('c3', 20)));
await t('العميل لا يكتب لقطة عمولة مع تأكيد الاستلام', assertFails(updateDoc(doc(cust, 'orders/c3'), {
  status: 'delivered', deliveredBy: 'customer', statusHistory: arrayUnion({status: 'delivered'}),
  commissionAmount: 0, commissionRate: 0})));
await t('صاحب المحطة لا يعدّل لقطة العمولة بعد التسليم', assertFails(updateDoc(doc(owner, 'orders/c1'), {commissionAmount: 0})));
await t('صاحب المحطة لا يكتب deliveredAt', assertFails(updateDoc(doc(owner, 'orders/c1'), {deliveredAt: new Date()})));

// ـــ GHA-03: صاحب المحطة يطلب من محطته ← دالة onNewOrder تلغيه فوراً ـــ
await env.withSecurityRulesDisabled(c => setDoc(doc(c.firestore(), 'orders/self1'),
  {...order('self1', 10), customerId: 'ownC', status: 'pending', statusHistory: [{status: 'pending'}]}));
const self1 = await waitFor('self1', d => d.status === 'cancelled');
ok('GHA-03 طلب صاحب المحطة من محطته أُلغي تلقائياً', self1.status === 'cancelled'
  && self1.cancelledBy === 'system' && self1.selfOrder === true, JSON.stringify(self1));
await env.withSecurityRulesDisabled(c => setDoc(doc(c.firestore(), 'orders/normal1'),
  {...order('normal1', 10), status: 'pending', statusHistory: [{status: 'pending'}]}));
await new Promise(r => setTimeout(r, 2500));
// ـــ موقع محطة أو اسم مزوّر على الطلب (القواعد لا تطابقهما) يصححه الخادم ـــ
await env.withSecurityRulesDisabled(c => updateDoc(doc(c.firestore(), 'stations/stC'), {location: {lat: 31.9, lng: 35.9}}));
await env.withSecurityRulesDisabled(c => setDoc(doc(c.firestore(), 'orders/forged1'),
  {...order('forged1', 10), status: 'pending', statusHistory: [{status: 'pending'}],
    stationName: 'محطة أخرى', stationLocation: {lat: 30, lng: 35}}));
const forged = await waitFor('forged1', d => d.stationName === 'C');
ok('اسم المحطة وموقعها المزوّران صُحّحا من وثيقة المحطة', forged.stationName === 'C'
  && forged.stationLocation.lat === 31.9 && forged.stationLocation.lng === 35.9
  && forged.status === 'pending' && forged.total === 10, JSON.stringify(forged));
ok('طلب عميل عادي لا يُلغى', (await read('normal1')).status === 'pending');

// ـــ GHA-14: إيقاف المندوب أو حذفه يعيد طلباته المفتوحة للمحطة بلا مندوب ـــ
await env.withSecurityRulesDisabled(async c => {
  const db = c.firestore();
  await setDoc(doc(db, 'users/drvX'), {...profile('customer'), driverStationId: 'stC'});
  await setDoc(doc(db, 'stations/stC/drivers/drvX'), {name: 'X', phone: '07', active: true, inviteCode: 'seed'});
  await setDoc(doc(db, 'orders/dOnWay'), {...order('dOnWay', 10), status: 'onTheWay',
    assignedDriverId: 'drvX', assignedDriverName: 'X', driverName: 'X', driverPhone: '07',
    driverLocation: {lat: 31.9, lng: 35.9}, statusHistory: [{status: 'pending'}, {status: 'onTheWay'}]});
  await setDoc(doc(db, 'orders/dReady'), {...order('dReady', 10), status: 'ready', assignedDriverId: 'drvX'});
  await setDoc(doc(db, 'orders/dDone'), {...order('dDone', 10), status: 'delivered', assignedDriverId: 'drvX'});
});
await env.withSecurityRulesDisabled(c => updateDoc(doc(c.firestore(), 'stations/stC/drivers/drvX'), {active: false}));
const onWay = await waitFor('dOnWay', d => d.assignedDriverId === '');
ok('GHA-14 طلب «في الطريق» لمندوب أُوقف عاد «جاهز» بلا مندوب ولا موقع', onWay.status === 'ready'
  && onWay.assignedDriverId === '' && onWay.driverName === '' && !onWay.driverLocation
  && onWay.deliveryIssue === 'أُوقف المندوب', JSON.stringify(onWay));
const ready = await waitFor('dReady', d => d.assignedDriverId === '');
ok('GHA-14 طلب «جاهز» مسند لمندوب أُوقف صار بلا مندوب', ready.status === 'ready' && ready.assignedDriverId === '');
ok('الطلب الموصَّل لا يُمسّ', (await read('dDone')).assignedDriverId === 'drvX');
await env.withSecurityRulesDisabled(c => deleteDoc(doc(c.firestore(), 'stations/stC/drivers/drvX')));
const end = Date.now() + 15000;
let link = 'stC';
while (Date.now() < end && link !== '') {
  await env.withSecurityRulesDisabled(async c => {
    link = (await getDoc(doc(c.firestore(), 'users/drvX'))).data().driverStationId;
  });
  if (link !== '') await new Promise(r => setTimeout(r, 250));
}
ok('GHA-14 حذف المندوب يفكّ ربط ملفه بالمحطة', link === '', link);

console.log(`\n${pass} passed, ${fail} failed`);
await env.cleanup();
process.exit(fail ? 1 : 0);
