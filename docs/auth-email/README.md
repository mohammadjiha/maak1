# إيميل «نسيت كلمة المرور»

- `docs/auth-email/reset_password.html`: نص الإيميل، يُلصق في لوحة Firebase.
- `hosting/account`: الصفحة التي يفتحها الرابط (تغيير كلمة المرور، وتأكيد البريد).

## الإعداد (مرة واحدة)

1. أنشئ موقع الصفحة وانشره. موقع منفصل، فلا يمسّ أي موقع آخر في المشروع:

   ```
   firebase hosting:sites:create maak-app-4f605-account
   firebase deploy --only hosting:account
   ```

   إذا كان الاسم محجوزاً اختر غيره، وغيّره في `.firebaserc` وفي رابط الشعار داخل `reset_password.html`.

2. من Firebase Console ← Authentication ← Templates:
   - **Template language**: العربية.
   - **Password reset** ← تعديل: اسم المرسل `غيث`، والعنوان `تغيير كلمة المرور في غيث`،
     والصق محتوى `reset_password.html` كاملاً في خانة الرسالة. اترك `%LINK%` و`%EMAIL%` كما هما.
   - **Customize action URL**: `https://maak-app-4f605-account.web.app/action`

3. جرّب «نسيت كلمة المرور؟» من التطبيق على بريد Gmail، وتأكد من شكل الرسالة والصفحة.
