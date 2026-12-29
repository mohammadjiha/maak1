// مصفوفة سيناريوهات فصل الأدوار على محاكي Firebase (Auth + Firestore) بالقواعد
// الحقيقية: نوع الحساب × النوع المختار × طريقة الدخول. كل صف يتحقق من نفس uid،
// ونوع الحساب المخزّن، وعدد الملفات، والصلاحيات الفعلية على الخادم.
// يحاكي خطوات التطبيق نفسها (createIfAbsent، الاستعادة، التراجع عن حساب جديد).
// التشغيل ضمن: npm run test:auth
import {initializeApp} from 'firebase/app';
import {
  getAuth, connectAuthEmulator, createUserWithEmailAndPassword, signOut,
  signInWithEmailAndPassword, sendEmailVerification, applyActionCode,
  sendPasswordResetEmail, confirmPasswordReset, signInWithCustomToken,
} from 'firebase/auth';
import {
  getFirestore, connectFirestoreEmulator, doc, getDoc, setDoc, updateDoc,
  runTransaction, onSnapshot, arrayUnion,
} from 'firebase/firestore';

const PROJECT = 'demo-maak', AUTH = 'http://127.0.0.1:9099', KEY = 'fake-api-key';
const FS = `http://127.0.0.1:8080/v1/projects/${PROJECT}/databases/(default)/documents`;
let pass = 0, fail = 0;
const rows = [];
const ok = (name, cond, extra = '') => {
  cond ? pass++ : fail++;
  console.log(cond ? 'PASS' : 'FAIL', name, cond ? '' : extra);
  return cond;
};
const allowed = p => p.then(() => true, () => false);
const run = Date.now();
let n = 0;
/** جهاز جديد: جلسة منفصلة وكاش فارغ. */
function device() {
  const app = initializeApp({apiKey: KEY, projectId: PROJECT}, `role-${n++}`);
  const auth = getAuth(app);
  connectAuthEmulator(auth, AUTH, {disableWarnings: true});
  const db = getFirestore(app);
  connectFirestoreEmulator(db, '127.0.0.1', 8080);
  return {auth, db};
}
const admin = (path, fields, mask = []) => fetch(
  `${FS}/${path}${mask.length ? '?' + mask.map(m => `updateMask.fieldPaths=${m}`).join('&') : ''}`,
  {method: 'PATCH', headers: {'content-type': 'application/json', authorization: 'Bearer owner'},
    body: JSON.stringify({fields})});
const bool = booleanValue => ({booleanValue});
const oob = async (email, type) => (await (await fetch(
  `${AUTH}/emulator/v1/projects/${PROJECT}/oobCodes`)).json()).oobCodes
  .filter(c => c.email === email && c.requestType === type).at(-1).oobCode;

async function phoneSignIn(d, phone) {
  const r = await (await fetch(
    `${AUTH}/identitytoolkit.googleapis.com/v1/accounts:sendVerificationCode?key=${KEY}`,
    {method: 'POST', headers: {'content-type': 'application/json'},
      body: JSON.stringify({phoneNumber: phone, recaptchaToken: 'x'})})).json();
  const {verificationCodes} = await (await fetch(
    `${AUTH}/emulator/v1/projects/${PROJECT}/verificationCodes`)).json();
  const {code} = verificationCodes.find(c => c.sessionInfo === r.sessionInfo);
  // نسخة Node من SDK بلا دخول جوال: نتحقق من الرمز عبر REST ثم نفتح الجلسة
  // لنفس uid (رمز المحاكي يحمل phone_number من سجل المستخدم).
  const v = await (await fetch(
    `${AUTH}/identitytoolkit.googleapis.com/v1/accounts:signInWithPhoneNumber?key=${KEY}`,
    {method: 'POST', headers: {'content-type': 'application/json'},
      body: JSON.stringify({sessionInfo: r.sessionInfo, code})})).json();
  await signInWithCustomToken(d.auth, JSON.stringify({uid: v.localId}));
  return v.isNewUser === true;
}
const profileOf = (type) => ({fullName: 'مستخدم تجربة', accountType: type,
  city: 'عمّان', district: 'القصبة', region: 'أ'});
/** نفس معاملة createIfAbsent في التطبيق. */
const createIfAbsent = (d, type) => runTransaction(d.db, async tx => {
  const ref = doc(d.db, 'users', d.auth.currentUser.uid);
  if ((await tx.get(ref)).exists()) return false;
  tx.set(ref, profileOf(type));
  return true;
});
const station = uid => ({ownerId: uid, name: 'محطة', isVerified: false,
  blocked: false, rating: 0, ratingCount: 0, isOpen: true});
const stored = async d => (await getDoc(doc(d.db, 'users', d.auth.currentUser.uid))).data();
const canStation = d => allowed(setDoc(
  doc(d.db, 'stations', d.auth.currentUser.uid), {name: 'محطة'}, {merge: true}));
const order = (d, st) => allowed(setDoc(doc(d.db, 'orders', `o-${run}-${n++}`), {
  customerId: d.auth.currentUser.uid, stationId: st, status: 'pending', total: 1, items: []}));

