// اختبارات الحذف النهائي للحساب على المحاكي: نفس كود الحذف الذي تشغّله صفحة
// الويب ولوحة المشرف (hosting/account/purge.js) ضد القواعد الحقيقية.
// التشغيل: cd tool/rules_test && npm install && npm run test:deletion
import {initializeTestEnvironment, assertFails, assertSucceeds} from '@firebase/rules-unit-testing';
import firebase from 'firebase/compat/app';
import 'firebase/compat/firestore';
import 'firebase/compat/storage';
import {readFileSync} from 'fs';

const read = (p) => readFileSync(new URL(p, import.meta.url), 'utf8');
globalThis.firebase = firebase;
const coreOf = (text) => text.slice(text.indexOf('// ==== purge-core:start ===='),
  text.indexOf('// ==== purge-core:end ====') + '// ==== purge-core:end ===='.length);
const purgeSrc = read('../../hosting/account/purge.js');
const GhaithPurge = new Function(`${coreOf(purgeSrc)}\nreturn GhaithPurge;`)();

const env = await initializeTestEnvironment({projectId: 'demo-maak-deletion',
  firestore: {rules: read('../../firestore.rules')},
  storage: {rules: read('../../storage.rules')}});
let pass = 0, fail = 0;
const t = async (name, p) => {
  try { await (typeof p === 'function' ? p() : p); pass++; console.log('PASS', name); }
  catch (e) { fail++; console.log('FAIL', name, String(e && e.message).slice(0, 200)); }
};
const ok = (cond, msg) => { if (!cond) throw new Error(msg); };
const TS = firebase.firestore.Timestamp;

const profile = (type, extra = {}) => ({fullName: 'Test Person', accountType: type,
  city: 'a', region: 'b', phone: '0790000000', email: 'x@y.z', ...extra});
const order = (customerId, stationId, status, extra = {}) => ({customerId, stationId, status,
  total: 10, subtotal: 9.5, deliveryFee: 0.5, items: [{productId: 'p1', quantity: 2, price: 4.75}],
  customerName: 'Ahmad Real', addressPhone: '0791111111', addressSummary: 'Street 5',
  addressLandmark: 'near mosque', addressLabel: 'Home', note: 'ring twice',
  location: {lat: 31.9, lng: 35.9}, driverName: 'Driver D', driverPhone: '0792222222',
  driverImageUrl: 'https://x/d.jpg', createdAt: '2026-12-01T10:00:00Z', ...extra});

