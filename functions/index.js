// دوال غيث السحابية: إشعارات FCM للطرفين عند كل تغيّر مهم في الطلب (تعمل
// حتى لو كان التطبيق مغلقاً)، وإعادة حساب التقييم، وإلغاء الطلبات التي لم
// تردّ عليها المحطة في الوقت المحدد.
const {
  onDocumentCreated,
  onDocumentUpdated,
  onDocumentDeleted,
} = require("firebase-functions/v2/firestore");
const {onSchedule} = require("firebase-functions/v2/scheduler");
const {initializeApp} = require("firebase-admin/app");
const {getFirestore, FieldValue, Timestamp} = require("firebase-admin/firestore");
const {getMessaging} = require("firebase-admin/messaging");

initializeApp();
const db = getFirestore();

/** مدة انتظار رد المحطة قبل الإلغاء التلقائي. */
const PENDING_TIMEOUT_MIN = 30;

/** يعيد قائمة توكنات FCM لمستخدم. */
async function tokensForUser(uid) {
  if (!uid) return [];
  const snap = await db.collection("users").doc(uid).get();
  const data = snap.data() || {};
  return Array.isArray(data.fcmTokens) ? data.fcmTokens : [];
}

/** يعيد معرّف مالك المحطة. */
async function stationOwner(stationId) {
  if (!stationId) return null;
  const snap = await db.collection("stations").doc(stationId).get();
  return snap.get("ownerId") || null;
}

/**
 * يرسل إشعاراً لعدة توكنات، ويحذف التوكنات المنتهية من ملف المستخدم.
 * [data] قيم نصية يقرأها التطبيق عند الضغط (مثل فتح محادثة الدعم).
 */
async function sendToUser(uid, title, body, data = {}) {
  const tokens = await tokensForUser(uid);
  if (!tokens.length) return;
  const res = await getMessaging().sendEachForMulticast({
    tokens,
    notification: {title, body},
    data,
    android: {priority: "high"},
  });
  const dead = [];
  res.responses.forEach((r, i) => {
    const code = r.error && r.error.code;
    if (code === "messaging/registration-token-not-registered" ||
        code === "messaging/invalid-registration-token") {
      dead.push(tokens[i]);
    }
  });
  if (dead.length) {
    await db.collection("users").doc(uid)
        .update({fcmTokens: FieldValue.arrayRemove(...dead)})
        .catch(() => {});
  }
}

/** يرسل إشعاراً لكل أجهزة المشرفين (adminTokens/{uid}.fcmTokens). */
async function sendToAdmins(title, body, data = {}) {
  const snap = await db.collection("adminTokens").get();
  const owners = [];
  const tokens = [];
  snap.forEach((doc) => {
    const list = doc.get("fcmTokens");
    if (!Array.isArray(list)) return;
    for (const t of list) {
      tokens.push(t);
      owners.push(doc.ref);
    }
  });
  if (!tokens.length) return;
  const res = await getMessaging().sendEachForMulticast({
    tokens,
    notification: {title, body},
    data,
    android: {priority: "high"},
  });
  const cleanups = [];
  res.responses.forEach((r, i) => {
    const code = r.error && r.error.code;
    if (code === "messaging/registration-token-not-registered" ||
        code === "messaging/invalid-registration-token") {
      cleanups.push(owners[i]
          .update({fcmTokens: FieldValue.arrayRemove(tokens[i])})
          .catch(() => {}));
    }
  });
  await Promise.all(cleanups);
}

const num = (o) => o.orderNumber || "";
const reasonSuffix = (o) => (o.cancelReason ? ` — ${o.cancelReason}` : "");

// طلب جديد ← إشعار لصاحب المحطة.
exports.onNewOrder = onDocumentCreated("orders/{orderId}", async (event) => {
  const order = event.data && event.data.data();
  if (!order || !order.stationId || order.isTest) return;
  const ownerId = await stationOwner(order.stationId);
  const total = Number(order.total || 0).toFixed(2);
  await sendToUser(ownerId, "طلب جديد",
      `طلب ${num(order)} بقيمة ${total} د.أ — بانتظار قبولك`);
});

/** يعيد حساب متوسط تقييم المحطة وعدد تقييماتها من وثائق التقييم. */
async function recomputeRating(stationId) {
  const snap = await db
      .collection("stations")
      .doc(stationId)
      .collection("reviews")
      .get();
  const count = snap.size;
  let sum = 0;
  snap.forEach((doc) => {
    sum += Number(doc.data().rating || 0);
  });
  const rating = count === 0 ? 0 : Math.round((sum / count) * 10) / 10;
  const station = db.collection("stations").doc(stationId);
  // المحطة قد تكون حُذفت (حذف المشرف) فلا نعيد إنشاءها.
  if (!(await station.get()).exists) return;
  await station.set({rating, ratingCount: count}, {merge: true});
}

