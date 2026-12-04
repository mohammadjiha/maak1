// دوال غيث السحابية: إشعارات FCM للطرفين عند كل تغيّر مهم في الطلب (تعمل
// حتى لو كان التطبيق مغلقاً)، وإعادة حساب التقييم، وإلغاء الطلبات التي لم
// تردّ عليها المحطة في الوقت المحدد.
const {
  onDocumentCreated,
  onDocumentUpdated,
  onDocumentDeleted,
  onDocumentWritten,
} = require("firebase-functions/v2/firestore");
const {onSchedule} = require("firebase-functions/v2/scheduler");
const {onCall, HttpsError} = require("firebase-functions/v2/https");
const {setGlobalOptions} = require("firebase-functions/v2");
const {initializeApp} = require("firebase-admin/app");
const {getFirestore, FieldValue, Timestamp} = require("firebase-admin/firestore");
const {getMessaging} = require("firebase-admin/messaging");
const {getAuth} = require("firebase-admin/auth");
const {createHash} = require("crypto");

initializeApp();

// حد أعلى للنسخ لكل دالة حتى لا يتخطى النشر حصة الـ CPU في المنطقة.
setGlobalOptions({maxInstances: 10});
const db = getFirestore();

/** مدة انتظار رد المحطة قبل الإلغاء التلقائي. */
const PENDING_TIMEOUT_MIN = 30;

/**
 * حد الطلبات المفتوحة لكل عميل (rate limit). حساب واحد ما بيقدر يغرق
 * المحطات بطلبات وهمية: الطلب اللي بيتخطى الحد بينلغى فوراً قبل ما يوصل
 * إشعاره للمحطة.
 */
const MAX_PENDING_PER_CUSTOMER = 3;

/** حد ثاني للطلبات المتتالية بسرعة: كم طلب مسموح خلال نافذة قصيرة. */
const BURST_WINDOW_MIN = 10;
const MAX_ORDERS_PER_BURST = 5;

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

/** قناة أندرويد نفسها التي ينشئها التطبيق (أهمية عالية = إشعار منبثق). */
const ANDROID_CHANNEL = "maak_orders";

/**
 * حمولة FCM موحّدة: صوت وقناة عالية الأهمية على أندرويد وiOS، و[tag] يجعل
 * تكرار الحدث نفسه (إعادة محاولة الدالة) يستبدل الإشعار بدل أن يضيف آخر.
 */
function message(title, body, data, tag) {
  return {
    notification: {title, body},
    data,
    android: {
      priority: "high",
      notification: {
        channelId: ANDROID_CHANNEL,
        sound: "default",
        ...(tag ? {tag} : {}),
      },
    },
    apns: {
      headers: {"apns-priority": "10", ...(tag ? {"apns-collapse-id": tag} : {})},
      payload: {aps: {sound: "default"}},
    },
  };
}

const deadToken = (r) => {
  const code = r.error && r.error.code;
  return code === "messaging/registration-token-not-registered" ||
    code === "messaging/invalid-registration-token";
};

/**
 * يرسل إشعاراً لكل أجهزة المستخدم، ويحذف التوكنات المنتهية من ملفه.
 * [data] قيم نصية يقرأها التطبيق عند الضغط لفتح الشاشة الصحيحة؛ ونضيف لها
 * uid المستلم كي يتجاهلها التطبيق إن كان مسجّلاً بحساب آخر على الجهاز.
 */
async function sendToUser(uid, title, body, data = {}, tag) {
  if (!uid) return;
  // توكن مكرّر في المصفوفة كان سيُرسل الإشعار مرتين لنفس الجهاز.
  const tokens = [...new Set(await tokensForUser(uid))];
  if (!tokens.length) return;
  const res = await getMessaging().sendEachForMulticast({
    tokens,
    ...message(title, body, {...data, uid}, tag),
  });
  const dead = tokens.filter((_, i) => deadToken(res.responses[i]));
  if (dead.length) {
    await db.collection("users").doc(uid)
        .update({fcmTokens: FieldValue.arrayRemove(...dead)})
        .catch(() => {});
  }
}

