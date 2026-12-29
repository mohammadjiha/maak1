// اختبار شامل للمصادقة على محاكي Firebase (Auth + Firestore + Functions):
// تسجيل وتأكيد بالبريد، تغيير كلمة المرور، خروج ودخول،
// والتأكد أن القديمة تُرفض والجديدة تعمل بكل الواجهات (تطبيق العميل/المحطة
// ولوحة المشرف كلها نسخ منفصلة من نفس حساب Firebase).
// التشغيل: cd tool/rules_test && npm ci && npm run test:auth
import {initializeApp, deleteApp} from 'firebase/app';
import {
  getAuth, connectAuthEmulator, createUserWithEmailAndPassword,
  signInWithEmailAndPassword, sendEmailVerification, applyActionCode,
  reauthenticateWithCredential, EmailAuthProvider, updatePassword, signOut,
  sendPasswordResetEmail, confirmPasswordReset,
} from 'firebase/auth';
import {getFunctions, connectFunctionsEmulator, httpsCallable} from 'firebase/functions';

const PROJECT = 'demo-maak';
const AUTH = 'http://127.0.0.1:9099';
const FS = 'http://127.0.0.1:8080';
const KEY = 'fake-api-key';
let pass = 0, fail = 0;
// المحاكي يعيد wrong-password، والمشروع الحقيقي مع «حماية تعداد البريد»
// يعيد invalid-credential؛ التطبيق يعرض نفس الرسالة للاثنين.
const BAD_PASSWORD = ['wrong-password', 'invalid-credential'];
const ok = (name, cond, extra = '') => {
  if (cond) { pass++; console.log('PASS', name); }
  else { fail++; console.log('FAIL', name, extra); }
};
const rejects = async (name, p, code) => {
  try { await p; fail++; console.log('FAIL', name, '(نجحت وكان لازم تُرفض)'); }
  catch (e) {
    const codes = [].concat(code ?? []);
    const good = !codes.length || codes.some(c => String(e.code).includes(c));
    good ? pass++ : fail++;
    console.log(good ? 'PASS' : 'FAIL', name, good ? '' : e.code);
  }
};

let n = 0;
/** واجهة منفصلة (جهاز/تطبيق) متصلة بنفس المشروع. */
function iface(label) {
  const app = initializeApp({apiKey: KEY, projectId: PROJECT,
    authDomain: `${PROJECT}.firebaseapp.com`}, `${label}-${n++}`);
  const auth = getAuth(app);
  connectAuthEmulator(auth, AUTH, {disableWarnings: true});
  const fns = getFunctions(app);
  connectFunctionsEmulator(fns, '127.0.0.1', 5001);
  return {app, auth, fns};
}
const oobCodes = async () =>
  (await (await fetch(`${AUTH}/emulator/v1/projects/${PROJECT}/oobCodes`)).json()).oobCodes;
// ───────────── البريد الإلكتروني ─────────────
console.log('\n== البريد: إنشاء حساب وتأكيده ==');
const EMAIL = 'customer.e2e@example.com';
const OLD = 'old-pass-1', NEW = 'new-pass-2';
const customer = iface('customer');
const cred = await createUserWithEmailAndPassword(customer.auth, EMAIL, OLD);
ok('إنشاء حساب بالبريد', !!cred.user.uid);
ok('الحساب الجديد غير مؤكّد', cred.user.emailVerified === false);
await sendEmailVerification(cred.user);
const verify = (await oobCodes()).filter(c => c.requestType === 'VERIFY_EMAIL');
ok('رابط التأكيد وصل لنفس البريد المُدخل',
  verify.length === 1 && verify[0].email === EMAIL, JSON.stringify(verify));
await rejects('رمز تأكيد خاطئ يُرفض', applyActionCode(customer.auth, 'wrong-code'), 'invalid-action-code');
await customer.auth.currentUser.reload();
ok('البريد ما يزال غير مؤكّد بعد الرمز الخاطئ', !customer.auth.currentUser.emailVerified);
await applyActionCode(customer.auth, verify[0].oobCode);
await customer.auth.currentUser.reload();
ok('الرابط الصحيح يؤكّد البريد', customer.auth.currentUser.emailVerified === true);
const uid = customer.auth.currentUser.uid;

console.log('\n== البريد: دخول من واجهة ثانية (جهاز آخر) ==');
const station = iface('station');
await signInWithEmailAndPassword(station.auth, EMAIL, OLD);
ok('نفس الحساب (نفس uid) من الواجهة الثانية', station.auth.currentUser.uid === uid);
const staleRefresh = station.auth.currentUser.refreshToken;

