// اختبار تنبيه الدخول على المحاكي (Auth + Firestore + Functions) مع خادم
// SMTP وهمي محلي يستقبل الإيميلات فعلاً: إيميل مع كل دخول، بلا تكرار لنفس
// الدخول، للحساب الصحيح فقط، وصفحة «مش أنا» تخرج الحساب من كل الأجهزة
// وتفتح تغيير كلمة المرور.
// التشغيل: cd tool/rules_test && npm ci && npm run test:login-alert
import net from 'node:net';
import {writeFileSync} from 'node:fs';
import {simpleParser} from 'mailparser';
import {initializeApp, deleteApp} from 'firebase/app';
import {
  getAuth, connectAuthEmulator, createUserWithEmailAndPassword,
  signInWithEmailAndPassword, sendEmailVerification, applyActionCode, signOut,
  confirmPasswordReset,
} from 'firebase/auth';
import {getFunctions, connectFunctionsEmulator, httpsCallable} from 'firebase/functions';

const PROJECT = 'demo-maak';
const AUTH = 'http://127.0.0.1:9099';
const FS = 'http://127.0.0.1:8080';
const KEY = 'fake-api-key';
const SMTP_PORT = 2525; // نفس المنفذ في SMTP_URL داخل سكربت test:login-alert
let pass = 0, fail = 0;
const ok = (name, cond, extra = '') => {
  if (cond) { pass++; console.log('PASS', name); }
  else { fail++; console.log('FAIL', name, extra); }
};
const rejects = async (name, p, code) => {
  try { await p; fail++; console.log('FAIL', name, '(نجحت وكان لازم تُرفض)'); }
  catch (e) {
    const good = !code || String(e.code).includes(code);
    good ? pass++ : fail++;
    console.log(good ? 'PASS' : 'FAIL', name, good ? '' : e.code);
  }
};
const sleep = (ms) => new Promise(r => setTimeout(r, ms));

// ───── خادم SMTP وهمي: يكفي ليقبل رسالة nodemailer ويحفظها ─────
const inbox = [];
const smtp = net.createServer((sock) => {
  let data = false, buf = '';
  sock.write('220 fake ESMTP\r\n');
  sock.on('data', async (chunk) => {
    buf += chunk.toString('binary');
    while (true) {
      if (data) {
        const end = buf.indexOf('\r\n.\r\n');
        if (end < 0) return;
        const raw = Buffer.from(buf.slice(0, end).replace(/\r\n\.\./g, '\r\n.'), 'binary');
        buf = buf.slice(end + 5);
        data = false;
        inbox.push(await simpleParser(raw));
        sock.write('250 OK queued\r\n');
        continue;
      }
      const nl = buf.indexOf('\r\n');
      if (nl < 0) return;
      const line = buf.slice(0, nl);
      buf = buf.slice(nl + 2);
      const cmd = line.slice(0, 4).toUpperCase();
      if (cmd === 'EHLO' || cmd === 'HELO') sock.write('250 fake\r\n');
      else if (cmd === 'DATA') { data = true; sock.write('354 go\r\n'); }
      else if (cmd === 'QUIT') { sock.end('221 bye\r\n'); return; }
      else sock.write('250 OK\r\n');
    }
  });
  sock.on('error', () => {});
});
await new Promise(r => smtp.listen(SMTP_PORT, '127.0.0.1', r));

let n = 0;
function iface(label) {
  const app = initializeApp({apiKey: KEY, projectId: PROJECT,
    authDomain: `${PROJECT}.firebaseapp.com`}, `${label}-${n++}`);
  const auth = getAuth(app);
  connectAuthEmulator(auth, AUTH, {disableWarnings: true});
  const fns = getFunctions(app);
  connectFunctionsEmulator(fns, '127.0.0.1', 5001);
  return {app, auth, fns, notify: (data) => httpsCallable(fns, 'notifySignIn')(data).then(r => r.data)};
}
const oobCodes = async () =>
  (await (await fetch(`${AUTH}/emulator/v1/projects/${PROJECT}/oobCodes`)).json()).oobCodes;