/** يرسل إشعاراً لكل أجهزة المشرفين (adminTokens/{uid}.fcmTokens). */
async function sendToAdmins(title, body, data = {}, tag) {
  const snap = await db.collection("adminTokens").get();
  const owners = new Map(); // توكن ← وثيقته (بلا تكرار لنفس الجهاز)
  snap.forEach((doc) => {
    const list = doc.get("fcmTokens");
    if (!Array.isArray(list)) return;
    for (const t of list) owners.set(t, doc.ref);
  });
  const tokens = [...owners.keys()];
  if (!tokens.length) return;
  // admin: يميّز رسائل المشرف فيتجاهلها التطبيق إن لم يعد المشرف مسجّلاً.
  const res = await getMessaging().sendEachForMulticast({
    tokens,
    ...message(title, body, {...data, admin: "1"}, tag),
  });
  await Promise.all(tokens
      .filter((_, i) => deadToken(res.responses[i]))
      .map((t) => owners.get(t)
          .update({fcmTokens: FieldValue.arrayRemove(t)})
          .catch(() => {})));
}

// توكن جهاز سُجّل لمستخدم ← نحذفه من أي حساب آخر كان عليه. جهاز واحد يتبع
// آخر من سجّل الدخول عليه فقط، فلا تصل إشعارات حساب قديم لمستخدم جديد
// (خروج بلا إنترنت، أو نسخة قديمة من التطبيق لم تكن تحذف التوكن).
exports.onUserTokensChanged = onDocumentWritten("users/{uid}", async (event) => {
  const before = (event.data.before && event.data.before.get("fcmTokens")) || [];
  const after = (event.data.after && event.data.after.get("fcmTokens")) || [];
  const added = after.filter((t) => !before.includes(t));
  for (const token of added) {
    const others = await db.collection("users")
        .where("fcmTokens", "array-contains", token).get();
    await Promise.all(others.docs
        .filter((d) => d.id !== event.params.uid)
        .map((d) => d.ref
            .update({fcmTokens: FieldValue.arrayRemove(token)})
            .catch(() => {})));
  }
});

const num = (o) => o.orderNumber || "";
const reasonSuffix = (o) => (o.cancelReason ? ` — ${o.cancelReason}` : "");

/** بيانات فتح الطلب عند الضغط على إشعاره. */
const orderData = (orderId) => ({type: "order", orderId});

// طلب جديد ← إشعار لصاحب المحطة.
exports.onNewOrder = onDocumentCreated("orders/{orderId}", async (event) => {
  const order = event.data && event.data.data();
  if (!order || !order.stationId || order.isTest) return;
  const {orderId} = event.params;
  const limited = await enforceOrderRateLimit(event.data.ref, order);
  if (limited) return;
  const ownerId = await stationOwner(order.stationId);
  const total = Number(order.total || 0).toFixed(2);
  const who = order.customerName ? ` من ${order.customerName}` : "";
  await sendToUser(ownerId, "طلب جديد",
      `طلب ${num(order)}${who} بقيمة ${total} د.أ — بانتظار قبولك`,
      orderData(orderId), `order_${orderId}_new`);
});

/**
 * يلغي الطلب الجديد إن تخطى العميل حد الطلبات المفتوحة أو حد الطلبات
 * المتتالية. يعيد true إن أُلغي الطلب.
 *
 * الاستعلام بحقل مساواة واحد (customerId) فلا يحتاج فهرساً مركّباً، والفلترة
 * بالحالة والوقت هنا.
 */
