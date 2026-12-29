// صفحة روابط إيميلات الحساب: تغيير كلمة المرور، تأكيد البريد، واستعادة بريد
// تغيّر. Firebase يضيف للرابط mode وoobCode وapiKey، والرمز لاستخدام واحد.
// الرمز لا يُستهلك بمجرد فتح الرابط (فاحصات البريد تفتح الروابط): لا بد من ضغطة.
(() => {
  // رقم مشروع Firebase: لا نقبل رابطاً يحمل مفتاح مشروع آخر.
  const PROJECT_NUMBER = '84763629903';
  const API = 'https://identitytoolkit.googleapis.com/v1/';
  const $ = (id) => document.getElementById(id);
  const query = new URLSearchParams(location.search);
  const mode = query.get('mode');
  const oobCode = query.get('oobCode');
  const key = query.get('apiKey');
  // الرمز سرّي: لا يبقى في شريط العنوان ولا في سجل المتصفح.
  history.replaceState(null, '', location.pathname);

  async function call(path, body) {
    let res;
    try {
      res = await fetch(`${API}${path}?key=${encodeURIComponent(key)}`, body && {
        method: 'POST',
        headers: {'content-type': 'application/json'},
        body: JSON.stringify(body),
      });
    } catch (e) {
      throw new Error('NETWORK');
    }
    const data = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(String(data.error?.message || 'UNKNOWN').split(' ')[0]);
    return data;
  }

  const ERRORS = {
    NETWORK: 'تعذّر الاتصال. تحقّق من الإنترنت وحاول مرة أخرى.',
    WEAK_PASSWORD: 'كلمة المرور ضعيفة، استخدم 6 أحرف على الأقل.',
    PASSWORD_DOES_NOT_MEET_REQUIREMENTS: 'كلمة المرور ضعيفة، جرّب كلمة أطول.',
    TOO_MANY_ATTEMPTS_TRY_LATER: 'محاولات كثيرة، انتظر قليلاً ثم حاول مرة أخرى.',
    USER_DISABLED: 'هذا الحساب موقوف. تواصل مع الدعم.',
  };
  const DEAD = ['EXPIRED_OOB_CODE', 'INVALID_OOB_CODE', 'USER_NOT_FOUND', 'EMAIL_NOT_FOUND'];
  const textFor = (e) => ERRORS[e.message] || 'حدث خطأ غير متوقع، حاول مرة أخرى.';

  function show(title, message) {
    $('title').textContent = title;
    $('message').textContent = message;
    document.title = `${title} · غيث`;
    $('form').hidden = true;
    $('action').hidden = true;
    $('title').focus();
  }
  const dead = () => show('الرابط لم يعد صالحاً', mode === 'resetPassword'
    ? 'انتهت مدته أو استُخدم من قبل. افتح تطبيق غيث واضغط «نسيت كلمة المرور؟» ليصلك رابط جديد.'
    : 'انتهت مدته أو استُخدم من قبل. اطلب رابطاً جديداً من التطبيق.');

  function button(label, run) {
    const b = $('action');
    b.textContent = label;
    b.hidden = false;
    b.disabled = false;
    b.onclick = async () => {
      b.disabled = true;
      await run();
    };
  }

  /** ينفّذ خطوة، ويعرض «الرابط لم يعد صالحاً» أو خطأ مع إعادة المحاولة. */
  async function step(run) {
    try {
      await run();
    } catch (e) {
      if (DEAD.includes(e.message)) return dead();
      show('تعذّر إكمال الطلب', textFor(e));
      button('إعادة المحاولة', () => step(run));
    }
  }

  function askPassword(email) {
    show('كلمة مرور جديدة', `لحسابك ${'\u2066'}${email}${'\u2069'}`);
    $('email').value = email;
    $('form').hidden = false;
    $('show').onchange = () => {
      for (const id of ['password', 'confirm']) $(id).type = $('show').checked ? 'text' : 'password';
    };
    $('form').onsubmit = async (event) => {
      event.preventDefault();
      if ($('save').disabled) return;
      const newPassword = $('password').value;
      const error = newPassword.length < 6 ? 'كلمة المرور 6 أحرف على الأقل.'
        : newPassword !== $('confirm').value ? 'كلمتا المرور غير متطابقتين.' : '';
      $('error').textContent = error;
      if (error) return;
      $('save').disabled = true;
      try {
        await call('accounts:resetPassword', {oobCode, newPassword});
        $('form').reset();
        show('تغيّرت كلمة المرور', 'ارجع لتطبيق غيث وادخل ببريدك وكلمة المرور الجديدة.');
      } catch (e) {
        if (DEAD.includes(e.message)) dead();
        else $('error').textContent = textFor(e);
      } finally {
        $('save').disabled = false;
      }
    };
    $('password').focus();
  }

  step(async () => {
    if (!oobCode || !key || !['resetPassword', 'verifyEmail', 'recoverEmail'].includes(mode)) {
      return show('الرابط غير مكتمل', 'افتح الرابط من الإيميل نفسه، أو اطلب رابطاً جديداً من التطبيق.');
    }
    const project = await call('projects');
    if (String(project.projectId) !== PROJECT_NUMBER) return dead();

    if (mode === 'verifyEmail') {
      show('تأكيد البريد', 'اضغط الزر لتأكيد أن هذا البريد لك.');
      return button('تأكيد بريدي', () => step(async () => {
        await call('accounts:update', {oobCode});
        show('تأكّد بريدك', 'ارجع لتطبيق غيث وكمّل من هناك.');
      }));
    }
    // بلا كلمة جديدة: يفحص الرمز ويعيد البريد دون استهلاكه.
    const {email} = await call('accounts:resetPassword', {oobCode});
    if (mode === 'resetPassword') return askPassword(email);
    show('استعادة بريد حسابك', `بنرجّع بريد الدخول إلى ${'\u2066'}${email}${'\u2069'}.`);
    button('استعادة البريد', () => step(async () => {
      await call('accounts:update', {oobCode});
      show('رجع بريدك', 'إذا ما كنت أنت من غيّره، غيّر كلمة المرور من التطبيق.');
    }));
  });
})();
