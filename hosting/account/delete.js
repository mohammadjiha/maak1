// صفحة حذف الحساب على الويب (مطلوبة من Google Play): صاحب الحساب يدخل ببريده
// وكلمة مروره ويحذف حسابه نهائياً بدون التطبيق. نفس خطوات التطبيق (purge.js).
(() => {
  firebase.initializeApp({
    apiKey: 'AIzaSyApZcNdlRU2acEOOIySfx-vyn6y-J4L9uA',
    authDomain: 'maak-app-4f605.firebaseapp.com',
    projectId: 'maak-app-4f605',
    storageBucket: 'maak-app-4f605.firebasestorage.app',
    appId: '1:84763629903:web:2e9d29630a41d2b88d4d3a',
  });
  const auth = firebase.auth();
  const db = firebase.firestore();
  const storage = firebase.storage();
  // تشغيل محلي = المحاكي (للاختبار فقط)، لا المشروع الحقيقي.
  if (['localhost', '127.0.0.1'].includes(location.hostname)) {
    auth.useEmulator('http://127.0.0.1:9099');
    db.useEmulator('127.0.0.1', 8080);
    storage.useEmulator('127.0.0.1', 9199);
  }
  auth.setPersistence(firebase.auth.Auth.Persistence.NONE);

  const $ = (id) => document.getElementById(id);
  const say = (title, message) => {
    $('title').textContent = title;
    $('message').textContent = message;
    $('title').focus();
  };
  const ERRORS = {
    'auth/invalid-credential': 'البريد أو كلمة المرور غير صحيحة.',
    'auth/wrong-password': 'البريد أو كلمة المرور غير صحيحة.',
    'auth/user-not-found': 'البريد أو كلمة المرور غير صحيحة.',
    'auth/invalid-email': 'اكتب بريداً صحيحاً.',
    'auth/too-many-requests': 'محاولات كثيرة، انتظر قليلاً ثم حاول مرة أخرى.',
    'auth/user-disabled': 'هذا الحساب موقوف. راسلنا على البريد بالأسفل.',
    'auth/network-request-failed': 'تعذّر الاتصال. تحقّق من الإنترنت وحاول مرة أخرى.',
  };
  let profile = null;

  async function finish() {
    const uid = auth.currentUser.uid;
    await GhaithPurge.purge(db, storage, uid, profile && profile.stationId);
    await auth.currentUser.delete();
    $('login').hidden = true;
    $('confirm').hidden = true;
    say('انحذف حسابك', 'انحذف حسابك وبياناتك نهائياً. بقيت السجلات المالية فقط بدون بياناتك.');
  }

  $('login').addEventListener('submit', async (e) => {
    e.preventDefault();
    $('error').textContent = '';
    const email = $('email').value.trim();
    const password = $('password').value;
    if (!email || !password) { $('error').textContent = 'اكتب البريد وكلمة المرور.'; return; }
    $('signin').disabled = true;
    try {
      const {user} = await auth.signInWithEmailAndPassword(email, password);
      // حساب بدأ حذفه (أو حذفه المشرف): نكمل الحذف مباشرة.
      if ((await db.collection('deletedAccounts').doc(user.uid).get()).exists) {
        await finish();
        return;
      }
      const snap = await db.collection('users').doc(user.uid).get();
      profile = snap.exists ? snap.data() : null;
      if (profile && (profile.blocked || profile.disabled)) {
        await auth.signOut();
        $('error').textContent = 'هذا الحساب موقوف من الإدارة. راسلنا على البريد بالأسفل لحذفه.';
        return;
      }
      $('login').hidden = true;
      $('confirm').hidden = false;
      say('متأكد؟', `بنحذف الحساب ${user.email} نهائياً، وما في تراجع.`);
    } catch (err) {
      $('error').textContent = ERRORS[err.code] || 'حدث خطأ غير متوقع، حاول مرة أخرى.';
    } finally {
      $('signin').disabled = false;
    }
  });

  $('sure').addEventListener('change', () => { $('delete').disabled = !$('sure').checked; });
  $('cancel').addEventListener('click', async () => {
    await auth.signOut();
    location.reload();
  });

  $('delete').addEventListener('click', async () => {
    $('error2').textContent = '';
    $('delete').disabled = true;
    const uid = auth.currentUser.uid;
    const isOwner = profile && profile.accountType === 'station_owner';
    const stationId = isOwner ? (profile.stationId || uid) : null;
    try {
      if (profile) {
        await GhaithPurge.ensureNoOpenOrders(db, uid, stationId);
        if (stationId && (await db.collection('stations').doc(stationId).get()).exists) {
          const debt = await GhaithPurge.unpaidCommission(db, uid, stationId);
          if (debt > 0.01) {
            throw new GhaithPurge.Blocked(`على محطتك عمولة غير مسدّدة (${debt.toFixed(2)} د.أ). سدّدها للإدارة، وبعدها احذف حسابك.`);
          }
        }
        await GhaithPurge.markDeleted(db, uid, {byAdmin: false,
          accountType: isOwner ? 'station_owner' : 'customer', stationId});
      } else {
        // حساب دخول بلا ملف (لم يكمل التسجيل): لا بيانات تُمسح غير حساب الدخول.
        await auth.currentUser.delete();
        $('confirm').hidden = true;
        say('انحذف حسابك', 'انحذف حساب الدخول نهائياً.');
        return;
      }
      await finish();
    } catch (err) {
      $('error2').textContent = err instanceof GhaithPurge.Blocked
        ? err.message
        : 'تعذّر إكمال الحذف. أعد المحاولة، وإن تكرر راسلنا على البريد بالأسفل.';
      $('delete').disabled = !$('sure').checked;
    }
  });
})();
