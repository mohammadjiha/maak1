// يعرض المحطات التي لا يستقبل أحد طلباتها: بلا ownerId، أو صاحبها بلا ملف
// في users (مثل المحطات التجريبية من tool/seed_stations.js). القواعد ترفض
// أي طلب منها، والتطبيق صار يخفيها عن العميل.
//
// التشغيل (يحتاج دخول gcloud/firebase بحساب مالك المشروع):
//   node tool/ownerless_stations.js            ← يعرض فقط، لا يغيّر شيئاً
//   node tool/ownerless_stations.js --block    ← يوقف المعروضة (blocked: true)
//
// --block قابل للتراجع من لوحة المشرف (رفع الإيقاف). لا يحذف شيئاً: الحذف
// قرارك، من Firebase Console بعد مراجعة القائمة.
const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');

initializeApp({ projectId: process.env.PROJECT_ID || 'maak-app-4f605' });
const db = getFirestore();
const block = process.argv.includes('--block');

(async () => {
  const stations = await db.collection('stations').get();
  const found = [];
  for (const s of stations.docs) {
    const d = s.data();
    const ownerId = typeof d.ownerId === 'string' ? d.ownerId : '';
    let reason = '';
    if (!ownerId) reason = 'بلا ownerId';
    else if (!(await db.doc(`users/${ownerId}`).get()).exists) reason = `صاحبها ${ownerId} بلا ملف`;
    if (!reason) continue;
    const [products, orders] = await Promise.all([
      s.ref.collection('products').count().get(),
      db.collection('orders').where('stationId', '==', s.id).count().get(),
    ]);
    found.push({ ref: s.ref, blocked: d.blocked === true });
    console.log(`${s.id}\t${d.name || ''}\t${reason}\tمنتجات: ${products.data().count}\tطلبات: ${orders.data().count}\t${d.blocked ? 'موقوفة' : 'ظاهرة'}`);
  }
  console.log(`\nالمجموع: ${found.length} من ${stations.size} محطة.`);
  if (!block) {
    if (found.length) console.log('لم يتغيّر شيء. لإيقافها: node tool/ownerless_stations.js --block');
    return;
  }
  const todo = found.filter((f) => !f.blocked);
  for (const f of todo) await f.ref.set({ blocked: true, isOpen: false }, { merge: true });
  console.log(`أوقفت ${todo.length} محطة (قابل للتراجع من لوحة المشرف).`);
})().catch((e) => { console.error(e.message); process.exit(1); });
