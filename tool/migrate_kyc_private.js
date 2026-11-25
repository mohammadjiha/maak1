// نقل مستندات التوثيق (صورة الهوية والترخيص) من وثيقة المحطة العامة إلى
// الوثيقة الخاصة stations/{id}/private/kyc، ثم حذفها من وثيقة المحطة.
// وثيقة المحطة يقرأها كل مستخدم مسجّل، فبقاء روابط الهوية عليها يكشفها للجميع.
//
// التشغيل مرة واحدة بعد نشر القواعد الجديدة:
//   node tool/migrate_kyc_private.js          (معاينة فقط)
//   node tool/migrate_kyc_private.js --apply  (تنفيذ)
// يعتمد على اعتماد التطبيق الافتراضي (gcloud/firebase CLI).
const { initializeApp } = require('firebase-admin/app');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');

initializeApp({ projectId: 'maak-app-4f605' });
const db = getFirestore();
const KEYS = ['idImageUrl', 'licensePdfUrl'];
const apply = process.argv.includes('--apply');

(async () => {
  const snap = await db.collection('stations').get();
  let moved = 0;
  for (const doc of snap.docs) {
    const data = doc.data();
    const kyc = {};
    for (const k of KEYS) if (data[k]) kyc[k] = data[k];
    if (!Object.keys(kyc).length) continue;
    moved++;
    console.log(`${doc.id}: ${Object.keys(kyc).join(', ')}`);
    if (!apply) continue;
    const batch = db.batch();
    batch.set(doc.ref.collection('private').doc('kyc'), kyc, { merge: true });
    batch.update(doc.ref, Object.fromEntries(KEYS.map((k) => [k, FieldValue.delete()])));
    await batch.commit();
  }
  console.log(`${apply ? 'نُقلت' : 'ستُنقل'} مستندات ${moved} محطة.`);
})();
