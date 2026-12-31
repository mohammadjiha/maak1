// اختبارات سلامة الطلبات على المحاكي (تدقيق نظام الطلب كاملاً).
// الطلب يُكتب من التطبيق مباشرة، فالقواعد هي «الخادم»: كل سعر ومجموع
// وانتقال حالة يُرفض إن لم يطابق المحطة ودورة حياة الطلب.
// التشغيل: cd tool/rules_test && npm install && npm run test:orders
import {initializeTestEnvironment, assertFails, assertSucceeds} from '@firebase/rules-unit-testing';
import {doc, setDoc, deleteField, updateDoc, getDoc, getDocs, collection, query, where,
  serverTimestamp, runTransaction, arrayUnion, writeBatch} from 'firebase/firestore';
import {readFileSync} from 'fs';

const env = await initializeTestEnvironment({projectId: 'demo-maak-orders',
  firestore: {rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8')}});
let pass = 0, fail = 0;
const t = async (name, p) => {
  try { await p; pass++; console.log('PASS', name); }
  catch (e) { fail++; console.log('FAIL', name, String(e.message).slice(0, process.env.FULL ? 5000 : 200)); }
};
const profile = (type, extra = {}) => ({fullName: 'Test Person', accountType: type, city: 'a', region: 'b', ...extra});

await env.withSecurityRulesDisabled(async c => {
  const db = c.firestore();
  await setDoc(doc(db, 'admins/admin'), {});
  await setDoc(doc(db, 'users/custA'), profile('customer'));
  await setDoc(doc(db, 'users/custB'), profile('customer'));
  await setDoc(doc(db, 'users/blockedC'), profile('customer', {blocked: true}));
  await setDoc(doc(db, 'users/ownA'), profile('station_owner', {stationId: 'stA'}));
  await setDoc(doc(db, 'users/ownB'), profile('station_owner', {stationId: 'stB'}));
  await setDoc(doc(db, 'users/ownSusp'), profile('station_owner', {stationId: 'stSusp', blocked: true}));
  const st = (owner, extra = {}) => ({ownerId: owner, name: 'S', isVerified: true, blocked: false,
    isOpen: true, rating: 0, ratingCount: 0, deliveryFee: 0.5, minOrderGallons: 2,
    location: {lat: 31.9, lng: 35.9}, ...extra});
  await setDoc(doc(db, 'stations/stA'), st('ownA'));
  await setDoc(doc(db, 'stations/stB'), st('ownB', {deliveryFee: 0}));
  await setDoc(doc(db, 'stations/stClosed'), st('ownB', {isOpen: false}));
  await setDoc(doc(db, 'stations/stSusp'), st('ownSusp'));
  await setDoc(doc(db, 'stations/stSusp/products/s1'), {name: 'P', price: 1, isAvailable: true, published: true});
  const prod = (price, extra = {}) => ({name: 'P', price, isAvailable: true, published: true, ...extra});
  await setDoc(doc(db, 'stations/stA/products/p1'), prod(0.35));
  await setDoc(doc(db, 'stations/stA/products/p2'), prod(2.5, {floorDeliveryAvailable: true, floorDeliveryFee: 0.75}));
  await setDoc(doc(db, 'stations/stA/products/m0f'), prod(1, {floorDeliveryAvailable: true, floorDeliveryFee: 0.25}));
  await setDoc(doc(db, 'stations/stA/products/hidden'), prod(1, {published: false}));
  await setDoc(doc(db, 'stations/stA/products/out'), prod(1, {isAvailable: false}));
  for (let i = 0; i < 9; i++) await setDoc(doc(db, `stations/stA/products/m${i}`), prod(1));
  await setDoc(doc(db, 'stations/stB/products/q1'), prod(1));
  await setDoc(doc(db, 'stations/stClosed/products/c1'), prod(1));
  await setDoc(doc(db, 'users/custA/addresses/home'), {label: 'home', lat: 31.9, lng: 35.9});
});

const as = uid => env.authenticatedContext(uid, {email_verified: true}).firestore();
const custA = as('custA'), custB = as('custB'), ownA = as('ownA'), ownB = as('ownB'),
  admin = as('admin'), blocked = as('blockedC');

// نفس حساب التطبيق (Order.subtotal / Order.total).
const sum = items => items.reduce((s, i) => s + i.price * i.quantity, 0);
const line = (productId, price, quantity) => ({productId, name: 'P', price, quantity});
const SAMPLE = [line('p1', 0.35, 4), line('p2', 2.5, 2)]; // 1.40 + 5.00 كما في لقطة السلة
const order = (over = {}) => {
  const items = over.items ?? SAMPLE;
  const deliveryFee = over.deliveryFee ?? 0.5;
  const subtotal = sum(items);
  return {
    orderNumber: 'GH-1', customerId: 'custA', customerName: 'A', stationId: 'stA', stationName: 'S',
    items, statusHistory: [{status: 'pending', at: '2026-12-29T10:00:00.000Z'}],
    deliveryFee, subtotal, total: subtotal + deliveryFee, status: 'pending',
    addressLabel: 'home', addressSummary: 'Amman', addressPhone: '0790000000', addressLandmark: 'near mosque',
    location: {lat: 31.95, lng: 35.91}, discount: 0, note: '', paymentMethod: 'cash',
    createdAt: '2026-12-29T10:00:00.000Z', serverCreatedAt: serverTimestamp(),
    driverName: 'مندوب S', driverPhone: '0791111111', driverCarType: 'مركبة توصيل', driverRating: 0,
    stationLocation: {lat: 31.9, lng: 35.9},
    ...over,
  };
};
let n = 0;
// رفض حقيقي بالقاعدة، لا بتجاوز حد الألف تعبير (وإلا نجح اختبار الرفض صدفة).
const denied = async p => {
  try { await p; } catch (e) {
    if (String(e.message).includes('maximum of 1000') && !/false for '(create|update)'/.test(String(e.message))) { if (process.env.DBG) console.log('DBG', e.message); throw new Error('rule budget exceeded, not a real denial'); }
    return;
  }
  throw new Error('expected denial');
};
const place = (db, data) => setDoc(doc(db, `orders/t${n++}`), data);
const seed = async (id, data) => env.withSecurityRulesDisabled(c => setDoc(doc(c.firestore(), `orders/${id}`), data));

console.log('— إنشاء الطلب —');
await t('valid order (4×0.35 + 2×2.50 + 0.50 delivery = 6.90)', assertSucceeds(place(custA, order())));
await t('POS on delivery is accepted', assertSucceeds(place(custA, order({paymentMethod: 'pos'}))));
await t('forged total is rejected', assertFails(place(custA, {...order(), total: 0.01})));
await t('forged subtotal is rejected', assertFails(place(custA, {...order(), subtotal: 0.01, total: 0.51})));
await t('forged unit price is rejected (with consistent totals)',
  assertFails(place(custA, order({items: [line('p1', 0.01, 4), line('p2', 2.5, 2)]}))));
await t('zero quantity is rejected', assertFails(place(custA, order({items: [line('p1', 0.35, 0), line('p2', 2.5, 2)]}))));
await t('negative quantity is rejected', assertFails(place(custA, order({items: [line('p1', 0.35, -4), line('p2', 2.5, 8)]}))));
await t('fractional quantity is rejected', assertFails(place(custA, order({items: [line('p1', 0.35, 2.5)]}))));
await t('excessive quantity is rejected', assertFails(place(custA, order({items: [line('p1', 0.35, 5000)]}))));
await t('product of another station is rejected', assertFails(place(custA, order({items: [line('q1', 1, 3)]}))));
await t('unknown product is rejected', assertFails(place(custA, order({items: [line('ghost', 1, 3)]}))));
await t('unpublished product is rejected', assertFails(place(custA, order({items: [line('hidden', 1, 3)]}))));
await t('unavailable product is rejected', assertFails(place(custA, order({items: [line('out', 1, 3)]}))));
await t('empty order is rejected', assertFails(place(custA, order({items: []}))));
await t('wrong delivery fee is rejected', assertFails(place(custA, order({deliveryFee: 0}))));
await t('discount without a promo system is rejected', assertFails(place(custA, {...order(), discount: 1, total: 5.9})));
await t('wallet payment (not live) is rejected', assertFails(place(custA, order({paymentMethod: 'wallet'}))));
await t('online card payment (not live) is rejected', assertFails(place(custA, order({paymentMethod: 'online'}))));
await t('order cannot start cancelled', assertFails(place(custA, order({status: 'cancelled'}))));
await t('order cannot start delivered', assertFails(place(custA, order({status: 'delivered'}))));
await t('order cannot carry cancelledBy/deliveredBy', assertFails(place(custA, order({deliveredBy: 'station'}))));
await t('order cannot be pre-claimed by a delivery device', assertFails(place(custA, order({driverDeviceId: 'x'}))));
await t('order cannot carry a paid flag', assertFails(place(custA, order({paymentStatus: 'paid'}))));
await t('order cannot be placed for another customer', assertFails(place(custB, order())));
await t('order to a manually closed station is rejected',
  assertFails(place(custA, order({stationId: 'stClosed', items: [line('c1', 1, 3)]}))));
await t('order to a station whose owner is suspended is rejected',
  assertFails(place(custA, order({stationId: 'stSusp', items: [line('s1', 1, 3)]}))));
console.log('— التوصيل للطابق (مرة للطلب) —');
const floor = (fee, pid = 'p2', extra = {}) => { const o = order(); return {...o, floorNumber: '3', floorFee: fee, floorFeeProductId: pid, total: o.total + fee, ...extra}; };
await t('floor delivery with the product floor fee is accepted (6.40 + 0.50 + 0.75)', assertSucceeds(place(custA, floor(0.75))));
await t('floor fee lower than the product fee is rejected', assertFails(place(custA, floor(0.1))));
await t('floor fee not added to total is rejected', assertFails(place(custA, {...floor(0.75), total: order().total})));
await t('floor fee from a product without floor delivery is rejected', assertFails(place(custA, floor(0, 'p1'))));
await t('floor fee from another station product is rejected', assertFails(place(custA, floor(1, 'q1'))));
await t('floor number without a floor fee is rejected', assertFails(place(custA, {...order(), floorNumber: '3'})));
await t('floor fee without a floor number is rejected', assertFails((() => { const o = floor(0.75); delete o.floorNumber; return place(custA, o); })()));
const sixF = [line('m0f', 1, 1), ...Array.from({length: 5}, (_, i) => line(`m${i}`, 1, 1))];
await t('6 lines + floor delivery stays within the rule budget', assertSucceeds(place(custA, {...order({items: sixF}), floorNumber: '2', floorFee: 0.25, floorFeeProductId: 'm0f', total: 6.5 + 0.25})));
await t('customer cannot seed a courier location at create', assertFails(place(custA, order({driverLocation: {lat: 31.9, lng: 35.9}}))));
await t('forged station location passes the rules; onNewOrder corrects it (test:server)', assertSucceeds(place(custA, order({stationLocation: {lat: 30, lng: 35}}))));
const noLoc = order(); delete noLoc.location;
await t('order without delivery location is rejected', assertFails(place(custA, noLoc)));
await t('invalid latitude is rejected', assertFails(place(custA, order({location: {lat: 123, lng: 35}}))));
await t('client clock cannot replace server time', assertFails(place(custA, order({serverCreatedAt: new Date(0)}))));
await t('blocked customer cannot order', assertFails(place(blocked, order({customerId: 'blockedC'}))));
const six = Array.from({length: 6}, (_, i) => line(`m${i}`, 1, 1));
const seven = Array.from({length: 7}, (_, i) => line(`m${i}`, 1, 1));
await t('6 different products in one order are accepted (rule budget)', assertSucceeds(place(custA, order({items: six}))));
await t('7 different products in one order are rejected', assertFails(place(custA, order({items: seven}))));
await t('6-line edit stays within the rule budget', assertSucceeds((async () => {
  await place(custA, order({items: six}));
  const id = `t${n - 1}`;
  await updateDoc(doc(custA, `orders/${id}`), {items: six.map(l => ({...l, quantity: 2})), subtotal: 12, total: 12.5, editedAt: 'e'});
})()));
console.log('— سلة لكل محطة —');
await t('order below the station minimum is rejected (1 piece, minimum 2)', assertFails(place(custA, order({items: [line('p1', 0.35, 1)]}))));
await t('5 lines, 5 pieces, station minimum 9: rejected', assertFails((async () => {
  await env.withSecurityRulesDisabled(c => updateDoc(doc(c.firestore(), 'stations/stA'), {minOrderGallons: 9}));
  try { await place(custA, order({items: Array.from({length: 5}, (_, i) => line(`m${i}`, 1, 1))})); }
  finally { await env.withSecurityRulesDisabled(c => updateDoc(doc(c.firestore(), 'stations/stA'), {minOrderGallons: 2})); }
})()));
await t('5 lines + floor, 9 pieces, station minimum 9: accepted (rule budget)', assertSucceeds((async () => {
  await env.withSecurityRulesDisabled(c => updateDoc(doc(c.firestore(), 'stations/stA'), {minOrderGallons: 9}));
  const items = [line('m0f', 1, 5), ...Array.from({length: 4}, (_, i) => line(`m${i}`, 1, 1))];
  try { await place(custA, {...order({items}), floorNumber: '2', floorFee: 0.25, floorFeeProductId: 'm0f', total: 9.5 + 0.25}); }
  finally { await env.withSecurityRulesDisabled(c => updateDoc(doc(c.firestore(), 'stations/stA'), {minOrderGallons: 2})); }
})()));
for (const [lines, withFloor] of [[5, false], [4, true], [3, true]]) {
  await t(`${lines} lines (floor=${withFloor}), 10 pieces, station minimum 9: accepted (rule budget)`, assertSucceeds((async () => {
    await env.withSecurityRulesDisabled(c => updateDoc(doc(c.firestore(), 'stations/stA'), {minOrderGallons: 9}));
    const items = [line('m0f', 1, 10 - lines), ...Array.from({length: lines - 1}, (_, i) => line(`m${i}`, 1, 1))];
    const o = order({items});
    try { await place(custA, withFloor ? {...o, floorNumber: '2', floorFee: 0.25, floorFeeProductId: 'm0f', total: o.total + 0.25} : o); }
    finally { await env.withSecurityRulesDisabled(c => updateDoc(doc(c.firestore(), 'stations/stA'), {minOrderGallons: 2})); }
  })()));
}
await t('6 lines × 1 piece at a station with minimum 9 is rejected (gap closed)', denied((async () => {
  await env.withSecurityRulesDisabled(c => updateDoc(doc(c.firestore(), 'stations/stA'), {minOrderGallons: 9}));
  try { await place(custA, order({items: six})); }
  finally { await env.withSecurityRulesDisabled(c => updateDoc(doc(c.firestore(), 'stations/stA'), {minOrderGallons: 2})); }
})()));
await t('order at the station minimum is accepted', assertSucceeds(place(custA, order({items: [line('p1', 0.35, 2)]}))));
await t('6 lines + floor + minimum check stays within the rule budget', assertSucceeds(place(custA, {...order({items: sixF}), floorNumber: '2', floorFee: 0.25, floorFeeProductId: 'm0f', total: 6.5 + 0.25})));
await t('mixed-station order (stA product + stB product) is rejected', assertFails(place(custA, order({items: [line('p1', 0.35, 4), line('q1', 1, 3)]}))));
await t('stB product priced right but sent as stA order is rejected', assertFails(place(custA, order({items: [line('q1', 1, 3)]}))));
await t('another station\'s delivery fee (stB free) on a stA order is rejected', assertFails(place(custA, order({deliveryFee: 0, total: 6.40}))));
await t('stB order with its own free delivery is accepted', assertSucceeds(place(custA, order({stationId: 'stB', items: [line('q1', 1, 3)], deliveryFee: 0, total: 3}))));
await t('manipulated line price is rejected', assertFails(place(custA, order({items: [line('p1', 0.01, 4), line('p2', 2.5, 2)]}))));
await t('zero / fractional quantity is rejected', assertFails(place(custA, order({items: [line('p1', 0.35, 2.5), line('p2', 2.5, 2)]}))));
await t('customer B cannot create an order for customer A', assertFails(place(custB, order())));
await t('admin test order still allowed', assertSucceeds(place(admin, {customerId: 'admin', stationId: 'stA', status: 'onTheWay', isTest: true, items: []})));

console.log('— إعادة الإرسال (idempotency) —');
const idem = async () => runTransaction(custA, async tx => {
  const ref = doc(custA, 'orders/idem-1');
  if ((await tx.get(ref)).exists()) return false;
  tx.set(ref, order());
  return true;
});
await t('first submission creates the order', assertSucceeds(idem().then(v => { if (!v) throw new Error('not created'); })));
await t('retry with the same id does not create a second order', assertSucceeds(idem().then(v => { if (v) throw new Error('duplicate'); })));
await t('blind overwrite of an existing order is rejected', assertFails(setDoc(doc(custA, 'orders/idem-1'), order())));

console.log('— تغيّر السعر أثناء فتح السلة —');
await env.withSecurityRulesDisabled(c => updateDoc(doc(c.firestore(), 'stations/stA/products/p2'), {price: 3}));
await t('order at the old price is rejected after a price change', assertFails(place(custA, order())));
await t('order at the new price is accepted', assertSucceeds(place(custA, order({items: [line('p1', 0.35, 4), line('p2', 3, 2)]}))));
await env.withSecurityRulesDisabled(c => updateDoc(doc(c.firestore(), 'stations/stA/products/p2'), {price: 2.5}));

console.log('— دورة الحياة: صاحب المحطة —');
const base = order({serverCreatedAt: new Date()});
await seed('L1', base);
const step = (db, id, status, extra = {}) => updateDoc(doc(db, `orders/${id}`),
  {status, statusUpdatedAt: 'x', statusHistory: arrayUnion({status, at: `${status}-${Math.random()}`}), ...extra});
await t('other station cannot read the order', assertFails(getDoc(doc(ownB, 'orders/L1'))));
await t('other station cannot accept the order', assertFails(step(ownB, 'L1', 'preparing')));
await t('owner cannot jump pending → delivered', assertFails(step(ownA, 'L1', 'delivered', {deliveredBy: 'station'})));
await t('owner cannot jump pending → onTheWay', assertFails(step(ownA, 'L1', 'onTheWay')));
await t('owner accepts (pending → preparing)', assertSucceeds(step(ownA, 'L1', 'preparing')));
await t('owner cannot move back to pending', assertFails(step(ownA, 'L1', 'pending')));
await t('owner cannot change the delivery address', assertFails(updateDoc(doc(ownA, 'orders/L1'), {addressSummary: 'elsewhere'})));
await t('owner cannot change payment method', assertFails(updateDoc(doc(ownA, 'orders/L1'), {paymentMethod: 'wallet'})));
await t('owner cannot change the total', assertFails(updateDoc(doc(ownA, 'orders/L1'), {total: 100})));
await t('owner cannot mark the order paid', assertFails(updateDoc(doc(ownA, 'orders/L1'), {paymentStatus: 'paid'})));
await t('owner cannot erase status history', assertFails(updateDoc(doc(ownA, 'orders/L1'), {statusHistory: []})));
await t('owner marks ready', assertSucceeds(step(ownA, 'L1', 'ready')));
await t('owner dispatches (ready → onTheWay)', assertSucceeds(step(ownA, 'L1', 'onTheWay')));
await t('owner streams courier location', assertSucceeds(updateDoc(doc(ownA, 'orders/L1'),
  {driverLocation: {lat: 31.91, lng: 35.92}, driverLocationAt: serverTimestamp(), driverDeviceAt: serverTimestamp()})));
await t('customer cannot fake courier location', assertFails(updateDoc(doc(custA, 'orders/L1'), {driverLocation: {lat: 0, lng: 0}})));
await t('customer cannot mark onTheWay order delivered', assertFails(step(custA, 'L1', 'delivered', {deliveredBy: 'customer'})));
await t('owner marks arrived', assertSucceeds(step(ownA, 'L1', 'arrived')));
await t('customer cannot confirm and change total', assertFails(step(custA, 'L1', 'delivered', {deliveredBy: 'customer', total: 1})));
await t('customer confirms receipt (arrived → delivered)', assertSucceeds(step(custA, 'L1', 'delivered', {deliveredBy: 'customer'})));
await t('delivered order cannot be cancelled by owner', assertFails(step(ownA, 'L1', 'cancelled', {cancelledBy: 'station'})));
await t('delivered order cannot go back to preparing', assertFails(step(ownA, 'L1', 'preparing')));

await seed('L2', base);
await t('owner cancel must be attributed to the station', assertFails(step(ownA, 'L2', 'cancelled', {cancelledBy: 'customer'})));
await t('owner rejects a pending order', assertSucceeds(step(ownA, 'L2', 'cancelled', {cancelledBy: 'station', cancelReason: 'نفد'})));
await t('rejected order cannot continue to preparing', assertFails(step(ownA, 'L2', 'preparing')));
await seed('L3', {...base, status: 'arrived'});
await t('owner delivery must be attributed to the station', assertFails(step(ownA, 'L3', 'delivered', {deliveredBy: 'customer'})));
await t('owner marks a stuck arrived order delivered', assertSucceeds(step(ownA, 'L3', 'delivered', {deliveredBy: 'station'})));

console.log('— دورة الحياة: العميل —');
await seed('C1', base);
await t('other customer cannot read the order', assertFails(getDoc(doc(custB, 'orders/C1'))));
await t('other customer cannot cancel the order', assertFails(step(custB, 'C1', 'cancelled', {cancelledBy: 'customer'})));
await t('customer cancel must be attributed to the customer', assertFails(step(custA, 'C1', 'cancelled', {cancelledBy: 'station'})));
await t('customer cancel cannot change the total', assertFails(step(custA, 'C1', 'cancelled', {cancelledBy: 'customer', total: 0})));
await t('customer cannot accept own order', assertFails(step(custA, 'C1', 'preparing')));
await t('customer cancels a pending order', assertSucceeds(step(custA, 'C1', 'cancelled', {cancelledBy: 'customer', cancelReason: 'ألغاه العميل'})));
await seed('C2', {...base, status: 'preparing'});
await t('customer cannot cancel after acceptance', assertFails(step(custA, 'C2', 'cancelled', {cancelledBy: 'customer'})));
await t('customer list query for own orders works', assertSucceeds(getDocs(query(collection(custA, 'orders'), where('customerId', '==', 'custA')))));
await t('customer cannot list another customer\'s orders', assertFails(getDocs(query(collection(custB, 'orders'), where('customerId', '==', 'custA')))));
await t('station list query for own orders works', assertSucceeds(getDocs(query(collection(ownA, 'orders'), where('stationId', '==', 'stA')))));

console.log('— حدود الكمية لكل منتج وحدود الطلب للمحطة —');
const setStation = data => env.withSecurityRulesDisabled(c => updateDoc(doc(c.firestore(), 'stations/stA'), data));
const setProduct = (id, data) => env.withSecurityRulesDisabled(c => updateDoc(doc(c.firestore(), `stations/stA/products/${id}`), data));
const withLimits = async (station, products, fn) => {
  await setStation(station);
  for (const [id, data] of Object.entries(products)) await setProduct(id, data);
  try { return await fn(); } finally {
    await setStation({minOrderGallons: 2, deliveryFee: 0.5, maxOrderUnits: deleteField(), minOrderSubtotal: deleteField(), maxOrderSubtotal: deleteField()});
    for (const id of Object.keys(products)) await setProduct(id, {minQuantity: deleteField(), maxQuantity: deleteField(), freeShipping: deleteField()});
  }
};
await t('product minimum 2: quantity 2 accepted', assertSucceeds(withLimits({}, {p1: {minQuantity: 2}},
  () => place(custA, order({items: [line('p1', 0.35, 2)]})))));
await t('product minimum 2: quantity 1 rejected', denied(withLimits({minOrderGallons: 1}, {p1: {minQuantity: 2}},
  () => place(custA, order({items: [line('p1', 0.35, 1)]})))));
await t('product maximum 10: quantity 10 accepted', assertSucceeds(withLimits({}, {p1: {maxQuantity: 10}},
  () => place(custA, order({items: [line('p1', 0.35, 10)]})))));
await t('product maximum 10: quantity 11 rejected', denied(withLimits({}, {p1: {maxQuantity: 10}},
  () => place(custA, order({items: [line('p1', 0.35, 11)]})))));
await t('product without limits keeps the technical cap (501 rejected)', denied(
  place(custA, order({items: [line('p1', 0.35, 501)]}))));
await t('station max units 10: 10 units accepted', assertSucceeds(withLimits({maxOrderUnits: 10}, {},
  () => place(custA, order({items: [line('p1', 0.35, 8), line('p2', 2.5, 2)]})))));
await t('station max units 10: 11 units rejected', denied(withLimits({maxOrderUnits: 10}, {},
  () => place(custA, order({items: [line('p1', 0.35, 9), line('p2', 2.5, 2)]})))));
await t('station min subtotal 6.40: exactly 6.40 accepted', assertSucceeds(withLimits({minOrderSubtotal: 6.4}, {},
  () => place(custA, order()))));
await t('station min subtotal 6.50: 6.40 rejected (delivery fee does not count)', denied(withLimits({minOrderSubtotal: 6.5}, {},
  () => place(custA, order()))));
await t('station max subtotal 6.00: 6.40 rejected', denied(withLimits({maxOrderSubtotal: 6}, {},
  () => place(custA, order()))));
const sixLim = [line('m0f', 1, 2), ...Array.from({length: 5}, (_, i) => line(`m${i}`, 1, 2))];
const allLimits = {minOrderGallons: 12, maxOrderUnits: 12, minOrderSubtotal: 12, maxOrderSubtotal: 12};
const prodLimits = Object.fromEntries(['m0f', 'm0', 'm1', 'm2', 'm3', 'm4'].map(id => [id, {minQuantity: 2, maxQuantity: 2}]));
await t('worst case: 6 lines + floor + every station and product limit stays within the rule budget',
  assertSucceeds(withLimits(allLimits, prodLimits,
    () => place(custA, {...order({items: sixLim}), floorNumber: '2', floorFee: 0.25, floorFeeProductId: 'm0f', total: 12.5 + 0.25}))));
await t('worst case: 13 units against a 12-unit station limit is a real denial',
  denied(withLimits({...allLimits, maxOrderSubtotal: 13}, {}, () => {
    const items = [line('m0f', 1, 3), ...Array.from({length: 5}, (_, i) => line(`m${i}`, 1, 2))];
    return place(custA, {...order({items}), floorNumber: '2', floorFee: 0.25, floorFeeProductId: 'm0f', total: 13.5 + 0.25});
  })));
await t('worst case 6-line edit with every limit stays within the rule budget', assertSucceeds(withLimits({}, {}, async () => {
  await place(custA, order({items: sixLim}));
  const id = `t${n - 1}`;
  await setStation(allLimits);
  for (const [pid, data] of Object.entries(prodLimits)) await setProduct(pid, data);
  await updateDoc(doc(custA, `orders/${id}`), {items: sixLim, subtotal: 12, total: 12.5, note: 'x', editedAt: 'e2'});
})));
console.log('— توصيل مجاني حسب المحطة —');
const free = (...ids) => Object.fromEntries(ids.map(id => [id, {freeShipping: true}]));
await t('all items free delivery: 0 fee accepted', assertSucceeds(withLimits({}, free('p1', 'p2'),
  () => place(custA, order({deliveryFee: 0})))));
await t('one item without free delivery keeps the fee: 0 rejected', denied(withLimits({}, free('p1'),
  () => place(custA, order({deliveryFee: 0})))));
await t('free delivery does not waive the floor fee', denied(withLimits({}, free('p1', 'p2'),
  () => { const o = order({deliveryFee: 0}); return place(custA, {...o, floorNumber: '3', floorFee: 0, floorFeeProductId: 'p2'}); })));
await t('an arbitrary lower fee is rejected even when all items are free', denied(withLimits({}, free('p1', 'p2'),
  () => place(custA, order({deliveryFee: 0.1})))));
const sixFree = free('m0f', 'm0', 'm1', 'm2', 'm3', 'm4');
const bothProd = Object.fromEntries(Object.keys(prodLimits).map(id => [id, {...prodLimits[id], ...sixFree[id]}]));
await t('worst case: 6 free-delivery lines + floor + every limit stays within the rule budget',
  assertSucceeds(withLimits(allLimits, bothProd,
    () => place(custA, {...order({items: sixLim, deliveryFee: 0}), floorNumber: '2', floorFee: 0.25, floorFeeProductId: 'm0f', total: 12.25}))));
await t('worst case: 6 lines, last one not free, is a real denial',
  denied(withLimits(allLimits, {...bothProd, m4: prodLimits.m4},
    () => place(custA, {...order({items: sixLim, deliveryFee: 0}), floorNumber: '2', floorFee: 0.25, floorFeeProductId: 'm0f', total: 12.25}))));
await t('worst case 6-line free-delivery edit stays within the rule budget', assertSucceeds(withLimits({}, sixFree, async () => {
  await place(custA, order({items: sixLim, deliveryFee: 0}));
  const id = `t${n - 1}`;
  await setStation(allLimits);
  for (const [pid, data] of Object.entries(bothProd)) await setProduct(pid, data);
  await updateDoc(doc(custA, `orders/${id}`), {items: sixLim, subtotal: 12, total: 12.25, floorNumber: '2', floorFee: 0.25, floorFeeProductId: 'm0f', editedAt: 'e4'});
})));
await t('edit: adding a paid-delivery item to a free order without the fee is rejected', denied(withLimits({}, free('p1'), async () => {
  await place(custA, order({items: [line('p1', 0.35, 4)], deliveryFee: 0}));
  await updateDoc(doc(custA, `orders/t${n - 1}`), {items: SAMPLE, subtotal: sum(SAMPLE), total: sum(SAMPLE), editedAt: 'e5'});
})));
await t('edit: same change with the station fee is accepted', assertSucceeds(withLimits({}, free('p1'), async () => {
  await place(custA, order({items: [line('p1', 0.35, 4)], deliveryFee: 0}));
  await updateDoc(doc(custA, `orders/t${n - 1}`), {items: SAMPLE, subtotal: sum(SAMPLE), deliveryFee: 0.5, total: sum(SAMPLE) + 0.5, editedAt: 'e6'});
})));
await t('edit: customer cannot drop a paid fee', denied((async () => {
  await place(custA, order());
  await updateDoc(doc(custA, `orders/t${n - 1}`), {deliveryFee: 0, total: sum(SAMPLE), editedAt: 'e7'});
})()));
await t('edit: fee agreed at order time survives a later station fee change', assertSucceeds(withLimits({}, {}, async () => {
  await place(custA, order());
  await setStation({deliveryFee: 2});
  await updateDoc(doc(custA, `orders/t${n - 1}`), {note: 'x', editedAt: 'e8'});
})));

console.log('— تأكيد استلام النقد —');
await env.withSecurityRulesDisabled(async c => {
  await setDoc(doc(c.firestore(), 'stations/stA/drivers/custB'), {active: true, name: 'D'});
});
const cashSeed = async (id, over = {}) => seed(id, {...order(), serverCreatedAt: new Date(), status: 'arrived', assignedDriverId: 'custB', ...over});
const hist = {statusHistory: [{status: 'pending', at: '2026-12-29T10:00:00.000Z'}, {status: 'delivered', at: 'x'}]};
const deliver = (db, id, by, cash = by) => updateDoc(doc(db, `orders/${id}`), {status: 'delivered', deliveredBy: by, ...hist, ...(cash ? {cashConfirmedBy: cash, cashConfirmedAt: serverTimestamp()} : {})});
const confirmCash = (db, id, by, at = serverTimestamp()) => updateDoc(doc(db, `orders/${id}`), {cashConfirmedBy: by, cashConfirmedAt: at});
await cashSeed('c1'); await t('driver delivers and confirms the cash together', assertSucceeds(deliver(custB, 'c1', 'driver')));
await t('cash confirmation cannot be changed afterwards', assertFails(confirmCash(ownA, 'c1', 'station')));
await cashSeed('c2'); await t('station delivers and confirms the cash together', assertSucceeds(deliver(ownA, 'c2', 'station')));
await cashSeed('c3'); await t('delivery without a cash confirmation still works', assertSucceeds(deliver(custB, 'c3', 'driver', null)));
await t('station confirms the cash later', assertSucceeds(confirmCash(ownA, 'c3', 'station')));
await cashSeed('c4', {status: 'delivered', deliveredBy: 'customer'});
await t('customer cannot confirm the cash', assertFails(confirmCash(custA, 'c4', 'station')));
await t('another station owner cannot confirm the cash', assertFails(confirmCash(ownB, 'c4', 'station')));
await t('driver cannot sign as the station', assertFails(confirmCash(custB, 'c4', 'station')));
await t('confirmation time is the server time', assertFails(confirmCash(custB, 'c4', 'driver', new Date(0))));
await t('driver confirms the cash after the customer confirmed delivery', assertSucceeds(confirmCash(custB, 'c4', 'driver')));
await cashSeed('c5'); await t('cash cannot be confirmed before delivery', assertFails(confirmCash(ownA, 'c5', 'station')));
await cashSeed('c6', {status: 'delivered', deliveredBy: 'driver', paymentMethod: 'pos'});
await t('no cash confirmation on a card-terminal order', assertFails(confirmCash(ownA, 'c6', 'station')));
await t('customer cannot create an order with cash already confirmed', assertFails(place(custA, order({cashConfirmedBy: 'station'}))));

await t('edit cannot drop the order under the station minimum', denied(withLimits({}, {}, async () => {
  await place(custA, order({items: [line('p1', 0.35, 4), line('p2', 2.5, 2)]}));
  const id = `t${n - 1}`;
  await setStation({minOrderGallons: 6});
  await updateDoc(doc(custA, `orders/${id}`), {items: [line('p1', 0.35, 1)], subtotal: 0.35, total: 0.85, editedAt: 'e3'});
})));
console.log('— حقول الحدود كما يكتبها صاحب المحطة —');
const prodDoc = extra => ({name: 'P', description: '', price: 1, category: 'gallon', isAvailable: true, imageUrl: '',
  packageSize: 0, sizeUnit: 'لتر', freeShipping: false, floorDeliveryAvailable: false, floorDeliveryFee: 0, published: true, ...extra});
await t('owner saves product with min 2 / max 10', assertSucceeds(setDoc(doc(ownA, 'stations/stA/products/lim1'), prodDoc({minQuantity: 2, maxQuantity: 10}))));
await t('owner cannot save max below min', denied(setDoc(doc(ownA, 'stations/stA/products/lim2'), prodDoc({minQuantity: 5, maxQuantity: 3}))));
await t('owner cannot save min 0', denied(setDoc(doc(ownA, 'stations/stA/products/lim3'), prodDoc({minQuantity: 0}))));
await t('owner cannot save max above 500', denied(setDoc(doc(ownA, 'stations/stA/products/lim4'), prodDoc({maxQuantity: 501}))));
await t('owner cannot save fractional min', denied(setDoc(doc(ownA, 'stations/stA/products/lim5'), prodDoc({minQuantity: 1.5}))));
await t('owner sets station order limits', assertSucceeds(updateDoc(doc(ownA, 'stations/stA'),
  {minOrderGallons: 5, maxOrderUnits: 50, minOrderSubtotal: 4, maxOrderSubtotal: 200})));
await t('owner clears the optional maxima (deleted fields)', assertSucceeds(updateDoc(doc(ownA, 'stations/stA'),
  {minOrderGallons: 2, maxOrderUnits: deleteField(), minOrderSubtotal: 0, maxOrderSubtotal: deleteField()})));
await t('owner cannot set max units above 3000', denied(updateDoc(doc(ownA, 'stations/stA'), {maxOrderUnits: 3001})));
await t('owner cannot set max units 0 (unset = delete the field)', denied(updateDoc(doc(ownA, 'stations/stA'), {maxOrderUnits: 0})));
await t('owner cannot set a negative minimum subtotal', denied(updateDoc(doc(ownA, 'stations/stA'), {minOrderSubtotal: -1})));
await t('owner cannot set fractional max units', denied(updateDoc(doc(ownA, 'stations/stA'), {maxOrderUnits: 2.5})));
await t('customer cannot change station limits', denied(updateDoc(doc(custA, 'stations/stA'), {minOrderGallons: 0})));
await t('customer cannot change product limits', denied(updateDoc(doc(custA, 'stations/stA/products/p1'), {maxQuantity: 500})));

console.log('— تعديل الطلب المعلّق —');
await seed('E1', base);
const edited = items => { const s = sum(items); return {items, subtotal: s, total: s + 0.5, editedAt: 'now'}; };
await t('customer edits quantities at current prices', assertSucceeds(updateDoc(doc(custA, 'orders/E1'), edited([line('p1', 0.35, 6), line('p2', 2.5, 2)]))));
await t('customer edits address snapshot', assertSucceeds(updateDoc(doc(custA, 'orders/E1'), {addressSummary: 'new', location: {lat: 31.96, lng: 35.92}, editedAt: 'now2'})));
await t('edit with forged price is rejected', assertFails(updateDoc(doc(custA, 'orders/E1'), edited([line('p1', 0.01, 6)]))));
await t('edit with forged total is rejected', assertFails(updateDoc(doc(custA, 'orders/E1'), {...edited([line('p1', 0.35, 6)]), total: 0.1})));
await t('edit cannot drop the delivery fee', assertFails(updateDoc(doc(custA, 'orders/E1'), {...edited([line('p1', 0.35, 6)]), deliveryFee: 0, total: 2.1})));
await t('edit cannot move the order to another station', assertFails(updateDoc(doc(custA, 'orders/E1'), {stationId: 'stB'})));
await t('edit cannot change status fields', assertFails(updateDoc(doc(custA, 'orders/E1'), {cancelledBy: 'system'})));
await t('edit cannot switch to wallet payment', assertFails(updateDoc(doc(custA, 'orders/E1'), {paymentMethod: 'wallet'})));
await seed('E2', {...base, status: 'preparing'});
await t('customer cannot edit after acceptance', assertFails(updateDoc(doc(custA, 'orders/E2'), edited([line('p1', 0.35, 9)]))));

console.log('— لقطة العنوان والخصوصية —');
await t('editing the saved address leaves the order snapshot unchanged', assertSucceeds((async () => {
  await updateDoc(doc(custA, 'users/custA/addresses/home'), {label: 'changed', lat: 0, lng: 0});
  let o;
  await env.withSecurityRulesDisabled(async c => { o = (await getDoc(doc(c.firestore(), 'orders/L1'))).data(); });
  if (o.location.lat !== 31.95) throw new Error('snapshot moved');
})()));
await t('other customer cannot read saved addresses', assertFails(getDoc(doc(custB, 'users/custA/addresses/home'))));
await t('other customer cannot write saved addresses', assertFails(setDoc(doc(custB, 'users/custA/addresses/x'), {label: 'x'})));
await t('station owner cannot read customer saved addresses', assertFails(getDoc(doc(ownA, 'users/custA/addresses/home'))));
await t('station owner cannot read customer profile', assertFails(getDoc(doc(ownA, 'users/custA'))));

// GHA-03: صاحب المحطة لا يطلب من محطته ولا يقيّمها.
// إنشاء طلب صاحب المحطة من محطته تلغيه دالة onNewOrder فوراً (حد الألف
// تعبير يمنع فحصه هنا): server_functions_e2e_test.mjs. والتقييم مرفوض هنا.
await seed('selfOld', {...order({customerId: 'ownA'}), status: 'delivered'});
await t('GHA-03 owner cannot review own station with an old self order',
  assertFails(setDoc(doc(ownA, 'stations/stA/reviews/selfOld'),
    {authorId: 'ownA', rating: 5, orderId: 'selfOld', comment: ''})));
await seed('custDone', {...order(), status: 'delivered'});
await t('customer with a delivered order reviews the station',
  assertSucceeds(setDoc(doc(custA, 'stations/stA/reviews/custDone'),
    {authorId: 'custA', rating: 4, orderId: 'custDone', comment: ''})));
await t('GHA-03 product price 0 is rejected',
  assertFails(setDoc(doc(ownA, 'stations/stA/products/free'), {name: 'مجاني', price: 0})));
await t('product with a positive price is accepted',
  assertSucceeds(setDoc(doc(ownA, 'stations/stA/products/cheap'), {name: 'قارورة', price: 0.05})));

// GHA-16: محادثة المحطة العامة يفتحها العميل؛ صاحب المحطة يردّ فيها فقط.
const chatSend = (db, uid, customerId, text) => {
  const b = writeBatch(db);
  b.set(doc(collection(db, `stations/stA/customerChats/${customerId}/messages`)), {senderId: uid, text});
  b.set(doc(db, `stations/stA/customerChats/${customerId}`), {lastText: text, customerName: 'x'}, {merge: true});
  return b.commit();
};
await t('GHA-16 station owner cannot open a chat with a customer who never wrote',
  assertFails(chatSend(ownA, 'ownA', 'custB', 'عرض خاص!')));
await t('GHA-16 station owner cannot add a message to a chat that does not exist',
  assertFails(setDoc(doc(ownA, 'stations/stA/customerChats/custB/messages/m1'), {senderId: 'ownA', text: 'x'})));
await t('customer opens a chat with the station', assertSucceeds(chatSend(custA, 'custA', 'custA', 'مرحبا')));
await t('station owner replies in an existing chat', assertSucceeds(chatSend(ownA, 'ownA', 'custA', 'أهلاً')));
await t('another station owner cannot reply in it',
  assertFails(setDoc(doc(ownB, 'stations/stA/customerChats/custA/messages/m9'), {senderId: 'ownB', text: 'x'})));

console.log(`\n${pass} passed, ${fail} failed`);
await env.cleanup(); process.exit(fail ? 1 : 0);