// تقييم جديد ← إعادة حساب متوسط تقييم المحطة وعدد التقييمات.
exports.onReviewCreated = onDocumentCreated(
    "stations/{stationId}/reviews/{reviewId}",
    (event) => recomputeRating(event.params.stationId),
);

// المشرف حذف تقييماً ← إعادة الحساب حتى لا يبقى أثره في المتوسط.
exports.onReviewDeleted = onDocumentDeleted(
    "stations/{stationId}/reviews/{reviewId}",
    (event) => recomputeRating(event.params.stationId),
);

// تغيّر حالة الطلب ← إشعار للطرف المعني (العميل أو المحطة).
exports.onOrderStatusChange = onDocumentUpdated(
    "orders/{orderId}",
    async (event) => {
      const before = event.data && event.data.before.data();
      const o = event.data && event.data.after.data();
      if (!before || !o || before.status === o.status || o.isTest) return;

      const station = o.stationName || "المحطة";
      switch (o.status) {
        case "preparing":
          return sendToUser(o.customerId, "قُبل طلبك",
              `محطة ${station} قبلت طلبك وبدأت تجهيزه`);
        case "onTheWay":
          return sendToUser(o.customerId, "طلبك في الطريق",
              "مندوب التوصيل في الطريق إليك — تابعه على الخريطة");
        case "arrived":
          return sendToUser(o.customerId, "وصل مندوب التوصيل",
              "أكّد استلامك للطلب من التطبيق");
        case "delivered":
          // من أكّد الاستلام لا يحتاج إشعاراً؛ نبلّغ الطرف الآخر.
          if (o.deliveredBy === "station") {
            return sendToUser(o.customerId, "تم توصيل طلبك",
                `أكّدت محطة ${station} تسليم الطلب ${num(o)}`);
          }
          return sendToUser(await stationOwner(o.stationId),
              "أكّد العميل الاستلام", `اكتمل الطلب ${num(o)}`);
        case "cancelled":
          if (o.cancelledBy === "customer") {
            return sendToUser(await stationOwner(o.stationId),
                "ألغى العميل طلبه", `أُلغي الطلب ${num(o)} من العميل`);
          }
          if (o.cancelledBy === "system") {
            await sendToUser(await stationOwner(o.stationId),
                "أُلغي طلب تلقائياً",
                `لم يُقبل الطلب ${num(o)} خلال ${PENDING_TIMEOUT_MIN} دقيقة`);
            return sendToUser(o.customerId, "أُلغي طلبك",
                `لم تردّ محطة ${station} في الوقت المحدد — جرّب محطة أخرى`);
          }
          return sendToUser(o.customerId, "أُلغي طلبك",
              `ألغت محطة ${station} الطلب ${num(o)}${reasonSuffix(o)}`);
        default:
          return;
      }
    },
);

// كل ١٠ دقائق: إلغاء الطلبات التي بقيت «قيد المراجعة» أكثر من ٣٠ دقيقة،
// كي لا ينتظر العميل للأبد. (يتطلب خطة Blaze — Cloud Scheduler.)
exports.autoCancelStalePending = onSchedule("every 10 minutes", async () => {
  const cutoff = Date.now() - PENDING_TIMEOUT_MIN * 60 * 1000;
  // استعلام بحقل واحد (بلا فهرس مركّب) ثم فلترة الوقت هنا.
  const snap = await db.collection("orders")
      .where("status", "==", "pending").get();
  const nowIso = new Date().toISOString();
  const writes = [];
  snap.forEach((doc) => {
    const o = doc.data();
    if (o.isTest) return;
    const created = o.serverCreatedAt instanceof Timestamp ?
      o.serverCreatedAt.toMillis() :
      Date.parse(o.createdAt || "");
    if (!created || created > cutoff) return;
    // شرط «لم تتغيّر الوثيقة منذ قرأناها»: إن قبلت المحطة الطلب في نفس
    // اللحظة تفشل هذه الكتابة وحدها بدل أن تلغي طلباً مقبولاً.
    writes.push(doc.ref.update({
      status: "cancelled",
      cancelledBy: "system",
      cancelReason: `لم تردّ المحطة خلال ${PENDING_TIMEOUT_MIN} دقيقة`,
      statusUpdatedAt: nowIso,
      statusHistory: FieldValue.arrayUnion({status: "cancelled", at: nowIso}),
    }, {lastUpdateTime: doc.updateTime}));
  });
  await Promise.allSettled(writes);
});