async function enforceOrderRateLimit(ref, order) {
  const customerId = order.customerId;
  if (!customerId) return false;
  // طلبات المشرف (لوحة الإدارة) لا تخضع للحد.
  if ((await db.collection("admins").doc(customerId).get()).exists) {
    return false;
  }
  const snap = await db.collection("orders")
      .where("customerId", "==", customerId).get();
  const since = Date.now() - BURST_WINDOW_MIN * 60 * 1000;
  let pending = 0;
  let recent = 0;
  snap.forEach((doc) => {
    const o = doc.data();
    if (o.isTest) return;
    if (o.status === "pending") pending++;
    const created = o.serverCreatedAt instanceof Timestamp ?
      o.serverCreatedAt.toMillis() :
      Date.parse(o.createdAt || "");
    if (created && created >= since) recent++;
  });
  let reason = null;
  if (pending > MAX_PENDING_PER_CUSTOMER) {
    reason = `عندك ${MAX_PENDING_PER_CUSTOMER} طلبات بانتظار رد المحطات. ` +
      "استنى رد عليهم أو ألغِ واحد قبل طلب جديد.";
  } else if (recent > MAX_ORDERS_PER_BURST) {
    reason = `طلبات كثيرة خلال ${BURST_WINDOW_MIN} دقائق. جرّب بعد شوي.`;
  }
  if (!reason) return false;
  const nowIso = new Date().toISOString();
  try {
    // فقط إن بقي الطلب «قيد المراجعة» (ما قبلته محطة بنفس اللحظة).
    await db.runTransaction(async (tx) => {
      const cur = await tx.get(ref);
      if (!cur.exists || cur.get("status") !== "pending") return;
      tx.update(ref, {
        status: "cancelled",
        cancelledBy: "system",
        cancelReason: reason,
        rateLimited: true,
        statusUpdatedAt: nowIso,
        statusHistory: FieldValue.arrayUnion(
            {status: "cancelled", at: nowIso}),
      });
    });
  } catch (error) {
    console.error("rate limit cancel failed", ref.path, error);
    return false;
  }
  console.warn("order rate limited", {customerId, order: ref.id, reason});
  return true;
}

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