await env.withSecurityRulesDisabled(async (c) => {
  const db = c.firestore();
  await db.doc('admins/admin').set({});
  await db.doc('users/custA').set(profile('customer'));
  await db.doc('users/custA/addresses/a1').set({label: 'Home', phone: '079'});
  await db.doc('users/custA/alerts/al1').set({kind: 'general', title: 't', body: 'b', at: TS.now(), read: false});
  await db.doc('users/custA/paymentMethods/pm1').set({type: 'cliq', alias: 'AHMAD'});
  await db.doc('users/custB').set(profile('customer'));
  await db.doc('users/custBlocked').set(profile('customer', {blocked: true}));
  await db.doc('users/custC').set(profile('customer'));
  await db.doc('users/custC/alerts/al1').set({kind: 'general', title: 't', body: 'b', at: TS.now(), read: false});
  await db.doc('users/ownA').set(profile('station_owner', {stationId: 'stA'}));
  await db.doc('users/ownB').set(profile('station_owner', {stationId: 'stB'}));
  const st = (owner, extra = {}) => ({ownerId: owner, name: 'Station', isVerified: true, blocked: false,
    isOpen: true, rating: 4, ratingCount: 1, deliveryFee: 0.5, phone: '0793333333',
    address: 'Owner home street', description: 'desc', imageUrl: 'https://x/i.jpg',
    logoUrl: 'https://x/l.jpg', location: {lat: 31, lng: 35}, commissionRate: 0.1, ...extra});
  await db.doc('stations/stA').set(st('ownA'));
  await db.doc('stations/stA/products/p1').set({name: 'P', price: 4.75, isAvailable: true, published: true});
  await db.doc('stations/stA/private/kyc').set({idImageUrl: 'https://x/id.jpg'});
  await db.doc('stations/stA/customerChats/custA').set({lastText: 'hi', customerName: 'Ahmad Real'});
  await db.doc('stations/stA/customerChats/custA/messages/m1').set({senderId: 'custA', text: 'hi'});
  await db.doc('stations/stA/reviews/o1').set({authorId: 'custA', authorName: 'Ahmad Real',
    authorPhotoUrl: 'https://x/a.jpg', rating: 4, comment: 'great', orderId: 'o1'});
  await db.doc('stations/stB').set(st('ownB'));
  await db.doc('orders/o1').set(order('custA', 'stA', 'delivered'));
  await db.doc('orders/o1/messages/m1').set({senderId: 'custA', text: 'where are you'});
  await db.doc('orders/o2').set(order('custA', 'stA', 'cancelled'));
  await db.doc('orders/oB').set(order('custB', 'stB', 'pending'));
  await db.doc('orders/oC').set(order('custC', 'stB', 'delivered'));
  await db.doc('stations/stB/reviews/oC').set({authorId: 'custC', authorName: 'C', rating: 5, comment: 'x', orderId: 'oC'});
  await db.doc('tickets/tk1').set({customerId: 'custA', ownerId: 'ownA', subject: 's'});
  await db.doc('tickets/tk1/messages/r1').set({senderId: 'admin', role: 'support', body: 'hello'});
  await db.doc('wallets/custA').set({balance: 5, pendingBalance: 0});
  await db.doc('walletRequests/wr1').set({uid: 'custA', status: 'approved', type: 'deposit', amount: 5});
  await db.doc('settlements/s1').set({stationId: 'stA', ownerId: 'ownA', amount: 1, collectedAt: TS.now()});
  const s = c.storage();
  for (const path of ['users/custA/avatar/a.jpg', 'stations/ownA/cover.jpg', 'stations/ownA/kyc/id.jpg', 'products/ownA/p.jpg']) {
    await s.ref(path).putString('x', undefined, {contentType: 'image/jpeg'});
  }
});

const as = (uid) => env.authenticatedContext(uid, {email: `${uid}@test.dev`, email_verified: true});
const custA = as('custA'), custB = as('custB'), ownA = as('ownA'), admin = as('admin');
const raw = async (fn) => {
  let out;
  await env.withSecurityRulesDisabled(async (c) => { out = await fn(c.firestore(), c.storage()); });
  return out;
};

// ـــ النسخة في لوحة المشرف مطابقة لنسخة صفحة الويب ـــ
await t('admin.html purge core is identical to hosting/account/purge.js', () =>
  ok(coreOf(read('../../admin.html')) === coreOf(purgeSrc), 'نسختا purge-core مختلفتان'));

// ـــ قبل شاهد الحذف: لا شيء من صلاحيات الحذف ـــ
await t('no redaction without a tombstone', assertFails(custA.firestore().doc('orders/o1').update({
  customerName: '', addressPhone: '', addressSummary: '', addressLandmark: '', addressLabel: '',
  note: '', location: null, driverLocation: null, customerDeleted: true})));
await t('no chat delete without a tombstone', assertFails(custA.firestore().doc('orders/o1/messages/m1').delete()));
await t('no ticket delete without a tombstone', assertFails(custA.firestore().doc('tickets/tk1').delete()));

// ـــ شاهد الحذف ـــ
const tomb = (by) => ({by, accountType: 'customer', requestedAt: firebase.firestore.FieldValue.serverTimestamp()});
await t('blocked account cannot self-delete (admin does it)', assertFails(
  as('custBlocked').firestore().doc('deletedAccounts/custBlocked').set(tomb('self'))));
