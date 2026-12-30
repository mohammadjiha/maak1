// اختبارات قواعد Firestore لدورة الطلب والتوصيل والتتبّع والمحادثات والدعم.
//
// تشغيل (يحتاج Java و firebase-tools):
//   cd test/rules && npm install
//   npx firebase emulators:exec --only firestore --project demo-ghaith \
//     --config ../../firebase.json "node --test delivery_rules.test.cjs"
//
// كل اختبار سلبي يتأكد أن القواعد ترفض العملية، والإيجابي أنها تسمح بها.

const {test, before, after, beforeEach} = require("node:test");
const fs = require("node:fs");
const path = require("node:path");
const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require("@firebase/rules-unit-testing");
const {
  doc, getDoc, setDoc, updateDoc, addDoc, collection, deleteField,
  serverTimestamp,
} = require("firebase/firestore");

let env;

const STATION_LOC = {lat: 31.95, lng: 35.91};

function customer(uid) {
  return env.authenticatedContext(uid, {email: `${uid}@t.io`, email_verified: true})
      .firestore();
}

const baseOrder = (over = {}) => ({
  orderNumber: "GH-1",
  customerId: "c1",
  customerName: "C1",
  stationId: "s1",
  stationName: "S1",
  items: [{productId: "p1", name: "ماء", price: 2, quantity: 2}],
  statusHistory: [{status: "pending", at: "2026-01-01T00:00:00Z"}],
  deliveryFee: 1,
  subtotal: 4,
  total: 5,
  status: "pending",
  addressLabel: "المنزل",
  addressSummary: "عمّان",
  addressPhone: "0790000000",
  location: {lat: 31.97, lng: 35.93},
  discount: 0,
  note: "",
  paymentMethod: "cash",
  createdAt: "2026-01-01T00:00:00Z",
  ...over,
});

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-ghaith",
    firestore: {
      rules: fs.readFileSync(
          path.join(__dirname, "..", "..", "firestore.rules"), "utf8"),
    },
  });
});

after(async () => env && env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const profile = (type) => ({
      fullName: "Test User", accountType: type, city: "عمّان", region: "x",
    });
    for (const c of ["c1", "c2", "c3"]) {
      await setDoc(doc(db, "users", c), profile("customer"));
    }
    for (const o of ["o1", "o2"]) {
      await setDoc(doc(db, "users", o), profile("station_owner"));
    }
    await setDoc(doc(db, "users", "a1"), profile("customer"));
    await setDoc(doc(db, "admins", "a1"), {role: "super"});
    for (const [s, o] of [["s1", "o1"], ["s2", "o2"]]) {
      await setDoc(doc(db, "stations", s), {
        ownerId: o, name: s, isVerified: true, isOpen: true, deliveryFee: 1,
        minOrderGallons: 1, location: STATION_LOC,
      });
      await setDoc(doc(db, "stations", s, "products", "p1"),
          {price: 2, published: true, isAvailable: true});
    }
    // ord1: عميل 1، محطة 1، في الطريق، التالي في الجولة.
    await setDoc(doc(db, "orders", "ord1"), baseOrder({
      status: "onTheWay", tripStopsBefore: 0,
      stationLocation: STATION_LOC,
    }));
    // ord2: عميل 2، نفس المحطة ونفس الجولة، بعده توصيلة.
    await setDoc(doc(db, "orders", "ord2"), baseOrder({
      customerId: "c2", status: "onTheWay", tripStopsBefore: 1,
    }));
    // ord3: عميل 3، المحطة 2، بانتظار القبول.
    await setDoc(doc(db, "orders", "ord3"),
        baseOrder({customerId: "c3", stationId: "s2"}));
    // منتهية.
    await setDoc(doc(db, "orders", "done"), baseOrder({
      status: "delivered", deliveredBy: "customer",
    }));
    await setDoc(doc(db, "orders", "canc"), baseOrder({
      status: "cancelled", cancelledBy: "customer",
    }));
    // شكوى من العميل 1 على المحطة 1 (مشاركة مع المحطة) وتذكرة دعم خاصة.
    await setDoc(doc(db, "tickets", "tShared"), {
      customerId: "c1", ownerId: "o1", stationId: "s1", status: "open",
      lastSenderRole: "customer", subject: "x", body: "y",
    });
    await setDoc(doc(db, "tickets", "tPrivate"), {
      customerId: "c1", ownerId: "", stationId: "s1", status: "open",
      lastSenderRole: "customer", subject: "x", body: "y",
    });
    await setDoc(doc(db, "stations", "s1", "customerChats", "c1"),
        {lastText: "hi", customerName: "C1"});
  });
});