console.log('\n== البريد: تغيير كلمة المرور من التطبيق ==');
await rejects('كلمة المرور الحالية الخاطئة تُرفض',
  reauthenticateWithCredential(customer.auth.currentUser,
    EmailAuthProvider.credential(EMAIL, 'wrong-current')));
await reauthenticateWithCredential(customer.auth.currentUser,
  EmailAuthProvider.credential(EMAIL, OLD));
await updatePassword(customer.auth.currentUser, NEW);
ok('تم التغيير والواجهة الحالية ما زالت داخل الحساب', customer.auth.currentUser?.uid === uid);
await signOut(customer.auth);
ok('تسجيل الخروج', customer.auth.currentUser === null);

console.log('\n== البريد: الدخول من جديد بكل الواجهات ==');
for (const label of ['customer-app', 'station-app', 'admin-web']) {
  const f = iface(label);
  await rejects(`${label}: كلمة المرور القديمة تُرفض`,
    signInWithEmailAndPassword(f.auth, EMAIL, OLD), BAD_PASSWORD);
  const c = await signInWithEmailAndPassword(f.auth, EMAIL, NEW);
  ok(`${label}: كلمة المرور الجديدة تعمل`, c.user.uid === uid);
  await signOut(f.auth);
  await deleteApp(f.app);
}

console.log('\n== جلسة الجهاز الآخر بعد تغيير كلمة المرور ==');
const refresh = await fetch(`${AUTH}/securetoken.googleapis.com/v1/token?key=${KEY}`, {
  method: 'POST', headers: {'content-type': 'application/x-www-form-urlencoded'},
  body: `grant_type=refresh_token&refresh_token=${encodeURIComponent(staleRefresh)}`,
}).then(async r => ({status: r.status, body: await r.json()}));
console.log('INFO تجديد جلسة الجهاز الآخر على المحاكي:', refresh.status,
  refresh.body.error?.message ?? 'نجح (المحاكي لا يلغي الجلسات القديمة؛ Firebase الحقيقي يلغيها)');

console.log('\n== نسيت كلمة المرور (رابط بالبريد) ==');
const RESET = 'reset-pass-3';
await sendPasswordResetEmail(customer.auth, EMAIL);
const reset = (await oobCodes()).filter(c => c.requestType === 'PASSWORD_RESET');
ok('رابط الاستعادة وصل لنفس البريد', reset.at(-1)?.email === EMAIL);
await confirmPasswordReset(customer.auth, reset.at(-1).oobCode, RESET);
await rejects('بعد الاستعادة: السابقة تُرفض',
  signInWithEmailAndPassword(customer.auth, EMAIL, NEW), BAD_PASSWORD);
await signInWithEmailAndPassword(customer.auth, EMAIL, RESET);
ok('بعد الاستعادة: الجديدة تعمل', customer.auth.currentUser.uid === uid);
await signOut(customer.auth);

console.log('\n== السوبر أدمن يعيّن كلمة مرور (adminPasswordAction) ==');
const ADMIN_EMAIL = 'admin.e2e@example.com';
const admin = iface('admin');
const adminCred = await createUserWithEmailAndPassword(admin.auth, ADMIN_EMAIL, 'admin-pass');
await fetch(`${FS}/v1/projects/${PROJECT}/databases/(default)/documents/admins?documentId=${adminCred.user.uid}`,
  {method: 'POST', headers: {'content-type': 'application/json', authorization: 'Bearer owner'},
    body: JSON.stringify({fields: {}})});
const action = httpsCallable(admin.fns, 'adminPasswordAction');
const status = (await action({uid, action: 'status'})).data;
ok('حالة الحساب: له كلمة مرور ونفس البريد', status.hasPassword && status.email === EMAIL);
const ADMIN_SET = 'admin-set-4';
await action({uid, action: 'set', password: ADMIN_SET});
for (const label of ['customer-app', 'admin-web']) {
  const f = iface(label);
  await rejects(`${label}: بعد تعيين المشرف، السابقة تُرفض`,
    signInWithEmailAndPassword(f.auth, EMAIL, RESET), BAD_PASSWORD);
  ok(`${label}: كلمة المشرف تعمل`,
    (await signInWithEmailAndPassword(f.auth, EMAIL, ADMIN_SET)).user.uid === uid);
  await deleteApp(f.app);
}
const nonAdmin = iface('customer');
await signInWithEmailAndPassword(nonAdmin.auth, EMAIL, ADMIN_SET);
await rejects('مستخدم عادي ما يقدر يعيّن كلمة مرور غيره',
  httpsCallable(nonAdmin.fns, 'adminPasswordAction')({uid: adminCred.user.uid, action: 'set', password: 'hacked1'}),
  'permission-denied');

console.log(`\n${pass} PASS / ${fail} FAIL`);
process.exit(fail ? 1 : 0);
