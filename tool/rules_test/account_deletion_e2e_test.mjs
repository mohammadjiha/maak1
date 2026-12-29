// اختبار شامل لحذف الحساب نهائياً على المحاكي (Auth + Firestore + Functions):
// صاحب الحساب يحذف حسابه كما في صفحة الويب، والمشرف يحذف حساباً من لوحته
// ودالة onAccountDeleted تحذف حساب الدخول، فلا يعود صاحبه يدخل.
// التشغيل: cd tool/rules_test && npm ci && npm run test:deletion-e2e
import firebase from 'firebase/compat/app';
import 'firebase/compat/auth';
import 'firebase/compat/firestore';
import {readFileSync} from 'fs';

const PROJECT = 'demo-maak';
const FS = 'http://127.0.0.1:8080';
globalThis.firebase = firebase;
const src = readFileSync(new URL('../../hosting/account/purge.js', import.meta.url), 'utf8');
const GhaithPurge = new Function(`${src}\nreturn GhaithPurge;`)();

let pass = 0, fail = 0, n = 0;
const ok = (name, cond, extra = '') => {
  if (cond) { pass++; console.log('PASS', name); } else { fail++; console.log('FAIL', name, extra); }
};
function iface() {
  const app = firebase.initializeApp({apiKey: 'fake-api-key', projectId: PROJECT,
    authDomain: `${PROJECT}.firebaseapp.com`}, `app-${n++}`);
  const auth = app.auth();
  auth.useEmulator('http://127.0.0.1:9099');
  const db = app.firestore();
  db.useEmulator('127.0.0.1', 8080);
  return {app, auth, db};
}
const signInFails = async (email, password) => {
  const {app, auth} = iface();
  try { await auth.signInWithEmailAndPassword(email, password); return false; }
  catch (e) { return e.code; }
  finally { await app.delete(); }
};
const profile = {fullName: 'Test Person', accountType: 'customer', city: 'a', region: 'b'};

// ـــ صاحب الحساب يحذف حسابه (مسار صفحة الويب) ـــ
{
  const {app, auth, db} = iface();
  const {user} = await auth.createUserWithEmailAndPassword('self@test.dev', 'secret123');
  await db.collection('users').doc(user.uid).set(profile);
  await db.collection('users').doc(user.uid).collection('addresses').add({label: 'Home'});
  await GhaithPurge.ensureNoOpenOrders(db, user.uid, null);
  await GhaithPurge.markDeleted(db, user.uid, {byAdmin: false, accountType: 'customer', stationId: null});
  await GhaithPurge.purge(db, null, user.uid, null);
  await auth.currentUser.delete();
  await app.delete();
  const code = await signInFails('self@test.dev', 'secret123');
  ok('self-deleted account can no longer sign in', ['auth/user-not-found', 'auth/invalid-credential'].includes(code), code);
}

// ـــ المشرف يحذف حساب غيره ـــ
{
  const target = iface();
  const {user} = await target.auth.createUserWithEmailAndPassword('victim@test.dev', 'secret123');
  await target.db.collection('users').doc(user.uid).set(profile);
  await target.app.delete();

  const adm = iface();
  const {user: adminUser} = await adm.auth.createUserWithEmailAndPassword('admin@test.dev', 'secret123');
  await fetch(`${FS}/v1/projects/${PROJECT}/databases/(default)/documents/admins/${adminUser.uid}`, {
    method: 'PATCH', headers: {Authorization: 'Bearer owner', 'content-type': 'application/json'},
    body: JSON.stringify({fields: {email: {stringValue: 'admin@test.dev'}}})});
  await GhaithPurge.markDeleted(adm.db, user.uid, {byAdmin: true, accountType: 'customer', stationId: null});
  await GhaithPurge.purge(adm.db, null, user.uid, null);

  let code = false;
  let authDeleted = false;
  for (let i = 0; i < 40 && !(code && authDeleted); i++) {
    await new Promise((r) => setTimeout(r, 500));
    code = await signInFails('victim@test.dev', 'secret123');
    authDeleted = (await adm.db.collection('deletedAccounts').doc(user.uid).get()).get('authDeleted') === true;
  }
  ok('function deletes the sign-in account after an admin deletion',
    ['auth/user-not-found', 'auth/invalid-credential'].includes(code), String(code));
  ok('tombstone records that the sign-in account is gone', authDeleted);
  ok('profile of the admin-deleted account is gone',
    !(await adm.db.collection('users').doc(user.uid).get()).exists);
  await adm.app.delete();
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