// ـــــ عزل الطلبات ـــــ

test("عميل لا يقرأ طلب عميل آخر", async () => {
  await assertFails(getDoc(doc(customer("c2"), "orders", "ord1")));
});

test("العميل يقرأ طلبه", async () => {
  await assertSucceeds(getDoc(doc(customer("c1"), "orders", "ord1")));
});

test("محطة لا تقرأ طلب محطة أخرى", async () => {
  await assertFails(getDoc(doc(customer("o2"), "orders", "ord1")));
});

test("مستخدم غير مسجّل لا يقرأ أي طلب", async () => {
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(),
      "orders", "ord1")));
});

// ـــــ صلاحيات العميل على الطلب ـــــ

test("العميل لا يعلن التسليم بنفسه من «في الطريق»", async () => {
  await assertFails(updateDoc(doc(customer("c1"), "orders", "ord1"), {
    status: "delivered", deliveredBy: "customer",
  }));
});

test("العميل لا يعلّم طلبه مدفوعاً ولا يغيّر مبلغه", async () => {
  await assertFails(updateDoc(doc(customer("c1"), "orders", "ord1"),
      {paymentStatus: "paid"}));
  await assertFails(updateDoc(doc(customer("c1"), "orders", "ord1"),
      {total: 0.5}));
});

test("العميل لا يكتب موقع المندوب", async () => {
  await assertFails(updateDoc(doc(customer("c1"), "orders", "ord1"), {
    driverLocation: {lat: 1, lng: 1},
  }));
});

test("مستخدم غريب لا يكتب موقع المندوب", async () => {
  await assertFails(updateDoc(doc(customer("c3"), "orders", "ord1"), {
    driverLocation: {lat: 1, lng: 1},
  }));
});

test("العميل لا ينشئ طلباً بموقع مندوب مختلَق", async () => {
  await assertFails(setDoc(doc(customer("c1"), "orders", "new1"), {
    ...baseOrder(),
    serverCreatedAt: serverTimestamp(),
    driverLocation: {lat: 31.95, lng: 35.91},
  }));
});

// فجوة معروفة: مطابقة موقع المحطة تتجاوز حد تعابير الطلب الكبير، والتطبيق ينسخه.
test("فجوة معروفة: موقع محطة مزوّر عند الإنشاء تقبله القواعد", async () => {
  await assertSucceeds(setDoc(doc(customer("c1"), "orders", "new2"), {
    ...baseOrder(),
    serverCreatedAt: serverTimestamp(),
    stationLocation: {lat: 0.5, lng: 0.5},
  }));
});

test("العميل ينشئ طلباً صحيحاً بموقع المحطة الحقيقي", async () => {
  await assertSucceeds(setDoc(doc(customer("c1"), "orders", "new3"), {
    ...baseOrder(),
    serverCreatedAt: serverTimestamp(),
    stationLocation: STATION_LOC,
  }));
});

// ـــــ إحداثيات المحطة ثابتة ـــــ

test("العميل لا يغيّر موقع المحطة", async () => {
  await assertFails(updateDoc(doc(customer("c1"), "stations", "s1"),
      {location: {lat: 0, lng: 0}}));
});

test("صاحب محطة لا يغيّر موقع محطة غيره", async () => {
  await assertFails(updateDoc(doc(customer("o2"), "stations", "s1"),
      {location: {lat: 0, lng: 0}}));
});

