// دوال ماءك السحابية: ترسل إشعارات FCM عبر الأجهزة عند وصول طلب جديد
// أو تغيّر حالة الطلب — تعمل حتى لو كان التطبيق مغلقاً.
const {
  onDocumentCreated,
  onDocumentUpdated,
} = require("firebase-functions/v2/firestore");
const {initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const {getMessaging} = require("firebase-admin/messaging");

initializeApp();
const db = getFirestore();

/** يعيد قائمة توكنات FCM لمستخدم. */
async function tokensForUser(uid) {
  if (!uid) return [];
  const snap = await db.collection("users").doc(uid).get();
  const data = snap.data() || {};
  return Array.isArray(data.fcmTokens) ? data.fcmTokens : [];
}

/** يرسل إشعاراً لعدة توكنات. */
async function sendToTokens(tokens, title, body) {
  if (!tokens.length) return;
  await getMessaging().sendEachForMulticast({
    tokens,
    notification: {title, body},
    android: {priority: "high"},
  });
}

// طلب جديد ← إشعار لصاحب المحطة.
exports.onNewOrder = onDocumentCreated("orders/{orderId}", async (event) => {
  const order = event.data && event.data.data();
  if (!order || !order.stationId) return;

  const stationSnap = await db.collection("stations").doc(order.stationId).get();
  const ownerId = stationSnap.get("ownerId");
  const tokens = await tokensForUser(ownerId);
  const total = Number(order.total || 0).toFixed(2);
  await sendToTokens(tokens, "طلب جديد", `لديك طلب جديد بقيمة ${total} د.أ`);
});

// تغيّر حالة الطلب ← إشعار للعميل.
exports.onOrderStatusChange = onDocumentUpdated(
    "orders/{orderId}",
    async (event) => {
      const before = event.data && event.data.before.data();
      const after = event.data && event.data.after.data();
      if (!before || !after || before.status === after.status) return;

      const messages = {
        onTheWay: ["طلبك في الطريق", "مندوب التوصيل في الطريق إليك"],
        arrived: ["وصل مندوب التوصيل", "أكّد استلامك للطلب"],
        delivered: ["تم توصيل طلبك", "نتمنّى لك خدمة موفّقة"],
      };
      const msg = messages[after.status];
      if (!msg) return;

      const tokens = await tokensForUser(after.customerId);
      await sendToTokens(tokens, msg[0], msg[1]);
    },
);
