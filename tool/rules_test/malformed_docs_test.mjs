// وثيقة واحدة بنوع حقل خاطئ يكتبها عميل كانت تُسقط قائمة كاملة عند المحطة أو
// المشرف. القواعد ترفضها، والتطبيق يتسامح معها (test/malformed_docs_test.dart).
// RULES=<ملف> يشغّل نفس الفحوص على قواعد أخرى (لإثبات الخلل قبل الإصلاح).
// التشغيل: cd tool/rules_test && npm run test:malformed
import {initializeTestEnvironment, assertFails, assertSucceeds} from '@firebase/rules-unit-testing';
import {doc, setDoc, updateDoc, serverTimestamp} from 'firebase/firestore';
import {readFileSync} from 'fs';

const rules = process.env.RULES || new URL('../../firestore.rules', import.meta.url);
const env = await initializeTestEnvironment({projectId: 'demo-maak-malformed',
  firestore: {rules: readFileSync(rules, 'utf8')}});
let pass = 0, fail = 0;
const t = async (name, p) => {
  try { await p; pass++; console.log('PASS', name); }
  catch (e) { fail++; console.log('FAIL', name, String(e.message).slice(0, 200)); }
};
const profile = (type, extra = {}) => ({fullName: 'T', accountType: type, city: 'a', region: 'b', ...extra});
await env.withSecurityRulesDisabled(async c => {
  const db = c.firestore();
  await setDoc(doc(db, 'users/cust'), profile('customer'));
  await setDoc(doc(db, 'users/own'), profile('station_owner', {stationId: 'st'}));
  await setDoc(doc(db, 'stations/st'), {ownerId: 'own', name: 'S', isVerified: true, blocked: false, isOpen: true,
    deliveryFee: 0.5, minOrderGallons: 1, location: {lat: 31.9, lng: 35.9}});
  await setDoc(doc(db, 'stations/st/products/p'), {name: 'P', price: 1, isAvailable: true, published: true});
  for (const id of ['authorName', 'comment', 'authorPhotoUrl', 'createdAt', 'd2']) {
    await setDoc(doc(db, `orders/${id}`), {customerId: 'cust', stationId: 'st', status: 'delivered'});
  }
});
const cust = env.authenticatedContext('cust', {email_verified: true}).firestore();
let n = 0;
const order = (over = {}) => setDoc(doc(cust, `orders/m${n++}`), {
  orderNumber: 'GH-1', customerId: 'cust', customerName: 'A', stationId: 'st', stationName: 'S',
  items: [{productId: 'p', name: 'P', price: 1, quantity: 2}],
  statusHistory: [{status: 'pending', at: '2026-12-29T10:00:00.000Z'}],
  deliveryFee: 0.5, subtotal: 2, total: 2.5, status: 'pending', discount: 0, note: '', paymentMethod: 'cash',
  addressLabel: 'home', addressSummary: 'Amman', addressPhone: '079', addressLandmark: 'x',
  location: {lat: 31.9, lng: 35.9}, createdAt: '2026-12-29T10:00:00.000Z', serverCreatedAt: serverTimestamp(), ...over});
await t('order: valid', assertSucceeds(order()));
for (const f of ['customerName', 'stationName', 'addressLabel', 'addressSummary', 'addressPhone', 'addressLandmark', 'orderNumber']) {
  await t(`order: ${f} as a number is rejected`, assertFails(order({[f]: 7})));
  await t(`order: ${f} as a map is rejected`, assertFails(order({[f]: {a: 1}})));
}
await t('order: oversized address is rejected', assertFails(order({addressSummary: 'x'.repeat(5000)})));
await t('order edit: address as a number is rejected', assertFails(updateDoc(doc(cust, 'orders/m0'), {addressSummary: 5, editedAt: 'e'})));
await t('order edit: valid address', assertSucceeds(updateDoc(doc(cust, 'orders/m0'), {addressSummary: 'Irbid', editedAt: 'e'})));

const review = (id, over = {}) => setDoc(doc(cust, `stations/st/reviews/${id}`), {authorId: 'cust', authorName: 'A',
  rating: 5, comment: 'ok', orderId: id, authorPhotoUrl: '', createdAt: '2026-12-29T10:00:00.000Z', ...over});
for (const f of ['authorName', 'comment', 'authorPhotoUrl', 'createdAt']) {
  await t(`review: ${f} as a number is rejected`, assertFails(review(f, {[f]: 7})));
}
await t('review: valid', assertSucceeds(review('d2')));

const ticket = (over = {}) => setDoc(doc(cust, `tickets/k${n++}`), {number: 'T1', customerId: 'cust', customerName: 'A',
  customerPhone: '079', stationId: '', stationName: '', ownerId: '', department: 'أخرى', subject: 's', body: 'b',
  priority: 'medium', status: 'open', orderId: '', requesterType: 'customer', lastMessage: 'b', lastSenderRole: 'customer',
  customerUnread: false, supportUnread: true, createdAt: serverTimestamp(), lastMessageAt: serverTimestamp(), ...over});
for (const f of ['subject', 'body', 'customerName', 'priority', 'status', 'lastMessage', 'supportUnread']) {
  await t(`ticket: ${f} with a wrong type is rejected`, assertFails(ticket({[f]: 7})));
}
await t('ticket: valid', assertSucceeds(ticket()));
await t('ticket: summary update with a wrong type is rejected', assertFails(updateDoc(doc(cust, `tickets/k${n - 1}`), {lastMessage: 9})));

const chat = (over = {}) => setDoc(doc(cust, 'stations/st/customerChats/cust'), {lastText: 'hi', lastRole: 'customer',
  lastAt: '2026-12-29T10:00:00.000Z', customerName: 'A', ...over});
for (const f of ['customerName', 'lastRole', 'lastAt']) {
  await t(`chat summary: ${f} as a number is rejected`, assertFails(chat({[f]: 7})));
}
await t('chat summary: valid', assertSucceeds(chat()));
const msg = (over = {}) => setDoc(doc(cust, `stations/st/customerChats/cust/messages/g${n++}`), {senderId: 'cust', role: 'customer',
  text: 'hi', createdAt: '2026-12-29T10:00:00.000Z', ...over});
await t('chat message: role as a number is rejected', assertFails(msg({role: 7})));
await t('chat message: createdAt as a number is rejected', assertFails(msg({createdAt: 7})));
await t('chat message: valid', assertSucceeds(msg()));
const report = (over = {}) => setDoc(doc(cust, `reports/r${n++}`), {type: 'station', targetId: 'st', targetName: 'S',
  reason: 'x', reporterId: 'cust', status: 'open', createdAt: serverTimestamp(), ...over});
await t('report: oversized reason is rejected', assertFails(report({reason: 'x'.repeat(5000)})));
await t('report: valid', assertSucceeds(report()));

console.log(`\n${pass} passed, ${fail} failed`);
await env.cleanup();
process.exit(fail ? 1 : 0);