test("لا أحد غير المشرف يغيّر موقع المحطة المنسوخ في الطلب", async () => {
  await assertFails(updateDoc(doc(customer("o1"), "orders", "ord1"),
      {stationLocation: {lat: 0, lng: 0}}));
});

// ـــــ صاحب المحطة (المندوب حالياً) ـــــ

test("صاحب المحطة لا يغيّر مبلغ الطلب", async () => {
  await assertFails(updateDoc(doc(customer("o1"), "orders", "ord1"),
      {total: 1}));
});

test("صاحب المحطة يبثّ موقعه لطلب هو التالي في الجولة", async () => {
  await assertSucceeds(updateDoc(doc(customer("o1"), "orders", "ord1"), {
    driverLocation: {lat: 31.96, lng: 35.92},
    driverLocationAt: serverTimestamp(),
  }));
});

test("لا يُبثّ موقع المندوب لعميل قبله توصيلات (خصوصية الجولة)", async () => {
  await assertFails(updateDoc(doc(customer("o1"), "orders", "ord2"), {
    driverLocation: {lat: 31.96, lng: 35.92},
  }));
});

test("لا يُبثّ موقع المندوب لطلب مُسلَّم", async () => {
  await assertFails(updateDoc(doc(customer("o1"), "orders", "done"), {
    driverLocation: {lat: 31.96, lng: 35.92},
  }));
});

test("لا يُبثّ موقع المندوب لطلب لم يخرج للتوصيل", async () => {
  await env.withSecurityRulesDisabled((ctx) => updateDoc(
      doc(ctx.firestore(), "orders", "ord1"), {status: "ready"}));
  await assertFails(updateDoc(doc(customer("o1"), "orders", "ord1"), {
    driverLocation: {lat: 31.96, lng: 35.92},
  }));
});

test("مسح موقع المندوب مسموح دائماً لصاحب المحطة", async () => {
  await assertSucceeds(updateDoc(doc(customer("o1"), "orders", "done"), {
    driverLocation: deleteField(),
  }));
});

test("صاحب المحطة لا يعيد كتابة من ألغى طلباً منتهياً", async () => {
  await assertFails(updateDoc(doc(customer("o1"), "orders", "canc"),
      {cancelledBy: "station"}));
});

test("صاحب المحطة لا يغيّر من أكّد التسليم بعد انتهاء الطلب", async () => {
  await assertFails(updateDoc(doc(customer("o1"), "orders", "done"),
      {deliveredBy: "station"}));
});

test("صاحب المحطة لا يقفز من «في الطريق» إلى «تم التوصيل»", async () => {
  await assertFails(updateDoc(doc(customer("o1"), "orders", "ord1"), {
    status: "delivered", deliveredBy: "station",
  }));
});

test("صاحب المحطة لا يحيي طلباً ملغى", async () => {
  await assertFails(updateDoc(doc(customer("o1"), "orders", "canc"),
      {status: "preparing"}));
});

// ـــــ التسليم ينهي التتبّع ـــــ

test("العميل يؤكد الاستلام ويُمسح موقع المندوب معه", async () => {
  await env.withSecurityRulesDisabled((ctx) => updateDoc(
      doc(ctx.firestore(), "orders", "ord1"),
      {status: "arrived", driverLocation: {lat: 31.97, lng: 35.93}}));
  await assertSucceeds(updateDoc(doc(customer("c1"), "orders", "ord1"), {
    status: "delivered", deliveredBy: "customer",
    driverLocation: deleteField(),
    statusHistory: [{status: "pending", at: "2026-01-01T00:00:00Z"},
      {status: "delivered", at: "2026-01-01T01:00:00Z"}],
  }));
});

// ـــــ المحادثات ـــــ

test("عميل لا يقرأ محادثة طلب عميل آخر", async () => {
  await assertFails(getDoc(doc(customer("c2"), "orders", "ord1", "messages",
      "m1")));
});

