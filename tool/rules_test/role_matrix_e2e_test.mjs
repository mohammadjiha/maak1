// مصفوفة سيناريوهات فصل الأدوار على محاكي Firebase (Auth + Firestore) بالقواعد
// الحقيقية: نوع الحساب × النوع المختار × طريقة الدخول. كل صف يتحقق من نفس uid،
// ونوع الحساب المخزّن، وعدد الملفات، والصلاحيات الفعلية على الخادم.
// يحاكي خطوات التطبيق نفسها (createIfAbsent، الاستعادة، التراجع عن حساب جديد).
// التشغيل ضمن: npm run test:auth
import {createHash} from 'node:crypto';
import {initializeApp} from 'firebase/app';
import {
  getAuth, connectAuthEmulator, createUserWithEmailAndPassword, signOut,
  signInWithEmailAndPassword, sendEmailVerification, applyActionCode,
  sendPasswordResetEmail, confirmPasswordReset, signInWithCustomToken,
  deleteUser,
} from 'firebase/auth';
import {
  getFirestore, connectFirestoreEmulator, doc, getDoc, setDoc, updateDoc,
  runTransaction,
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
  phone: {
    async create(id) { const d = device(); await phoneSignIn(d, id); return d; },
    async login(id) { const d = device(); await phoneSignIn(d, id); return d; },
  },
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

for (const method of ['phone', 'email']) {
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
    method === 'phone' ? await phoneSignIn(s, id)
      : await signInWithEmailAndPassword(s.auth, id, 'second-pass');
    ok(`${method} | suspended ${actual} | cannot order, manage a station, or lift suspension`,
      !await order(s, 'open-st') && !await canStation(s)
        && !await allowed(updateDoc(doc(s.db, 'users', uid), {disabled: false})));
  }
}

// استعادة برقم غير مسجّل: هوية جديدة تُحذف ولا يبقى ملف
const rec = device();
const isNew = await phoneSignIn(rec, '+962780000001');
const recUid = rec.auth.currentUser.uid;
await deleteUser(rec.auth.currentUser);
const left = await fetch(`${FS}/users/${recUid}`, {headers: {authorization: 'Bearer owner'}});
ok('phone recovery | unregistered number leaves no identity and no profile',
  isNew && rec.auth.currentUser === null && left.status === 404);

// التسجيل بالبريد بلا رابط تأكيد ولا SMS، ورقم التواصل ليس طريقة دخول: نفس
// الرقم يفتح حساباً مستقلاً بعد رمزه، ولا يصل لحساب البريد.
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
  const p = device();
  const isNew = await phoneSignIn(p, phone);
  ok(`separate | ${type} | its contact number opens a separate phone account`,
    isNew && p.auth.currentUser.uid !== uid && await createIfAbsent(p, type));
  ok(`separate | ${type} | the phone account cannot read or edit the email account`,
    !await allowed(getDoc(doc(p.db, 'users', uid)))
      && !await allowed(updateDoc(doc(p.db, 'users', uid), {fullName: 'someone else'})));
  ok(`separate | ${type} | the email account cannot claim the number in the index`,
    !await allowed(setDoc(doc(e.db, 'phone_index', createHash('sha256').update(phone).digest('hex')), {uid})));
}

console.log(`\nمصفوفة الأدوار: ${rows.filter(r => r[3]).length}/${rows.length} | ${pass} PASS / ${fail} FAIL`);
process.exit(fail ? 1 : 0);
