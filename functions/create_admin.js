// ينشئ حساب مشرف (أدمن) ويضبط وثيقة admins/{uid}.
// التشغيل: node create_admin.js <serviceAccountPath> [email] [password]
const admin = require("firebase-admin");

const keyPath = process.argv[2];
const email = process.argv[3] || "admin@maak.app";
const password = process.argv[4] || "Admin@12345";

// eslint-disable-next-line import/no-dynamic-require
const serviceAccount = require(keyPath);
admin.initializeApp({credential: admin.credential.cert(serviceAccount)});

(async () => {
  let user;
  try {
    user = await admin.auth().getUserByEmail(email);
    console.log("المستخدم موجود مسبقاً:", user.uid);
    await admin.auth().updateUser(user.uid, {password});
  } catch (e) {
    user = await admin.auth().createUser({
      email,
      password,
      displayName: "مشرف ماءك",
    });
    console.log("تم إنشاء المستخدم:", user.uid);
  }

  await admin.firestore().collection("admins").doc(user.uid).set({
    email,
    createdAt: new Date().toISOString(),
  });

  console.log("====================================");
  console.log("تم ضبط صلاحية الأدمن للـ uid:", user.uid);
  console.log("سجّل الدخول في التطبيق بـ:");
  console.log("  البريد:", email);
  console.log("  كلمة المرور:", password);
  console.log("====================================");
  process.exit(0);
})().catch((err) => {
  console.error("فشل:", err.message || err);
  process.exit(1);
});