test("عميل لا يكتب في محادثة طلب ليس له", async () => {
  await assertFails(addDoc(collection(customer("c2"), "orders", "ord1",
      "messages"), {senderId: "c2", text: "hi", role: "customer"}));
});

test("محطة لا تقرأ محادثة عميل مع محطة أخرى", async () => {
  await assertFails(getDoc(doc(customer("o2"), "stations", "s1",
      "customerChats", "c1")));
});

test("عميل لا ينتحل مرسلاً آخر في المحادثة", async () => {
  await assertFails(addDoc(collection(customer("c1"), "orders", "ord1",
      "messages"), {senderId: "o1", text: "hi", role: "owner"}));
});

test("رسالة محادثة الطلب نص بحدّ أقصى", async () => {
  await assertFails(addDoc(collection(customer("c1"), "orders", "ord1",
      "messages"), {senderId: "c1", text: "x".repeat(5000), role: "customer"}));
  await assertSucceeds(addDoc(collection(customer("c1"), "orders", "ord1",
      "messages"), {senderId: "c1", text: "مرحبا", role: "customer"}));
});

test("رسالة محادثة المحطة العامة نص بحدّ أقصى", async () => {
  await assertFails(addDoc(collection(customer("c1"), "stations", "s1",
      "customerChats", "c1", "messages"),
  {senderId: "c1", text: "x".repeat(5000), role: "customer"}));
});

// ـــــ الدعم الفني ـــــ

test("عميل لا يقرأ تذكرة عميل آخر", async () => {
  await assertFails(getDoc(doc(customer("c2"), "tickets", "tPrivate")));
});

test("المحطة لا تقرأ شكوى خاصة للدعم تخصّها", async () => {
  await assertFails(getDoc(doc(customer("o1"), "tickets", "tPrivate")));
});

test("المحطة تقرأ الشكوى التي شاركها العميل معها", async () => {
  await assertSucceeds(getDoc(doc(customer("o1"), "tickets", "tShared")));
});

test("محطة أخرى لا تقرأ الشكوى", async () => {
  await assertFails(getDoc(doc(customer("o2"), "tickets", "tShared")));
});

test("المحطة لا تغلق شكوى مرفوعة عليها", async () => {
  await assertFails(updateDoc(doc(customer("o1"), "tickets", "tShared"),
      {status: "resolved"}));
});

test("المحطة لا تعدّل نص الشكوى أو موضوعها", async () => {
  await assertFails(updateDoc(doc(customer("o1"), "tickets", "tShared"),
      {body: "تم التعديل"}));
});

test("المحطة ترد على الشكوى وتحدّث الملخّص", async () => {
  await assertSucceeds(updateDoc(doc(customer("o1"), "tickets", "tShared"), {
    lastMessage: "نعتذر", lastSenderRole: "owner",
    lastMessageAt: serverTimestamp(), updatedAt: serverTimestamp(),
    customerUnread: true,
  }));
});

test("لا تُنسب شكوى لصاحب محطة غير صاحب المحطة المختارة", async () => {
  await assertFails(setDoc(doc(customer("c1"), "tickets", "tWrong"), {
    customerId: "c1", ownerId: "o2", stationId: "s1", status: "open",
    lastSenderRole: "customer", subject: "x", body: "y",
  }));
});

test("مستخدم لا ينتحل رد الدعم الفني", async () => {
  await assertFails(addDoc(collection(customer("c1"), "tickets", "tPrivate",
      "messages"), {senderId: "c1", body: "تم الحل", role: "support"}));
});

test("المشرف يرد على التذكرة", async () => {
  await assertSucceeds(addDoc(collection(customer("a1"), "tickets",
      "tPrivate", "messages"), {senderId: "a1", body: "أهلاً", role: "support"}));
});

// ـــــ الأدوار ـــــ

test("لا أحد يرقّي نفسه مشرفاً", async () => {
  await assertFails(setDoc(doc(customer("c1"), "admins", "c1"), {role: "x"}));
});

test("العميل لا يحوّل حسابه لصاحب محطة", async () => {
  await assertFails(updateDoc(doc(customer("c1"), "users", "c1"),
      {accountType: "station_owner"}));
});

