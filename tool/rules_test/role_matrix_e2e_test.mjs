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
  deleteUser, linkWithCredential, EmailAuthProvider,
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
  // رمز جلسة قديم بعد تأكيد البريد: لازم تجديده قبل إنشاء الملف.
  if (method === 'email') {
    const d = await makers.email.create(newId('email'));
    ok('email | token from before verification cannot create a profile',
      !await allowed(createIfAbsent(d, 'customer')));
    await d.auth.currentUser.getIdToken(true);
    ok('email | after session refresh the profile is created',
      await allowed(createIfAbsent(d, 'customer')));
    const u = device();
    await createUserWithEmailAndPassword(u.auth, newId('email'), 'first-pass');
    ok('email | unverified account cannot create a profile',
      !await allowed(createIfAbsent(u, 'station_owner')));
  }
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

// رقم وبريد = حساب واحد: الربط يبقي uid والملف والدور، ولا يُربط رقم أو بريد
// بحسابين.
async function linkPhone(d, phone) {
  const post = (path, body) => fetch(`${AUTH}/identitytoolkit.googleapis.com/v1/accounts:${path}?key=${KEY}`,
    {method: 'POST', headers: {'content-type': 'application/json'}, body: JSON.stringify(body)});
  const {sessionInfo} = await (await post('sendVerificationCode', {phoneNumber: phone, recaptchaToken: 'x'})).json();
  const {verificationCodes} = await (await fetch(`${AUTH}/emulator/v1/projects/${PROJECT}/verificationCodes`)).json();
  const {code} = verificationCodes.find(c => c.sessionInfo === sessionInfo);
  const r = await post('signInWithPhoneNumber',
    {sessionInfo, code, idToken: await d.auth.currentUser.getIdToken(true)});
  return r.json();
}
for (const type of TYPES) {
  const mail = newId('email'), phone = newId('phone');
  const d = await makers.email.create(mail);
  const uid = d.auth.currentUser.uid;
  const linked = await linkPhone(d, phone);
  ok(`link | ${type} | phone added to the email account keeps the uid`, linked.localId === uid, JSON.stringify(linked));
  await d.auth.currentUser.getIdToken(true);
  await createIfAbsent(d, type);
  const fp = createHash('sha256').update(phone).digest('hex');
  ok(`link | ${type} | linked number can be indexed`,
    await allowed(setDoc(doc(d.db, 'phone_index', fp), {uid})));
  const p = device();
  const isNew = await phoneSignIn(p, phone);
  ok(`link | ${type} | phone login opens the same account and role`,
    !isNew && p.auth.currentUser.uid === uid && (await stored(p)).accountType === type);
  const e = await makers.email.login(mail);
  ok(`link | ${type} | email login still opens the same account`, e.auth.currentUser.uid === uid);

  // التسجيل بالبريد بلا رابط تأكيد: الرقم المؤكَّد وحده يكفي لإنشاء الملف
  const un = device(), unMail = newId('email');
  await createUserWithEmailAndPassword(un.auth, unMail, 'first-pass');
  const before = await allowed(createIfAbsent(un, type));
  await linkPhone(un, newId('phone'));
  await un.auth.currentUser.getIdToken(true);
  ok(`link | ${type} | unconfirmed email needs a verified phone to create a profile`,
    !before && !un.auth.currentUser.emailVerified && await createIfAbsent(un, type));
  const direct = await makers.email.login(unMail);
  ok(`link | ${type} | unconfirmed email signs in directly with the right password`,
    (await stored(direct)).accountType === type);
  ok(`link | ${type} | wrong password is rejected`,
    !await allowed(signInWithEmailAndPassword(device().auth, unMail, 'wrong-pass')));

  // رقم مربوط لا يُربط بحساب بريد ثانٍ
  const second = await makers.email.create(newId('email'));
  const secondUid = second.auth.currentUser.uid;
  const clash = await linkPhone(second, phone);
  await second.auth.currentUser.reload();
  ok(`link | ${type} | number of another account is not linked twice`,
    clash.localId !== secondUid && !second.auth.currentUser.phoneNumber, JSON.stringify(clash));

  // حساب جوال يضيف بريداً وكلمة مرور
  const phone2 = newId('phone'), mail2 = newId('email');
  const m = device();
  await phoneSignIn(m, phone2);
  const uid2 = m.auth.currentUser.uid;
  await createIfAbsent(m, type);
  ok(`link | ${type} | taken email is rejected`,
    !await allowed(linkWithCredential(m.auth.currentUser, EmailAuthProvider.credential(mail, 'other-pass'))));
  await linkWithCredential(m.auth.currentUser, EmailAuthProvider.credential(mail2, 'first-pass'));
  const viaMail = await makers.email.login(mail2);
  ok(`link | ${type} | email added to the phone account opens the same account and role`,
    viaMail.auth.currentUser.uid === uid2 && (await stored(viaMail)).accountType === type);
  ok(`link | ${type} | phone login still opens it`,
    !await phoneSignIn(m, phone2) && m.auth.currentUser.uid === uid2);
}

console.log(`\nمصفوفة الأدوار: ${rows.filter(r => r[3]).length}/${rows.length} | ${pass} PASS / ${fail} FAIL`);
process.exit(fail ? 1 : 0);
