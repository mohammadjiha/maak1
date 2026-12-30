// لوحة المشرف (admin.html) في jsdom ببيانات وهمية: لا حقل يكتبه مستخدم يُحقن
// كـ HTML، وأرقام اللوحة تطابق قيماً محسوبة يدوياً.
// ADMIN_HTML=<ملف> يشغّل الفحوص على نسخة أخرى (لإثبات الخلل قبل الإصلاح).
// التشغيل: cd tool/rules_test && npm run test:admin
import {JSDOM, VirtualConsole} from 'jsdom';
import {readFileSync} from 'fs';

const html = readFileSync(process.env.ADMIN_HTML || new URL('../../admin.html', import.meta.url), 'utf8');
let pass = 0, fail = 0;
const ok = (name, cond, extra = '') => {
  if (cond) { pass++; console.log('PASS', name); } else { fail++; console.log('FAIL', name, extra); }
};
// بديل يقبل أي استدعاء: لا اتصال بـ Firebase إطلاقاً.
const stub = () => new Proxy(function () {}, {
  get: (_, k) => (k === 'then' ? undefined : k === Symbol.toPrimitive ? () => '' : stub()),
  apply: () => stub(),
});
const {window} = new JSDOM(html, {runScripts: 'dangerously', url: 'https://admin.test/',
  virtualConsole: new VirtualConsole(), beforeParse(w) {
    w.firebase = stub(); w.L = stub(); w.Chart = function () { this.destroy = () => {}; };
    w.HTMLElement.prototype.scrollIntoView = () => {};
  }});
const {document} = window;
const run = code => window.eval(code);

// ـــ حقن HTML: حمولة في كل حقل نصي لكل مجموعة، ثم رسم كل قسم ونافذة ـــ
// يخرج من <option> و<select> أيضاً: كروم الحديث يقبل وسوماً داخلها.
window.PAYLOAD = `"'></option></select><img src=x data-inj=1>`;
window.FIELDS = ('name,city,region,district,address,phone,email,fullName,description,note,subject,body,customerName,'
  + 'customerPhone,stationName,comment,authorName,userName,text,reason,targetName,targetId,type,status,orderNumber,'
  + 'addressLabel,addressSummary,addressPhone,addressLandmark,cancelReason,cancelledBy,driverName,driverPhone,logoUrl,'
  + 'imageUrl,opensAt,closesAt,department,priority,number,title,audience,planName,planId,rule,publicId,reviewNote,'
  + 'reviewStatus,suspendReason,photoUrl,createdAt,lastMessage,requesterType,floorNumber,paymentMethod').split(',');
run(`
  window.mk = o => ({...Object.fromEntries(FIELDS.map(k => [k, PAYLOAD])), ...o});
  const X = PAYLOAD;
  STATIONS = [mk({id: 's' + X, ownerId: 'u' + X, isVerified: false}), mk({id: 's2', ownerId: 'u' + X, isVerified: true, location: {lat: X, lng: X}})];
  ORDERS = [mk({id: 'o' + X, stationId: 's' + X, customerId: 'u' + X, items: [mk({price: X, quantity: X})], total: X,
    location: {lat: X, lng: X}, statusHistory: [mk({at: X})]}), mk({id: 'o2', stationId: 's2', customerId: 'u' + X, status: 'delivered', total: 3})];
  DELIVERED = [ORDERS[1]];
  USERS_LIST = [mk({id: 'u' + X, accountType: 'customer'}), mk({id: 'w' + X, accountType: 'station_owner', stationId: 's' + X})];
  USERS = Object.fromEntries(USERS_LIST.map(u => [u.id, u]));
  TICKETS = [mk({id: 't' + X, customerId: 'u' + X, stationId: 's' + X})];
  PLANS = [mk({id: 'p' + X, price: X, features: [X], durationMonths: X})];
  SUBS = [mk({id: 'b' + X, ownerId: 'u' + X, stationId: 's' + X, price: X, expiresAt: X})];
  SETTLEMENTS = [mk({id: 'z' + X, stationId: 's' + X, amount: X, collectedAt: X})];
  WALLETS = [mk({id: 'u' + X, balance: X})]; WALLET_REQS = [mk({id: 'q' + X, uid: 'u' + X, amount: X})];
  REVIEWS = [mk({id: 'r' + X, stationId: 's' + X, rating: X})]; ANNOUNCEMENTS = [mk({id: 'a' + X})];
`);
const views = {
  ...Object.fromEntries(['renderAnnounce', 'renderDash', 'renderFin', 'renderKyc', 'renderOrders', 'renderPayments',
    'renderReports', 'renderReviews', 'renderSettings', 'renderStations', 'renderSubs', 'renderSupport', 'renderUsers']
    .map(f => [f, `${f}()`])),
  owners: `userTab = 'owners'; renderUsers(); userTab = 'customers';`,
  stationPage: 'openStation(STATIONS[0].id)', stationEdit: 'renderEditForm(STATIONS[0])',
  kycReview: 'renderKycReview(STATIONS[0])', orderPage: 'openOrder(ORDERS[0].id)',
  userPage: 'openUser(USERS_LIST[0].id)', ticketPage: 'openTicket(TICKETS[0].id)', planForm: 'openPlanForm(PLANS[0])',
};
for (const [name, code] of Object.entries(views)) {
  let error = '';
  try { run(`(() => { ${code} })()`); await new Promise(r => setTimeout(r, 20)); } catch (e) { error = e.message; }
  const n = document.querySelectorAll('[data-inj]').length;
  ok(`${name}: لا حقن HTML`, n === 0 && !error, `${n} عنصر محقون ${error}`);
  document.querySelectorAll('[data-inj]').forEach(e => e.remove());
}

// ـــ الأرقام: الطلب يخزّن createdAt نصاً، والمبالغ من كل الموصَّل ـــ
run(`
  const now = new Date().toISOString();
  STATIONS = [{id: 's', name: 'S', isVerified: true}];
  const today = {id: 'a', stationId: 's', customerId: 'u', status: 'delivered', total: 10, createdAt: now};
  const old = {id: 'b', stationId: 's', customerId: 'u', status: 'delivered', total: 100, createdAt: '2026-01-05T10:00:00.000Z'};
  const trial = {id: 't', stationId: 's', customerId: 'u', status: 'delivered', total: 900, createdAt: now, isTest: true};
  ORDERS = [today, trial, {id: 'c', stationId: 's', customerId: 'u', status: 'pending', total: 5, createdAt: now}];
  DELIVERED = [today, old, trial]; USERS_LIST = [{id: 'u'}]; USERS = {u: USERS_LIST[0]};
  window.moneyOf = v => money(v); renderDash();
`);
const kpi = label => [...document.querySelectorAll('#sec-dash .kpi')]
  .find(e => e.querySelector('.l').textContent === label).querySelector('.v').textContent;
ok('طلبات اليوم = 2 (بلا التجريبي)', kpi('طلبات اليوم') === '2', kpi('طلبات اليوم'));
ok('حجم التداول = 10 + 100 + 5', kpi('حجم التداول') === window.moneyOf(115), kpi('حجم التداول'));
ok('إنفاق العميل من كل طلباته = 110', run(`userSpend('u')`) === 110);
ok('مبيعات اليوم في رسم 7 أيام = 10', run('last7Sales(deliveredReal())').at(-1).val === 10);

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