// محطة معتمدة تستقبل الطلبات
await admin('stations/open-st', {ownerId: {stringValue: 'someone'}, isVerified: bool(true), blocked: bool(false)});

const TYPES = ['customer', 'station_owner'];
const makers = {
  email: {
    async create(id) {
      const d = device();
      await createUserWithEmailAndPassword(d.auth, id, 'first-pass');
      await sendEmailVerification(d.auth.currentUser);
      await applyActionCode(d.auth, await oob(id, 'VERIFY_EMAIL'));
      await d.auth.currentUser.reload();
      return d;
    },
    async login(id) { const d = device(); await signInWithEmailAndPassword(d.auth, id, 'first-pass'); return d; },
  },
};
let phoneSeq = 1000000 + (run % 1000000);
const newId = m => m === 'phone' ? `+96279${phoneSeq++}` : `u${n++}.${run}@example.com`;

for (const method of ['email']) {
  for (const actual of TYPES) {
    const id = newId(method);
    // حساب جديد: هوية بلا ملف لا صلاحيات لها
    const d = await makers[method].create(id);
    await d.auth.currentUser.getIdToken(true);
    const uid = d.auth.currentUser.uid;
    ok(`${method} | new ${actual} | no profile yet: no order, no station`,
      !await order(d, 'open-st') && !await allowed(setDoc(doc(d.db, 'stations', uid), station(uid))));
    // ضغطتان متزامنتان بنوعين مختلفين: ملف واحد فقط
    const other = TYPES.find(t => t !== actual);
    const made = await createIfAbsent(d, actual);
    const dup = await createIfAbsent(d, other);
    ok(`${method} | new ${actual} | registered once as ${actual}`,
      made && !dup && (await stored(d)).accountType === actual);
    const stationMade = await allowed(setDoc(doc(d.db, 'stations', uid), station(uid)));
    ok(`${method} | new ${actual} | station creation ${actual === 'station_owner' ? 'allowed' : 'denied'}`,
      stationMade === (actual === 'station_owner'));
    if (stationMade) {
      ok(`${method} | station_owner | pending station cannot self-approve`,
        !await allowed(updateDoc(doc(d.db, 'stations', uid), {isVerified: true})));
      ok(`${method} | station_owner | pending station receives no orders`, !await order(d, uid));
    }
    await signOut(d.auth);

    // حساب قائم × النوع المختار × (دخول / استعادة كلمة المرور / جهاز جديد)
    for (const selected of TYPES) {
      const l = await makers[method].login(id);
      const created = await createIfAbsent(l, selected);
      const p = await stored(l);
      const switched = await allowed(updateDoc(doc(l.db, 'users', uid), {accountType: selected}));
      const good = l.auth.currentUser.uid === uid && !created && p.accountType === actual
        && (switched === (selected === actual)) && (await stored(l)).accountType === actual
        && (await canStation(l)) === (actual === 'station_owner');
      ok(`${method} | existing ${actual} selects ${selected} | same uid, role kept, right permissions`,
        good, JSON.stringify({created, p, switched}));
      rows.push([method, actual, selected, good]);
      await signOut(l.auth);
    }
    if (method === 'email') {
      const r = device();
      await sendPasswordResetEmail(r.auth, id);
      const code = await oob(id, 'PASSWORD_RESET');
      await confirmPasswordReset(r.auth, code, 'second-pass');
      ok(`email | ${actual} | used reset link is rejected`,
        !await allowed(confirmPasswordReset(r.auth, code, 'third-pass')));
      ok(`email | ${actual} | old password rejected after reset`,
        !await allowed(signInWithEmailAndPassword(r.auth, id, 'first-pass')));
      await signInWithEmailAndPassword(r.auth, id, 'second-pass');
      ok(`email | ${actual} | recovery keeps uid and role`,
        r.auth.currentUser.uid === uid && (await stored(r)).accountType === actual);
      ok(`email | ${actual} | registering the same email again is rejected`,
        !await allowed(createUserWithEmailAndPassword(device().auth, id, 'x-pass-1')));
    }
    // حساب موقوف: يقرأ سبب الإيقاف فقط ولا يكتب
    await admin(`users/${uid}`, {disabled: bool(true)}, ['disabled']);
    const s = device();
    await signInWithEmailAndPassword(s.auth, id, 'second-pass');
    ok(`${method} | suspended ${actual} | cannot order, manage a station, or lift suspension`,
      !await order(s, 'open-st') && !await canStation(s)
        && !await allowed(updateDoc(doc(s.db, 'users', uid), {disabled: false})));
  }
}