await t('nobody marks someone else deleted', assertFails(custB.firestore().doc('deletedAccounts/custA').set(tomb('self'))));
await t('user cannot claim an admin deletion', assertFails(custB.firestore().doc('deletedAccounts/custB').set(tomb('admin'))));
await t('tombstone cannot pre-claim authDeleted', assertFails(custB.firestore().doc('deletedAccounts/custB').set({...tomb('self'), authDeleted: true})));

// ـــ طلب مفتوح يمنع الحذف ـــ
await t('open order blocks deletion', async () => {
  try { await GhaithPurge.ensureNoOpenOrders(custB.firestore(), 'custB', null); }
  catch (e) { ok(e instanceof GhaithPurge.Blocked, 'expected Blocked, got ' + e.message); return; }
  throw new Error('not blocked');
});
await t('open station order blocks owner deletion', async () => {
  try { await GhaithPurge.ensureNoOpenOrders(as('ownB').firestore(), 'ownB', 'stB'); }
  catch (e) { ok(e instanceof GhaithPurge.Blocked, e.message); return; }
  throw new Error('not blocked');
});

// ـــ العميل يحذف حسابه ـــ
await t('customer deletes own account end to end', async () => {
  const db = custA.firestore();
  await GhaithPurge.ensureNoOpenOrders(db, 'custA', null);
  await GhaithPurge.markDeleted(db, 'custA', {byAdmin: false, accountType: 'customer', stationId: null});
  await GhaithPurge.purge(db, custA.storage(), 'custA', null);
});
await t('customer data is gone, financial records stay anonymous', () => raw(async (db, s) => {
  ok(!(await db.doc('users/custA').get()).exists, 'profile still exists');
  ok((await db.collection('users/custA/addresses').get()).empty, 'addresses remain');
  ok((await db.collection('users/custA/alerts').get()).empty, 'alerts remain');
  ok((await db.collection('users/custA/paymentMethods').get()).empty, 'payment methods remain');
  const o1 = (await db.doc('orders/o1').get()).data();
  ok(o1.total === 10 && o1.subtotal === 9.5 && o1.items.length === 1 && o1.stationId === 'stA'
    && o1.status === 'delivered' && o1.createdAt, 'financial fields changed');
  ok(o1.customerName === '' && o1.addressPhone === '' && o1.addressSummary === '' && o1.note === ''
    && o1.location === null && o1.customerDeleted === true, 'personal fields remain on order');
  ok((await db.doc('orders/o2').get()).data().customerName === '', 'cancelled order not redacted');
  ok((await db.collection('orders/o1/messages').get()).empty, 'order chat remains');
  ok(!(await db.doc('stations/stA/customerChats/custA').get()).exists, 'station chat remains');
  ok((await db.collection('stations/stA/customerChats/custA/messages').get()).empty, 'station chat messages remain');
  const rv = (await db.doc('stations/stA/reviews/o1').get()).data();
  ok(rv.rating === 4 && rv.authorName === '' && rv.comment === '' && rv.authorPhotoUrl === '', 'review not anonymised');
  ok(!(await db.doc('tickets/tk1').get()).exists, 'ticket remains');
  ok((await db.collection('tickets/tk1/messages').get()).empty, 'ticket replies remain');
  ok((await db.doc('wallets/custA').get()).exists, 'wallet was deleted');
  ok((await db.doc('walletRequests/wr1').get()).exists, 'wallet request was deleted');
  const tb = (await db.doc('deletedAccounts/custA').get()).data();
  ok(tb.by === 'self' && tb.purgedAt, 'tombstone not finished');
  ok(!('fullName' in tb) && !('email' in tb) && !('phone' in tb), 'tombstone holds personal data');
  ok((await s.ref('users/custA/avatar').listAll()).items.length === 0, 'avatar remains');
}));
await t('deleted account cannot create a profile again', assertFails(
  custA.firestore().doc('users/custA').set(profile('customer'))));