const smsCodes = async () =>
  (await (await fetch(`${AUTH}/emulator/v1/projects/${PROJECT}/verificationCodes`)).json()).verificationCodes;
const idtk = (path, body, headers = {}) => fetch(
  `${AUTH}/identitytoolkit.googleapis.com/v1/${path}?key=${KEY}`,
  {method: 'POST', headers: {'content-type': 'application/json', ...headers}, body: JSON.stringify(body)},
).then(async r => ({status: r.status, body: await r.json()}));
const lookup = async (uid) => (await idtk(`projects/${PROJECT}/accounts:lookup`,
  {localId: [uid]}, {authorization: 'Bearer owner'})).body.users[0];
/** يكتب وثيقة كمالك المشروع (يتخطى القواعد) — لملف المستخدم الشخصي. */
const putDoc = (path, fields) => fetch(
  `${FS}/v1/projects/${PROJECT}/databases/(default)/documents/${path}`,
  {method: 'PATCH', headers: {'content-type': 'application/json', authorization: 'Bearer owner'},
    body: JSON.stringify({fields: Object.fromEntries(Object.entries(fields)
      .map(([k, v]) => [k, {stringValue: v}]))})});
const getDoc = async (path) => (await fetch(
  `${FS}/v1/projects/${PROJECT}/databases/(default)/documents/${path}`,
  {headers: {authorization: 'Bearer owner'}})).json();
const waitMail = async (count) => {
  for (let i = 0; i < 50 && inbox.length < count; i++) await sleep(100);
  return inbox[count - 1];
};
const notMeToken = (mail) => (mail.html.match(/notMe\?t=([A-Za-z0-9_-]+)/) || [])[1];
const NOT_ME = `http://127.0.0.1:5001/${PROJECT}/us-central1/notMe`;
const ANDROID = {device: {platform: 'android', model: 'Samsung SM-S918B', os: 'Android 14'}};

// ───────────── حساب بريد مؤكَّد ─────────────
console.log('\n== حساب بريد: إيميل مع كل دخول ==');
const EMAIL = 'alert.e2e@example.com';
const PASS1 = 'pass-one-1';
const setup = iface('setup');
const cred = await createUserWithEmailAndPassword(setup.auth, EMAIL, PASS1);
const uid = cred.user.uid;
ok('إنشاء حساب جديد ما بيبعت تنبيه (التطبيق ما بينادي الدالة عند التسجيل)', inbox.length === 0);
ok('قبل تأكيد البريد: ما في إيميل', (await setup.notify(ANDROID)).reason === 'no-email');
await sendEmailVerification(cred.user);
const v = (await oobCodes()).find(c => c.requestType === 'VERIFY_EMAIL' && c.email === EMAIL);
await applyActionCode(setup.auth, v.oobCode);
await putDoc(`users/${uid}`, {fullName: 'محمد أحمد', email: EMAIL});
await signOut(setup.auth);
await deleteApp(setup.app);
await sleep(1100); // auth_time بالثواني: دخول جديد لازم يكون بثانية أخرى

const phone1 = iface('phone-1');
await signInWithEmailAndPassword(phone1.auth, EMAIL, PASS1);
const r1 = await phone1.notify(ANDROID);
ok('الدخول الأول: أُرسل', r1.sent === true, JSON.stringify(r1));
const m1 = await waitMail(1);
ok('وصل للبريد الصحيح', m1?.to?.text === EMAIL, m1?.to?.text);
ok('العنوان «تسجيل دخول إلى حسابك»', m1?.subject === 'تسجيل دخول إلى حسابك', m1?.subject);
ok('فيه الاسم والجهاز والنظام', m1.html.includes('مرحباً محمد') &&
  m1.html.includes('Samsung SM-S918B · Android 14'));
