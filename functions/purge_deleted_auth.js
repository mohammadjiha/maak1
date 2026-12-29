// يحذف حسابات الدخول (Firebase Authentication) للحسابات المحذوفة نهائياً
// (deletedAccounts) التي بقي حساب دخولها. مفيد بلا خطة Blaze، حيث لا تعمل
// دالة onAccountDeleted: المشرف يحذف الحساب من لوحته، ثم يشغّل هذا من جهازه.
// التشغيل: node purge_deleted_auth.js <serviceAccountPath>
// (مفتاح حساب الخدمة من Firebase Console ← Project settings ← Service accounts.
//  لا يُرفع للريبو ولا يوضع في التطبيق.)
const admin = require("firebase-admin");

const keyPath = process.argv[2];
if (!keyPath) {
  console.error("الاستخدام: node purge_deleted_auth.js <serviceAccountPath>");
  process.exit(1);
}
// eslint-disable-next-line import/no-dynamic-require
admin.initializeApp({credential: admin.credential.cert(require(keyPath))});

(async () => {
  const db = admin.firestore();
  const snap = await db.collection("deletedAccounts").get();
  let deleted = 0;
  for (const doc of snap.docs) {
    if (doc.get("authDeleted") === true) continue;
    try {
      await admin.auth().deleteUser(doc.id);
      deleted++;
    } catch (e) {
      if (e.code !== "auth/user-not-found") throw e;
    }
    await doc.ref.set({authDeleted: true}, {merge: true});
  }
  console.log(`حُذف ${deleted} حساب دخول، من أصل ${snap.size} حساب محذوف.`);
  process.exit(0);
})().catch((err) => {
  console.error("فشل:", err.message || err);
  process.exit(1);
});