await t('tombstone does not let the customer change amounts', assertFails(
  custA.firestore().doc('orders/o1').update({total: 0})));
await t('tombstone cannot be removed', assertFails(custA.firestore().doc('deletedAccounts/custA').delete()));
await t('user cannot flip authDeleted', assertFails(custA.firestore().doc('deletedAccounts/custA').update({authDeleted: true})));
await t('purge is safe to re-run', () => GhaithPurge.purge(custA.firestore(), custA.storage(), 'custA', null));

// ـــ صاحب المحطة يحذف حسابه ـــ
await t('unpaid commission is computed like the admin panel', async () => {
  const debt = await GhaithPurge.unpaidCommission(ownA.firestore(), 'ownA', 'stA');
  ok(Math.abs(debt - 0) < 1e-9, 'debt ' + debt); // 10 × 10% − 1 = 0
});
await t('owner with tombstone cannot touch commission or totals', async () => {
  await ownA.firestore().doc('deletedAccounts/ownA').set({...tomb('self'), accountType: 'station_owner', stationId: 'stA'});
  await assertFails(ownA.firestore().doc('stations/stA').update({commissionRate: 0, deleted: true, isOpen: false}));
  await assertFails(ownA.firestore().doc('orders/o1').update({total: 0, stationDeleted: true}));
});
await t('owner deletes own account end to end', () =>
  GhaithPurge.purge(ownA.firestore(), ownA.storage(), 'ownA', 'stA'));
await t('station stays as a closed, hidden financial record', () => raw(async (db, s) => {
  const stA = (await db.doc('stations/stA').get()).data();
  ok(stA.deleted === true && stA.isOpen === false && stA.ownerId === 'ownA' && stA.name === 'Station'
    && stA.commissionRate === 0.1, 'station shell wrong');
  ok(stA.phone === '' && stA.address === '' && stA.imageUrl === '' && stA.location === null, 'station contact remains');
  ok((await db.collection('stations/stA/products').get()).empty, 'products remain');
  ok(!(await db.doc('stations/stA/private/kyc').get()).exists, 'kyc remains');
  const o1 = (await db.doc('orders/o1').get()).data();
  ok(o1.total === 10 && o1.driverPhone === '' && o1.driverName === '' && o1.stationDeleted === true, 'station order wrong');
  ok((await db.doc('settlements/s1').get()).exists, 'settlement was deleted');
  ok(!(await db.doc('users/ownA').get()).exists, 'owner profile remains');
  for (const p of ['stations/ownA', 'stations/ownA/kyc', 'products/ownA']) {
    ok((await s.ref(p).listAll()).items.length === 0, p + ' files remain');
  }
}));

// ـــ المشرف يحذف حساباً ـــ
await t('admin deletes a customer account', async () => {
  const db = admin.firestore();
  await GhaithPurge.markDeleted(db, 'custC', {byAdmin: true, accountType: 'customer', stationId: null});
  await GhaithPurge.purge(db, admin.storage(), 'custC', null);
  await raw(async (r) => {
    ok(!(await r.doc('users/custC').get()).exists, 'profile remains');
    ok((await r.collection('users/custC/alerts').get()).empty, 'alerts remain');
    ok((await r.doc('orders/oC').get()).data().customerName === '', 'order not redacted');
    ok((await r.doc('stations/stB/reviews/oC').get()).data().authorName === '', 'review not anonymised');
    ok((await r.doc('deletedAccounts/custC').get()).data().by === 'admin', 'tombstone wrong');
  });
});
await t('account deleted by admin cannot come back', assertFails(
  as('custC').firestore().doc('users/custC').set(profile('customer'))));

console.log(`\n${pass} passed, ${fail} failed`);
await env.cleanup();
process.exit(fail ? 1 : 0);
