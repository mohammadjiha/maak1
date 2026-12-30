// ==== purge-core:start ====
// الحذف النهائي لحساب في غيث (نسخة الويب): نفس خطوات التطبيق في
// lib/src/features/profile/data/account_purge.dart. تستعملها صفحة الحذف على
// الويب (صاحب الحساب) ولوحة المشرف admin.html (نسخة مطابقة حرفياً بين
// علامتي purge-core، ويفحص تطابقها tool/rules_test/purge_test.mjs).
//
// يُحذف: الملف الشخصي والعناوين والتنبيهات وطرق الدفع المحفوظة والمحادثات
// وتذاكر الدعم والصور ومنتجات المحطة ووثائق توثيقها.
// يبقى بلا بيانات شخصية: الطلبات المنتهية (المبالغ والتواريخ)، التقييمات
// (الرقم فقط)، وثيقة المحطة (مقفلة ومخفية)، المحفظة وطلبات الإيداع والسحب
// والتسويات والاشتراكات.
const GhaithPurge = (() => {
  const CLOSED = ['delivered', 'cancelled'];
  const FV = () => firebase.firestore.FieldValue;
  const CUSTOMER_ORDER = {customerName: '', addressPhone: '', addressSummary: '',
    addressLandmark: '', addressLabel: '', note: '', location: null,
    driverLocation: null, customerDeleted: true};
  const STATION_ORDER = {driverName: '', driverPhone: '', driverImageUrl: '',
    driverLocation: null, stationDeleted: true};

  class Blocked extends Error {}

  async function deleteAll(db, query) {
    for (;;) {
      const page = await query.limit(300).get();
      if (page.empty) return;
      const batch = db.batch();
      page.docs.forEach((d) => batch.delete(d.ref));
      await batch.commit();
      if (page.size < 300) return;
    }
  }

  async function deleteFolder(storage, path) {
    if (!storage) return;
    try {
      const list = await storage.ref(path).listAll();
      for (const item of list.items) await item.delete();
    } catch (e) {
      if (e.code !== 'storage/object-not-found' && e.code !== 'storage/unauthorized') throw e;
    }
  }

  /** طلبات لم تنتهِ: لا يُحذف الحساب وعليه طلب مفتوح. */
  async function ensureNoOpenOrders(db, uid, stationId) {
    const mine = await db.collection('orders').where('customerId', '==', uid).get();
    if (mine.docs.some((d) => !CLOSED.includes(d.get('status')))) {
      throw new Blocked('في طلب لسا ما خلص على هذا الحساب. لازم يُستلم أو يُلغى أولاً، وبعدها يُحذف الحساب.');
    }
    if (!stationId) return;
    const st = await db.collection('orders').where('stationId', '==', stationId).get();
    if (st.docs.some((d) => !CLOSED.includes(d.get('status')))) {
      throw new Blocked('في طلبات مفتوحة على المحطة. لازم تُسلَّم أو تُلغى أولاً، وبعدها يُحذف الحساب.');
    }
  }

  /** العمولة غير المسدّدة: المبيعات الموصّلة × النسبة − التسويات. */
  async function unpaidCommission(db, ownerId, stationId) {
    const station = await db.collection('stations').doc(stationId).get();
    const orders = await db.collection('orders').where('stationId', '==', stationId).get();
    // النسبة: نسبة المحطة (> 0) وإلا نسبة المنصّة وإلا 10% — نفس التطبيق.
    let rate = 0.10;
    const own = station.get('commissionRate');
    if (typeof own === 'number' && own > 0 && own <= 1) {
      rate = own;
    } else {
      const pct = (await db.collection('config').doc('platform').get()).get('commissionRate');
      if (typeof pct === 'number' && pct > 0 && pct <= 100) rate = pct / 100;
    }
    // عمولة كل طلب موصَّل من لقطته وقت التسليم (commissionAmount)، وإلا
    // إجماليه × النسبة الحالية. الطلبات التجريبية لا تُحسب.
    const commission = orders.docs
      .filter((d) => d.get('status') === 'delivered' && !d.get('isTest'))
      .reduce((s, d) => {
        const snap = d.get('commissionAmount');
        return s + (typeof snap === 'number' && isFinite(snap) ? snap : (Number(d.get('total')) || 0) * rate);
      }, 0);
    const settlements = await db.collection('settlements').where('ownerId', '==', ownerId).get();
    const collected = settlements.docs.reduce((s, d) => s + (Number(d.get('amount')) || 0), 0);
    return Math.max(0, commission - collected);
  }

  /** شاهد الحذف: أول خطوة، وبعدها لا رجعة ولا دخول. */
  async function markDeleted(db, uid, {byAdmin, accountType, stationId}) {
    const ref = db.collection('deletedAccounts').doc(uid);
    if ((await ref.get()).exists) return;
    const data = {by: byAdmin ? 'admin' : 'self', accountType,
      requestedAt: FV().serverTimestamp()};
    if (stationId) data.stationId = stationId;
    await ref.set(data);
  }

  async function purgeStation(db, stationId) {
    const station = db.collection('stations').doc(stationId);
    const snap = await station.get();
    if (!snap.exists) return;
    const orders = await db.collection('orders').where('stationId', '==', stationId).get();
    for (const o of orders.docs) {
      await deleteAll(db, o.ref.collection('messages'));
      if (o.get('stationDeleted') !== true && CLOSED.includes(o.get('status'))) {
        await o.ref.update(STATION_ORDER);
      }
    }
    const chats = await station.collection('customerChats').get();
    for (const c of chats.docs) {
      await deleteAll(db, c.ref.collection('messages'));
      await c.ref.delete();
    }
    await deleteAll(db, station.collection('products'));
    await deleteAll(db, station.collection('private'));
    if (snap.get('deleted') !== true) {
      await station.update({deleted: true, deletedAt: FV().serverTimestamp(),
        isOpen: false, phone: '', address: '', description: '', imageUrl: '',
        logoUrl: '', location: null});
    }
  }

  /** يمسح بيانات الحساب. آمن للتكرار: كل خطوة تتخطى ما مُسح. */
  async function purge(db, storage, uid, stationId) {
    const stations = await db.collection('stations').get();
    if (!stationId) {
      const own = stations.docs.find((d) => d.get('ownerId') === uid);
      stationId = own ? own.id : null;
    }
    const orders = await db.collection('orders').where('customerId', '==', uid).get();
    for (const o of orders.docs) {
      await deleteAll(db, o.ref.collection('messages'));
      if (o.get('customerDeleted') !== true && CLOSED.includes(o.get('status'))) {
        await o.ref.update(CUSTOMER_ORDER);
      }
    }
    for (const s of stations.docs) {
      const chat = s.ref.collection('customerChats').doc(uid);
      if ((await chat.get()).exists) {
        await deleteAll(db, chat.collection('messages'));
        await chat.delete();
      }
      const reviews = await s.ref.collection('reviews').where('authorId', '==', uid).get();
      for (const r of reviews.docs) {
        if (r.get('authorDeleted') === true) continue;
        await r.ref.update({authorName: '', authorPhotoUrl: '', comment: '', authorDeleted: true});
      }
    }
    const tickets = await db.collection('tickets').where('customerId', '==', uid).get();
    for (const t of tickets.docs) {
      await deleteAll(db, t.ref.collection('messages'));
      await t.ref.delete();
    }
    if (stationId) await purgeStation(db, stationId);
    for (const p of [`users/${uid}/avatar`, `stations/${uid}/kyc`, `stations/${uid}`, `products/${uid}`]) {
      await deleteFolder(storage, p);
    }
    const user = db.collection('users').doc(uid);
    for (const sub of ['addresses', 'alerts', 'paymentMethods']) {
      await deleteAll(db, user.collection(sub));
    }
    if ((await user.get()).exists) await user.delete();
    await db.collection('deletedAccounts').doc(uid).update({purgedAt: FV().serverTimestamp()});
  }

  return {Blocked, ensureNoOpenOrders, unpaidCommission, markDeleted, purge};
})();
// ==== purge-core:end ====