ok('فيه الوقت بتوقيت عمّان', m1.html.includes('بتوقيت عمّان') && m1.text.includes('الوقت:'));
ok('فيه طريقة الدخول', m1.html.includes('البريد الإلكتروني وكلمة المرور'));
ok('فيه زر «مش أنا» برابط صالح', m1.html.includes('>مش أنا</a>') && !!notMeToken(m1));
ok('نسخة نصية للعملاء بلا HTML', m1.text.includes('notMe?t='));
writeFileSync('login_alert_sample.html', m1.html);

const dup = await phone1.notify(ANDROID);
ok('نفس الدخول مرتين: إيميل واحد فقط', dup.sent === false && dup.reason === 'duplicate');
await sleep(500);
ok('ما وصل إيميل مكرر', inbox.length === 1);

console.log('\n== نفس الجهاز: خروج ودخول من جديد ==');
await signOut(phone1.auth);
await sleep(1100);
await signInWithEmailAndPassword(phone1.auth, EMAIL, PASS1);
ok('الدخول الثاني من نفس الجهاز: أُرسل من جديد', (await phone1.notify(ANDROID)).sent === true);
await waitMail(2);
ok('وصل إيميل ثاني', inbox.length === 2);

console.log('\n== حماية الدالة ==');
const anon = iface('anon');
await rejects('بدون تسجيل دخول تُرفض', anon.notify(ANDROID), 'unauthenticated');
const evil = iface('evil');
await sleep(1100);
await signInWithEmailAndPassword(evil.auth, EMAIL, PASS1);
const longName = await evil.notify({device: {platform: 'ios', model: '<b>x</b>'.repeat(40), os: 'iOS\n18'}});
const m3 = await waitMail(3);
ok('مدخلات الجهاز تُهرَّب وتُقص', longName.sent && m3 && !m3.html.includes('<b>x</b>') &&
  m3.html.includes('&lt;b&gt;x'));
ok('دخول الويب يوصف المتصفح', (await (async () => {
  await signOut(evil.auth); await sleep(1100);
  await signInWithEmailAndPassword(evil.auth, EMAIL, PASS1);
  await evil.notify({device: {platform: 'web'}});
  return (await waitMail(4)).html.includes('متصفح');
})()));

console.log('\n== «مش أنا» ==');
const token = notMeToken(m1);
const bad = await fetch(`${NOT_ME}?t=${'x'.repeat(43)}`);
ok('رمز غير صحيح: صفحة «الرابط غير صالح»', bad.status === 410 &&
  (await bad.text()).includes('الرابط غير صالح'));
const before = await lookup(uid);
const page = await fetch(`${NOT_ME}?t=${token}`);
const pageHtml = await page.text();
ok('فتح الرابط يعرض التفاصيل وزر التأكيد', page.status === 200 &&
  pageHtml.includes('أمّن حسابي') && pageHtml.includes('Samsung SM-S918B'));
ok('صفحة آمنة: بلا كاش وبلا إطارات وبلا Referer',
  page.headers.get('cache-control') === 'no-store' &&
  page.headers.get('x-frame-options') === 'DENY' &&
  page.headers.get('referrer-policy') === 'no-referrer');
writeFileSync('not_me_sample.html', pageHtml);
const afterGet = await lookup(uid);
ok('مجرد فتح الرابط (برامج فحص البريد) ما بيغيّر شي',
  afterGet.validSince === before.validSince);

await sleep(1100);
const post = await fetch(`${NOT_ME}?t=${token}`, {
  method: 'POST', redirect: 'manual',
  headers: {'content-type': 'application/x-www-form-urlencoded'},
  body: `t=${token}`,
});
const loc = post.headers.get('location') || '';
ok('التأكيد يحوّل لصفحة تغيير كلمة المرور', post.status === 303 &&
  /mode=resetPassword/.test(loc) && /oobCode=/.test(loc), `${post.status} ${loc}`);