// ـــــ المندوبون: حسابات مستقلة بصلاحيات الطلبات المسندة فقط ـــــ

const {writeBatch, query, where, getDocs, Timestamp} =
  require("firebase/firestore");

async function seedDrivers() {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const profile = {fullName: "Driver X", accountType: "customer",
      city: "عمّان", region: "x"};
    for (const [d, s] of [["d1", "s1"], ["d2", "s1"], ["d3", "s2"]]) {
      await setDoc(doc(db, "users", d), {...profile, driverStationId: s});
      await setDoc(doc(db, "stations", s, "drivers", d),
          {name: d, phone: "07", active: true, inviteCode: "seed"});
    }
    await updateDoc(doc(db, "orders", "ord1"), {assignedDriverId: "d1"});
    await updateDoc(doc(db, "orders", "ord2"), {assignedDriverId: "d2"});
    await setDoc(doc(db, "orders", "prep"), baseOrder({
      customerId: "c3", status: "preparing",
    }));
    await setDoc(doc(db, "stations", "s1", "private", "kyc"), {id: "x"});
  });
}

const driver = (uid) => customer(uid);

test("المندوب يقرأ الطلب المسند إليه فقط", async () => {
  await seedDrivers();
  await assertSucceeds(getDoc(doc(driver("d1"), "orders", "ord1")));
  await assertFails(getDoc(doc(driver("d1"), "orders", "ord2")));
  await assertFails(getDoc(doc(driver("d1"), "orders", "ord3")));
  await assertFails(getDoc(doc(driver("d1"), "orders", "prep")));
});

test("استعلام المندوب عن طلباته يعمل، وعن كل طلبات المحطة يُرفض", async () => {
  await seedDrivers();
  await assertSucceeds(getDocs(query(collection(driver("d1"), "orders"),
      where("stationId", "==", "s1"), where("assignedDriverId", "==", "d1"))));
  await assertFails(getDocs(query(collection(driver("d1"), "orders"),
      where("stationId", "==", "s1"))));
});

test("المندوب لا يغيّر المبلغ ولا العنوان ولا الإسناد ولا يلغي", async () => {
  await seedDrivers();
  const ref = doc(driver("d1"), "orders", "ord1");
  await assertFails(updateDoc(ref, {total: 1}));
  await assertFails(updateDoc(ref, {location: {lat: 1, lng: 1}}));
  await assertFails(updateDoc(ref, {assignedDriverId: "d2"}));
  await assertFails(updateDoc(ref, {status: "cancelled",
    cancelledBy: "station"}));
  await assertFails(updateDoc(doc(driver("d1"), "orders", "ord2"),
      {assignedDriverId: "d1"}));
});

test("المندوب لا يصل لإعدادات المحطة ومنتجاتها ووثائقها ومندوبيها", async () => {
  await seedDrivers();
  await assertFails(updateDoc(doc(driver("d1"), "stations", "s1"),
      {location: {lat: 0, lng: 0}}));
  await assertFails(updateDoc(doc(driver("d1"), "stations", "s1",
      "products", "p1"), {price: 0.1}));
  await assertFails(getDoc(doc(driver("d1"), "stations", "s1", "private",
      "kyc")));
  await assertFails(getDoc(doc(driver("d1"), "stations", "s1", "drivers",
      "d2")));
  await assertSucceeds(getDoc(doc(driver("d1"), "stations", "s1", "drivers",
      "d1")));
});

test("المندوب: وصلت ثم تم التسليم، ويُمسح موقعه", async () => {
  await seedDrivers();
  const ref = doc(driver("d1"), "orders", "ord1");
  const h = [{status: "pending", at: "2026-01-01T00:00:00Z"}];
  await assertSucceeds(updateDoc(ref, {status: "arrived",
    statusHistory: [...h, {status: "arrived", at: "t1"}]}));
  await assertSucceeds(updateDoc(ref, {status: "delivered",
    deliveredBy: "driver", driverLocation: deleteField(),
    statusHistory: [...h, {status: "arrived", at: "t1"},
      {status: "delivered", at: "t2"}]}));
});