// ـــــــــ المحادثات ـــــــــ

// رسالة في محادثة طلب ← إشعار للطرف الآخر (العميل أو المحطة).
exports.onOrderMessage = onDocumentCreated(
    "orders/{orderId}/messages/{messageId}",
    async (event) => {
      const m = event.data && event.data.data();
      if (!m) return;
      const snap = await db.collection("orders")
          .doc(event.params.orderId).get();
      const o = snap.data();
      if (!o || o.isTest) return;
      const body = short(m.text);
      if (m.senderId === o.customerId) {
        return sendToUser(await stationOwner(o.stationId),
            `رسالة من ${o.customerName || "العميل"} — طلب ${num(o)}`, body);
      }
      return sendToUser(o.customerId,
          `رسالة من ${o.stationName || "المحطة"}`, body);
    },
);

// رسالة في محادثة عامة مع محطة ← إشعار للطرف الآخر.
exports.onStationChatMessage = onDocumentCreated(
    "stations/{stationId}/customerChats/{customerId}/messages/{messageId}",
    async (event) => {
      const m = event.data && event.data.data();
      if (!m) return;
      const {stationId, customerId} = event.params;
      const body = short(m.text);
      if (m.senderId === customerId) {
        const chat = await db.doc(
            `stations/${stationId}/customerChats/${customerId}`).get();
        const name = chat.get("customerName") || "عميل";
        return sendToUser(await stationOwner(stationId),
            `رسالة جديدة من ${name}`, body);
      }
      const station = await db.collection("stations").doc(stationId).get();
      return sendToUser(customerId,
          `رسالة من محطة ${station.get("name") || ""}`.trim(), body);
    },
);

// ـــــــــ الدعم الفني ـــــــــ

const short = (s) => String(s || "").replace(/\s+/g, " ").slice(0, 140);

// تذكرة جديدة ← إشعار للمشرفين (ولصاحب المحطة إن كانت شكوى على محطته).
exports.onTicketCreated = onDocumentCreated(
    "tickets/{ticketId}",
    async (event) => {
      const t = event.data && event.data.data();
      if (!t) return;
      const data = {type: "ticket", ticketId: event.params.ticketId};
      const who = t.requesterType === "station_owner" ? "صاحب محطة" : "عميل";
      // المحادثة المباشرة: نص الرسالة نفسه أوضح من الموضوع الثابت.
      const chat = t.subject === "محادثة مع الإدارة" && !t.stationId;
      await sendToAdmins(
          chat ? `رسالة جديدة من ${t.customerName || who}` :
            `تذكرة دعم جديدة من ${t.customerName || who}`,
          short(chat ? t.body : (t.subject || t.body)),
          data,
      );
      if (t.ownerId && t.ownerId !== t.customerId) {
        await sendToUser(t.ownerId, "شكوى جديدة على محطتك", short(t.subject),
            data);
      }
    },
);

// رسالة جديدة في محادثة الدعم ← إشعار للطرف الآخر.
exports.onTicketMessage = onDocumentCreated(
    "tickets/{ticketId}/messages/{messageId}",
    async (event) => {
      const m = event.data && event.data.data();
      if (!m) return;
      const snap = await db.collection("tickets")
          .doc(event.params.ticketId).get();
      const t = snap.data();
      if (!t) return;
      // الدور من هوية الكاتب لا من حقل الرسالة: لا ينتحل أحد «الدعم».
      const isAdmin = m.senderId && (await db.collection("admins")
          .doc(m.senderId).get()).exists;
      const role = isAdmin ? "support" :
        (m.senderId === t.customerId ? "customer" : "owner");
      const body = short(m.body);
      const data = {type: "ticket", ticketId: event.params.ticketId};

      if (role === "support") {
        await sendToUser(t.customerId, "رد جديد من الدعم الفني", body, data);
      } else if (role === "owner") {
        await sendToUser(t.customerId,
            `ردّت ${t.stationName || "المحطة"} على شكواك`, body, data);
      } else {
        await sendToAdmins(`رسالة من ${t.customerName || "عميل"}`, body, data);
        if (t.ownerId && t.ownerId !== t.customerId) {
          await sendToUser(t.ownerId, "رسالة جديدة على شكوى محطتك", body,
              data);
        }
      }
    },
);