// الدخول بالرقم أُلغي: لو بقي مزوّد Phone مفعّلاً في Firebase، هوية الرقم لا
// تنشئ ملفاً ولا طلباً ولا محطة. وملف حساب الجوال القديم باقٍ بلا تغيير.
for (const type of TYPES) {
  const d = device();
  await phoneSignIn(d, newId('phone'));
  const uid = d.auth.currentUser.uid;
  ok(`phone | ${type} | a phone identity cannot create a profile, order or station`,
    !await allowed(createIfAbsent(d, type)) && !await order(d, 'open-st')
      && !await allowed(setDoc(doc(d.db, 'stations', uid), station(uid))));
  await admin(`users/${uid}`, {accountType: {stringValue: type}, fullName: {stringValue: 'حساب قديم'}});
  const old = await stored(d);
  ok(`phone | ${type} | an old phone account keeps its profile and role`,
    old.accountType === type && old.fullName === 'حساب قديم');
}

// التسجيل بالبريد بلا رابط تأكيد ولا SMS، ورقم التواصل ليس طريقة دخول.
for (const type of TYPES) {
  const mail = newId('email'), phone = newId('phone');
  const e = device();
  await createUserWithEmailAndPassword(e.auth, mail, 'first-pass');
  const uid = e.auth.currentUser.uid;
  const made = await createIfAbsent(e, type);
  await updateDoc(doc(e.db, 'users', uid), {phone});
  ok(`separate | ${type} | email sign-up needs no confirmation link and no SMS`,
    made && !e.auth.currentUser.emailVerified && (await stored(e)).accountType === type);
  const direct = await makers.email.login(mail);
  ok(`separate | ${type} | the right password signs in directly`, direct.auth.currentUser.uid === uid);
  ok(`separate | ${type} | a wrong password is rejected`,
    !await allowed(signInWithEmailAndPassword(device().auth, mail, 'wrong-pass')));
  // نفس رقم التواصل في حسابين: مسموح، ولا يصل أحدهما للآخر.
  const p = device();
  await createUserWithEmailAndPassword(p.auth, newId('email'), 'first-pass');
  await createIfAbsent(p, type);
  ok(`separate | ${type} | two accounts may share a contact number without reaching each other`,
    await allowed(updateDoc(doc(p.db, 'users', p.auth.currentUser.uid), {phone}))
      && !await allowed(getDoc(doc(p.db, 'users', uid)))
      && !await allowed(updateDoc(doc(p.db, 'users', uid), {fullName: 'someone else'})));
}

// حساب جديد، وتوكن الإشعارات يصل قبل اكتمال الملف (PushService._store): لا يظهر
// أي ملف مؤقت بلا نوع حساب، والحساب يُنشأ بالنوع المختار، والبريد لا يُسجَّل
// مرة ثانية من أي مسار.
for (const type of TYPES) {
  const d = device();
  const email = `signup-${type}-${run}@example.com`;
  await createUserWithEmailAndPassword(d.auth, email, 'first-pass');
  const uid = d.auth.currentUser.uid;
  const ref = doc(d.db, 'users', uid);
  const seen = [];
  const stop = onSnapshot(ref, {includeMetadataChanges: true},
    s => { if (s.exists()) seen.push(s.data().accountType ?? 'بلا نوع'); });
  ok(`${type} جديد: توكن قبل اكتمال الملف يُرفض`,
    !await allowed(updateDoc(ref, {fcmTokens: arrayUnion('t1')})));
  ok(`${type} جديد: لا ملف مؤقت بلا نوع`, seen.length === 0, JSON.stringify(seen));
  await createIfAbsent(d, type);
  ok(`${type} جديد: توكن بعد اكتمال الملف يُحفظ`,
    await allowed(updateDoc(ref, {fcmTokens: arrayUnion('t1')})));
  stop();
  ok(`${type} جديد: النوع على الخادم وكل ما ظهر للتطبيق`,
    (await stored(d)).accountType === type && seen.every(t => t === type),
    JSON.stringify(seen));
  // تأكيد البريد برمز جلسة Firebase الحقيقي: قبل الرابط مرفوض، وبعده مقبول.
  if (type === 'station_owner') {
    const st = doc(d.db, 'stations', uid);
    await setDoc(st, station(uid));
    const claim = () => allowed(updateDoc(st, {ownerEmailVerified: true}));
    ok('محطة: تسجيل تأكيد البريد قبل فتح الرابط يُرفض', !await claim());
    await sendEmailVerification(d.auth.currentUser);
    await applyActionCode(d.auth, await oob(email, 'VERIFY_EMAIL'));
    await d.auth.currentUser.reload();
    await d.auth.currentUser.getIdToken(true);
    ok('محطة: بعد فتح الرابط يُقبل', await claim());
  }
  for (const path of TYPES) {
    const again = device();
    const code = await createUserWithEmailAndPassword(again.auth, email, 'other-pass')
      .then(() => 'created', e => e.code);
    ok(`بريد ${type} مسجّل: إنشاء ثانٍ من مسار ${path} يُرفض`,
      code === 'auth/email-already-in-use' && !again.auth.currentUser, code);
  }
  ok(`${type}: المحاولات لم تغيّر الحساب`, (await stored(d)).accountType === type);
}

console.log(`\nمصفوفة الأدوار: ${rows.filter(r => r[3]).length}/${rows.length} | ${pass} PASS / ${fail} FAIL`);
process.exit(fail ? 1 : 0);