test("المندوب لا ينتحل تسليماً باسم العميل ولا يقفز للتسليم", async () => {
  await seedDrivers();
  const ref = doc(driver("d1"), "orders", "ord1");
  await assertFails(updateDoc(ref, {status: "delivered",
    deliveredBy: "driver"}));
});

test("المندوب يبلّغ «تعذّر التوصيل» فيعود الطلب جاهزاً بالسبب", async () => {
  await seedDrivers();
  const ref = doc(driver("d1"), "orders", "ord1");
  await assertFails(updateDoc(ref, {status: "ready"}));
  await assertSucceeds(updateDoc(ref, {status: "ready",
    deliveryIssue: "العميل لا يرد", driverLocation: deleteField()}));
});

test("المندوب يبثّ موقعه لطلبه فقط", async () => {
  await seedDrivers();
  await assertSucceeds(updateDoc(doc(driver("d1"), "orders", "ord1"),
      {driverLocation: {lat: 31.9, lng: 35.9}}));
  await assertFails(updateDoc(doc(driver("d1"), "orders", "ord2"),
      {driverLocation: {lat: 31.9, lng: 35.9}}));
});

test("إيقاف المندوب يقطع وصوله فوراً، ولا يعيد تفعيل نفسه", async () => {
  await seedDrivers();
  await assertSucceeds(updateDoc(doc(customer("o1"), "stations", "s1",
      "drivers", "d1"), {active: false}));
  await assertFails(getDoc(doc(driver("d1"), "orders", "ord1")));
  await assertFails(updateDoc(doc(driver("d1"), "orders", "ord1"),
      {driverLocation: {lat: 31.9, lng: 35.9}}));
  await assertFails(updateDoc(doc(driver("d1"), "stations", "s1", "drivers",
      "d1"), {active: true}));
});

test("صاحب المحطة يسند ويعيد الإسناد، والمندوب القديم يفقد الوصول", async () => {
  await seedDrivers();
  await assertSucceeds(updateDoc(doc(customer("o1"), "orders", "ord1"), {
    assignedDriverId: "d2", assignedDriverName: "d2", driverName: "d2",
    driverPhone: "07", driverLocation: deleteField(), driverDeviceId: "",
  }));
  await assertFails(getDoc(doc(driver("d1"), "orders", "ord1")));
  await assertSucceeds(getDoc(doc(driver("d2"), "orders", "ord1")));
});

test("إعادة الإسناد بلا مسح موقع المندوب السابق تُرفض", async () => {
  await seedDrivers();
  await env.withSecurityRulesDisabled((ctx) => updateDoc(
      doc(ctx.firestore(), "orders", "ord1"),
      {driverLocation: {lat: 1, lng: 1}}));
  await assertFails(updateDoc(doc(customer("o1"), "orders", "ord1"),
      {assignedDriverId: "d2"}));
});

test("لا إسناد لمندوب محطة أخرى، ولا من محطة أخرى، ولا قبل القبول", async () => {
  await seedDrivers();
  await assertFails(updateDoc(doc(customer("o1"), "orders", "prep"),
      {assignedDriverId: "d3"}));
  await assertFails(updateDoc(doc(customer("o2"), "orders", "prep"),
      {assignedDriverId: "d3"}));
  await env.withSecurityRulesDisabled((ctx) => setDoc(
      doc(ctx.firestore(), "orders", "pend"), baseOrder()));
  await assertFails(updateDoc(doc(customer("o1"), "orders", "pend"),
      {assignedDriverId: "d1"}));
  await assertSucceeds(updateDoc(doc(customer("o1"), "orders", "prep"),
      {assignedDriverId: "d1"}));
});