// تغيّر الطلب ← إشعار للطرف المعني: كل تغيّر حالة، وتعديل العميل لطلبه.
exports.onOrderStatusChange = onDocumentUpdated(
    "orders/{orderId}",
    async (event) => {
      const before = event.data && event.data.before.data();
      const o = event.data && event.data.after.data();
      if (!before || !o || o.isTest) return;
      const {orderId} = event.params;
      const data = orderData(orderId);
      const tag = `order_${orderId}_${o.status}`;

      // عدّل العميل طلبه وهو ما يزال بانتظار القبول (الأصناف/العنوان/…).
      if (before.status === o.status) {
        if (o.status !== "pending" || !o.editedAt ||
            o.editedAt === before.editedAt) {
          return;
        }
        const total = Number(o.total || 0).toFixed(2);
        return sendToUser(await stationOwner(o.stationId),
            "عدّل العميل طلبه",
            `${o.customerName || "العميل"} عدّل الطلب ${num(o)} — ` +
            `القيمة الآن ${total} د.أ`,
            data, `order_${orderId}_edit_${o.editedAt}`);
      }

      const station = o.stationName || "المحطة";
      const toCustomer = (title, body) =>
        sendToUser(o.customerId, title, body, data, tag);
      const toOwner = async (title, body) =>
        sendToUser(await stationOwner(o.stationId), title, body, data, tag);

      switch (o.status) {
        case "preparing":
          return toCustomer("قُبل طلبك",
              `محطة ${station} قبلت طلبك ${num(o)} وبدأت تجهيزه`);
        case "onTheWay":
          return toCustomer("طلبك في الطريق",
              "مندوب التوصيل في الطريق إليك — تابعه على الخريطة");
        case "arrived":
          return toCustomer("وصل مندوب التوصيل",
              "أكّد استلامك للطلب من التطبيق");
        case "delivered":
          // من أكّد الاستلام لا يحتاج إشعاراً؛ نبلّغ الطرف الآخر.
          if (o.deliveredBy === "station") {
            return toCustomer("تم توصيل طلبك",
                `أكّدت محطة ${station} تسليم الطلب ${num(o)}`);
          }
          return toOwner("أكّد العميل الاستلام", `اكتمل الطلب ${num(o)}`);
        case "cancelled":
          if (o.cancelledBy === "customer") {
            return toOwner("ألغى العميل طلبه",
                `أُلغي الطلب ${num(o)} من العميل${reasonSuffix(o)}`);
          }
          if (o.cancelledBy === "system" && o.rateLimited) {
            // المحطة ما وصلها إشعار الطلب أصلاً، فما في داعي نبلّغها.
            return toCustomer("ما انبعت طلبك", o.cancelReason || "");
          }
          if (o.cancelledBy === "system") {
            await toOwner("أُلغي طلب تلقائياً",
                `لم يُقبل الطلب ${num(o)} خلال ${PENDING_TIMEOUT_MIN} دقيقة`);
            return toCustomer("أُلغي طلبك",
                `لم تردّ محطة ${station} في الوقت المحدد — جرّب محطة أخرى`);
          }
          if (o.cancelledBy === "admin") {
            await toOwner("ألغت الإدارة طلباً",
                `أُلغي الطلب ${num(o)}${reasonSuffix(o)}`);
            return toCustomer("أُلغي طلبك",
                `ألغت إدارة غيث الطلب ${num(o)}${reasonSuffix(o)}`);
          }
          return toCustomer("أُلغي طلبك",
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

// رسالة في محادثة طلب ← إشعار للطرف الآخر (العميل، أو المحطة ومندوبها).
exports.onOrderMessage = onDocumentCreated(
    "orders/{orderId}/messages/{messageId}",
    async (event) => {
      const m = event.data && event.data.data();
      if (!m) return;
      const {orderId, messageId} = event.params;
      const snap = await db.collection("orders").doc(orderId).get();
      const o = snap.data();
      if (!o || o.isTest) return;
      const body = short(m.text);
      const data = {
        type: "orderChat",
        orderId,
        thread: `orders/${orderId}/messages`,
      };
      const tag = `msg_${messageId}`;
      const ownerId = await stationOwner(o.stationId);
      if (m.senderId === o.customerId) {
        if (ownerId === o.customerId) return;
        return sendToUser(ownerId,
            `رسالة من ${o.customerName || "العميل"} — طلب ${num(o)}`, body,
            data, tag);
      }
      // المندوب يستخدم حساب المحطة: أثناء التوصيل الرسالة منه.
      const fromDriver = ["onTheWay", "arrived"].includes(o.status);
      return sendToUser(o.customerId,
          fromDriver ? "رسالة من مندوب التوصيل" :
            `رسالة من محطة ${o.stationName || ""}`.trim(),
          body, data, tag);
    },
);

// رسالة في محادثة عامة مع محطة ← إشعار للطرف الآخر.
exports.onStationChatMessage = onDocumentCreated(
    "stations/{stationId}/customerChats/{customerId}/messages/{messageId}",
    async (event) => {
      const m = event.data && event.data.data();
      if (!m) return;
      const {stationId, customerId, messageId} = event.params;
      const body = short(m.text);
      const thread =
        `stations/${stationId}/customerChats/${customerId}/messages`;
      const tag = `msg_${messageId}`;
      const station = await db.collection("stations").doc(stationId).get();
      const stationName = station.get("name") || "";
      if (m.senderId === customerId) {
        const ownerId = station.get("ownerId");
        if (!ownerId || ownerId === customerId) return;
        const chat = await db.doc(
            `stations/${stationId}/customerChats/${customerId}`).get();
        const name = chat.get("customerName") || "عميل";
        return sendToUser(ownerId, `رسالة جديدة من ${name}`, body,
            {type: "stationChat", stationId, customerId, name, thread}, tag);
      }
      return sendToUser(customerId,
          `رسالة من محطة ${stationName}`.trim(), body,
          {type: "stationChat", stationId, customerId,
            name: `محطة ${stationName}`.trim(), thread}, tag);
    },
);

// ـــــــــ الإدارة: طلبات تحتاج قراراً، ونتيجة القرار لصاحبها ـــــــــ

/** بيانات فتح قسم في لوحة المشرف (وتفصيله إن وُجد) عند الضغط. */
const adminData = (section, id = "") => ({type: "admin", section, id});

// محطة جديدة ← طلب توثيق بانتظار مراجعة المشرف.
exports.onStationCreated = onDocumentCreated(
    "stations/{stationId}",
    async (event) => {
      const st = event.data && event.data.data();
      if (!st || st.isVerified) return;
      const {stationId} = event.params;
      await sendToAdmins("طلب توثيق محطة جديد",
          `${st.name || "محطة جديدة"} بانتظار مراجعتك`,
          adminData("kyc", stationId), `kyc_${stationId}_new`);
    },
);

const KYC_DOCS = ["idImageUrl", "licensePdfUrl"];
const reviewMessages = {
  approved: ["تم توثيق محطتك", "وافقت إدارة غيث على محطتك، صارت ظاهرة للعملاء"],
  rejected: ["رُفض طلب توثيق محطتك", "افتح التطبيق لمعرفة السبب"],
  need_docs: ["الإدارة تطلب مستندات إضافية", "افتح التطبيق لمعرفة المطلوب"],
};

// تغيّر المحطة ← قرار المشرف يصل صاحبها، ومستندات جديدة من صاحب محطة غير
// موثّقة تصل المشرفين (كي لا يبقى طلب «أرسل مستندات» معلّقاً بلا علم أحد).
exports.onStationUpdated = onDocumentUpdated(
    "stations/{stationId}",
    async (event) => {
      const before = event.data && event.data.before.data();
      const st = event.data && event.data.after.data();
      if (!before || !st) return;
      const {stationId} = event.params;

      if (st.reviewStatus !== before.reviewStatus &&
          reviewMessages[st.reviewStatus]) {
        const [title, body] = reviewMessages[st.reviewStatus];
        const note = st.reviewNote ? ` — ${short(st.reviewNote)}` : "";
        await sendToUser(st.ownerId, title,
            st.reviewStatus === "approved" ? body : `${body}${note}`, {},
            `review_${stationId}_${st.reviewStatus}`);
      }

      // نسخ قديمة من التطبيق كانت تكتب المستندات على وثيقة المحطة نفسها.
      const newDocs = KYC_DOCS.some((k) => st[k] && st[k] !== before[k]);
      if (newDocs) await notifyKycDocs(stationId, st, st);
    },
);

/** يبلّغ المشرفين بمستندات توثيق جديدة من محطة لم تُوثَّق بعد. */
async function notifyKycDocs(stationId, st, docs) {
  if (!st || st.isVerified || st.blocked) return;
  await sendToAdmins("مستندات توثيق جديدة",
      `أرسلت ${st.name || "محطة"} مستندات للمراجعة`,
      adminData("kyc", stationId),
      `kyc_${stationId}_` + createHash("sha1")
          .update(KYC_DOCS.map((k) => docs[k] || "").join("|"))
          .digest("hex").slice(0, 12));
}

// مستندات التوثيق في الوثيقة الخاصة stations/{id}/private/kyc (لا يقرأها
// إلا صاحب المحطة والمشرف) ← إشعار المشرفين بالمستند الجديد.
exports.onStationKycDocs = onDocumentWritten(
    "stations/{stationId}/private/kyc",
    async (event) => {
      const before = (event.data.before && event.data.before.data()) || {};
      const after = event.data.after && event.data.after.data();
      if (!after) return;
      if (!KYC_DOCS.some((k) => after[k] && after[k] !== before[k])) return;
      const {stationId} = event.params;
      const st = (await db.collection("stations").doc(stationId).get()).data();
      await notifyKycDocs(stationId, st, after);
    },
);

const walletLabel = (r) => (r.type === "withdraw" ? "سحب" : "إيداع");
const money = (r) => `${Number(r.amount || 0).toFixed(2)} د.أ`;

// طلب إيداع/سحب جديد ← المشرفون.
exports.onWalletRequestCreated = onDocumentCreated(
    "walletRequests/{reqId}",
    async (event) => {
      const r = event.data && event.data.data();
      if (!r || r.status !== "pending") return;
      const user = await db.collection("users").doc(r.uid || "-").get();
      const name = user.get("fullName") || "مستخدم";
      await sendToAdmins(`طلب ${walletLabel(r)} جديد`,
          `${name} — ${money(r)}`,
          adminData("payments"), `wallet_${event.params.reqId}`);
    },
);

// قرار المشرف على طلب المحفظة ← صاحب الطلب.
exports.onWalletRequestUpdated = onDocumentUpdated(
    "walletRequests/{reqId}",
    async (event) => {
      const before = event.data && event.data.before.data();
      const r = event.data && event.data.after.data();
      if (!before || !r || before.status === r.status) return;
      const tag = `wallet_${event.params.reqId}_${r.status}`;
      if (r.status === "approved") {
        return sendToUser(r.uid, `تمت الموافقة على طلب ال${walletLabel(r)}`,
            `${money(r)} — تحقّق من محفظتك`, {}, tag);
      }
      if (r.status === "rejected") {
        return sendToUser(r.uid, `رُفض طلب ال${walletLabel(r)}`,
            `${money(r)} — تواصل مع الدعم للاستفسار`, {}, tag);
      }
    },
);

// تجربة مجانية فعّلها المشرف ← صاحب المحطة.
exports.onTrialActivated = onDocumentCreated(
    "subscriptions/{subId}",
    async (event) => {
      const sub = event.data && event.data.data();
      if (!sub || !sub.isTrial) return;
      const days = sub.durationDays ? ` لمدة ${sub.durationDays} يوم` : "";
      await sendToUser(sub.ownerId, "تفعّلت التجربة المجانية لمحطتك 🎁",
          `اشتراكك مجاني${days} من إدارة غيث`, {},
          `trial_${event.params.subId}`);
    },
);

// بلاغ جديد على محتوى ← المشرفون.
exports.onReportCreated = onDocumentCreated(
    "reports/{reportId}",
    async (event) => {
      const r = event.data && event.data.data();
      if (!r) return;
      await sendToAdmins("بلاغ جديد",
          short(`${r.targetName ? `${r.targetName}: ` : ""}${r.reason || ""}`),
          adminData("reports", event.params.reportId),
          `report_${event.params.reportId}`);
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
          data, `ticket_${event.params.ticketId}_new`,
      );
      if (t.ownerId && t.ownerId !== t.customerId) {
        await sendToUser(t.ownerId, "شكوى جديدة على محطتك", short(t.subject),
            data, `ticket_${event.params.ticketId}_new`);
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
      const tag = `msg_${event.params.messageId}`;

      if (role === "support") {
        await sendToUser(t.customerId, "رد جديد من الدعم الفني", body, data,
            tag);
      } else if (role === "owner") {
        await sendToUser(t.customerId,
            `ردّت ${t.stationName || "المحطة"} على شكواك`, body, data, tag);
      } else {
        await sendToAdmins(`رسالة من ${t.customerName || "عميل"}`, body, data,
            tag);
        if (t.ownerId && t.ownerId !== t.customerId) {
          await sendToUser(t.ownerId, "رسالة جديدة على شكوى محطتك", body,
              data, tag);
        }
      }
    },
);

// ـــــــــ كلمة المرور من لوحة المشرف ـــــــــ

// إدارة دخول مستخدم بكلمة المرور (للمشرف وحده): معرفة حالة حساب الدخول،
// توليد رابط إعادة تعيين يبعته المشرف للمستخدم بنفسه (واتساب مثلاً)، أو تعيين
// كلمة مرور جديدة مباشرة. يحتاج Admin SDK فلا يُنفَّذ من التطبيق.
exports.adminPasswordAction = onCall(async (request) => {
  const caller = request.auth && request.auth.uid;
  if (!caller || !(await db.collection("admins").doc(caller).get()).exists) {
    throw new HttpsError("permission-denied", "هذا الإجراء للمشرف فقط.");
  }
  const {uid, action, password} = request.data || {};
  if (typeof uid !== "string" || !uid) {
    throw new HttpsError("invalid-argument", "معرّف المستخدم ناقص.");
  }

  let user;
  try {
    user = await getAuth().getUser(uid);
  } catch (e) {
    throw new HttpsError("not-found",
        "ما في حساب دخول لهذا المستخدم (يمكن انحذف من Firebase Authentication).");
  }
  const email = user.email || "";
  const hasPassword = user.providerData.some((p) => p.providerId === "password");

  if (action === "status") {
    return {email, hasPassword, phone: user.phoneNumber || ""};
  }
  if (!email) {
    throw new HttpsError("failed-precondition",
        "هذا الحساب بيدخل برقم الجوال وما إله بريد، فما في كلمة مرور.");
  }
  if (action === "link") {
    const link = await getAuth().generatePasswordResetLink(email);
    return {email, link};
  }
  if (action === "set") {
    if (typeof password !== "string" || password.length < 6 ||
        password.length > 128) {
      throw new HttpsError("invalid-argument",
          "كلمة المرور لازم تكون 6 أحرف على الأقل.");
    }
    await getAuth().updateUser(uid, {password});
    return {email, ok: true};
  }
  throw new HttpsError("invalid-argument", "إجراء غير معروف.");
});