const afterPost = await lookup(uid);
ok('خروج من كل الأجهزة (إلغاء الجلسات)',
  Number(afterPost.validSince) > Number(before.validSince), `${before.validSince} → ${afterPost.validSince}`);
const oob = new URL(loc).searchParams.get('oobCode');
const PASS2 = 'pass-two-2';
await confirmPasswordReset(phone1.auth, oob, PASS2);
const fresh = iface('after-reset');
await rejects('بعد التغيير: القديمة تُرفض',
  signInWithEmailAndPassword(fresh.auth, EMAIL, PASS1), 'auth/');
ok('بعد التغيير: الجديدة تعمل',
  (await signInWithEmailAndPassword(fresh.auth, EMAIL, PASS2)).user.uid === uid);

// ───────────── حساب جوال ببريد في الملف الشخصي ─────────────
console.log('\n== حساب جوال ببريد في ملفه ==');
const PHONE = '+962790000111';
const PROFILE_EMAIL = 'phone.owner@example.com';
async function phoneSignIn() {
  const s = await idtk('accounts:sendVerificationCode', {phoneNumber: PHONE, recaptchaToken: 'x'});
  const code = (await smsCodes()).find(c => c.sessionInfo === s.body.sessionInfo).code;
  return (await idtk('accounts:signInWithPhoneNumber', {sessionInfo: s.body.sessionInfo, code})).body;
}
const p1 = await phoneSignIn();
const callAs = (idToken, data) => fetch(
  `http://127.0.0.1:5001/${PROJECT}/us-central1/notifySignIn`,
  {method: 'POST', headers: {'content-type': 'application/json', authorization: `Bearer ${idToken}`},
    body: JSON.stringify({data})}).then(r => r.json()).then(j => j.result ?? j.error);
ok('حساب جوال بلا بريد: ما في إيميل', (await callAs(p1.idToken, ANDROID)).reason === 'no-email');
await putDoc(`users/${p1.localId}`, {fullName: 'سارة', email: PROFILE_EMAIL});
await sleep(1100);
const p2 = await phoneSignIn();
const before5 = inbox.length;
ok('بعد إضافة بريد للملف: أُرسل', (await callAs(p2.idToken, ANDROID)).sent === true);
const m5 = await waitMail(before5 + 1);
ok('وصل لبريد الملف الشخصي وطريقة الدخول رمز الجوال',
  m5?.to?.text === PROFILE_EMAIL && m5.html.includes('رمز على رقم الجوال'));
const t5 = notMeToken(m5);
const post5 = await fetch(`${NOT_ME}?t=${t5}`, {
  method: 'POST', headers: {'content-type': 'application/x-www-form-urlencoded'}, body: `t=${t5}`,
});
ok('«مش أنا» لحساب جوال: خروج من الأجهزة بدون كلمة مرور', post5.status === 200 &&
  (await post5.text()).includes('تم تأمين حسابك'));
const alertDoc = await getDoc(`loginAlerts/${p2.localId}_${JSON.parse(
  Buffer.from(p2.idToken.split('.')[1], 'base64url')).auth_time}`);
ok('سجل التنبيه محفوظ بدون الرمز نفسه (بصمته فقط)',
  alertDoc.fields?.status?.stringValue === 'sent' && !JSON.stringify(alertDoc).includes(t5) &&
  Number(alertDoc.fields?.notMeCount?.integerValue) === 1, JSON.stringify(alertDoc.fields?.status));

const blocked = await fetch(`${FS}/v1/projects/${PROJECT}/databases/(default)/documents/loginAlerts`,
  {headers: {authorization: `Bearer ${p2.idToken}`}});
ok('التطبيق ما بيقدر يقرأ سجلات التنبيه', blocked.status === 403);

smtp.close();
console.log(`\n${pass} PASS / ${fail} FAIL`);
process.exit(fail ? 1 : 0);