test("مندوب يتواصل مع عميل طلبه فقط", async () => {
  await seedDrivers();
  await assertSucceeds(addDoc(collection(driver("d1"), "orders", "ord1",
      "messages"), {senderId: "d1", text: "أنا قريب", role: "driver"}));
  await assertFails(addDoc(collection(driver("d1"), "orders", "ord2",
      "messages"), {senderId: "d1", text: "مرحبا", role: "driver"}));
});

test("الدور في رسالة الطلب هو دور كاتبها: لا انتحال", async () => {
  await seedDrivers();
  const msg = (uid, role) => addDoc(collection(customer(uid), "orders",
      "ord1", "messages"), {senderId: uid, text: "مرحبا", role});
  // المندوب لا يكتب باسم المحطة ولا العميل.
  await assertFails(msg("d1", "owner"));
  await assertFails(msg("d1", "customer"));
  // العميل لا يكتب باسم المحطة أو المندوب.
  await assertFails(msg("c1", "owner"));
  await assertFails(msg("c1", "driver"));
  await assertSucceeds(msg("c1", "customer"));
  // صاحب المحطة باسمها فقط.
  await assertFails(msg("o1", "driver"));
  await assertSucceeds(msg("o1", "owner"));
  // رسالة بلا دور تُرفض.
  await assertFails(addDoc(collection(customer("c1"), "orders", "ord1",
      "messages"), {senderId: "c1", text: "مرحبا"}));
});

test("مندوب أُعيد إسناد طلبه لا يقرأ محادثته ولا يكتب فيها", async () => {
  await seedDrivers();
  await env.withSecurityRulesDisabled((ctx) => updateDoc(
      doc(ctx.firestore(), "orders", "ord1"), {assignedDriverId: "d2"}));
  await assertFails(getDocs(collection(driver("d1"), "orders", "ord1",
      "messages")));
  await assertFails(addDoc(collection(driver("d1"), "orders", "ord1",
      "messages"), {senderId: "d1", text: "x", role: "driver"}));
  await assertSucceeds(addDoc(collection(driver("d2"), "orders", "ord1",
      "messages"), {senderId: "d2", text: "x", role: "driver"}));
});

// ـــــ الدعوات ـــــ

const future = () => Timestamp.fromMillis(Date.now() + 2 * 86400000);

test("صاحب المحطة ينشئ دعوة، وغيره لا", async () => {
  await assertSucceeds(setDoc(doc(customer("o1"), "driverInvites",
      "ABCDEFGH"), {stationId: "s1", createdBy: "o1", usedBy: "",
    expiresAt: future(), createdAt: serverTimestamp()}));
  await assertFails(setDoc(doc(customer("c1"), "driverInvites", "XYZXYZXY"),
      {stationId: "s1", createdBy: "c1", usedBy: "", expiresAt: future()}));
  await assertFails(setDoc(doc(customer("o2"), "driverInvites", "QWERTYUI"),
      {stationId: "s1", createdBy: "o2", usedBy: "", expiresAt: future()}));
});

async function seedInvite(code = "INVITE01") {
  await env.withSecurityRulesDisabled((ctx) => setDoc(
      doc(ctx.firestore(), "driverInvites", code),
      {stationId: "s1", createdBy: "o1", usedBy: "", expiresAt: future()}));
}

function joinBatch(db, uid, code = "INVITE01") {
  const b = writeBatch(db);
  b.update(doc(db, "driverInvites", code), {usedBy: uid});
  b.set(doc(db, "stations", "s1", "drivers", uid), {name: uid, phone: "07",
    active: true, inviteCode: code, joinedAt: serverTimestamp()});
  b.update(doc(db, "users", uid), {driverStationId: "s1"});
  return b.commit();
}

test("الانضمام كمندوب بدعوة صالحة، ومرة واحدة فقط", async () => {
  await seedInvite();
  await assertSucceeds(joinBatch(customer("c2"), "c2"));
  await assertFails(joinBatch(customer("c3"), "c3"));
});

test("لا انضمام بلا دعوة، ولا ربط الحساب بمحطة بنفسه", async () => {
  await assertFails(setDoc(doc(customer("c3"), "stations", "s1", "drivers",
      "c3"), {name: "c3", active: true, inviteCode: "NOPE0000"}));
  await assertFails(updateDoc(doc(customer("c3"), "users", "c3"),
      {driverStationId: "s1"}));
});

test("دعوة منتهية لا تُستعمل", async () => {
  await env.withSecurityRulesDisabled((ctx) => setDoc(
      doc(ctx.firestore(), "driverInvites", "OLDOLD01"),
      {stationId: "s1", createdBy: "o1", usedBy: "",
        expiresAt: Timestamp.fromMillis(Date.now() - 1000)}));
  await assertFails(joinBatch(customer("c2"), "c2", "OLDOLD01"));
});

// GHA-14: عضوية واحدة لكل مندوب، وحساب عميل فقط، ولا يعلق المحذوف.
function joinStation(db, uid, station, code) {
  const b = writeBatch(db);
  b.update(doc(db, "driverInvites", code), {usedBy: uid});
  b.set(doc(db, "stations", station, "drivers", uid), {name: uid, phone: "07",
    active: true, inviteCode: code, joinedAt: serverTimestamp()});
  b.update(doc(db, "users", uid), {driverStationId: station});
  return b.commit();
}
async function seedInviteFor(station, code, owner) {
  await env.withSecurityRulesDisabled((ctx) => setDoc(
      doc(ctx.firestore(), "driverInvites", code),
      {stationId: station, createdBy: owner, usedBy: "", expiresAt: future()}));
}

test("GHA-14 حساب صاحب محطة لا ينضم مندوباً لمحطة أخرى", async () => {
  await seedInviteFor("s1", "OWNERJ01", "o1");
  await assertFails(joinStation(customer("o2"), "o2", "s1", "OWNERJ01"));
  // ولا بوثيقة المندوب وحدها بلا ربط الملف.
  const db = customer("o2");
  const b = writeBatch(db);
  b.update(doc(db, "driverInvites", "OWNERJ01"), {usedBy: "o2"});
  b.set(doc(db, "stations", "s1", "drivers", "o2"), {name: "o2",
    phone: "", active: true, inviteCode: "OWNERJ01", joinedAt: serverTimestamp()});
  await assertFails(b.commit());
});

test("GHA-14 مندوب محطة لا ينضم لمحطة ثانية (عضوية مزدوجة)", async () => {
  await seedDrivers();
  await seedInviteFor("s2", "DOUBLE01", "o2");
  // بلا تحديث ملفه.
  const db = driver("d1");
  const b = writeBatch(db);
  b.update(doc(db, "driverInvites", "DOUBLE01"), {usedBy: "d1"});
  b.set(doc(db, "stations", "s2", "drivers", "d1"), {name: "d1",
    phone: "", active: true, inviteCode: "DOUBLE01", joinedAt: serverTimestamp()});
  await assertFails(b.commit());
  // ولا مع تحديثه وهو ما يزال مندوباً في المحطة الأولى.
  await assertFails(joinStation(driver("d1"), "d1", "s2", "DOUBLE01"));
});

test("GHA-14 مندوب حذفته محطته ينضم لمحطة جديدة بلا «ترك العمل»", async () => {
  await seedDrivers();
  await env.withSecurityRulesDisabled((ctx) =>
    require("firebase/firestore").deleteDoc(
        doc(ctx.firestore(), "stations/s1/drivers/d1")));
  await seedInviteFor("s2", "MOVEON01", "o2");
  await assertSucceeds(joinStation(driver("d1"), "d1", "s2", "MOVEON01"));
});

test("المندوب يترك العمل بنفسه", async () => {
  await seedDrivers();
  await assertSucceeds(updateDoc(doc(driver("d1"), "users", "d1"),
      {driverStationId: ""}));
  await assertSucceeds(deleteDocHelper(driver("d1"), "stations/s1/drivers/d1"));
});

function deleteDocHelper(db, p) {
  const {deleteDoc} = require("firebase/firestore");
  return deleteDoc(doc(db, p));
}
