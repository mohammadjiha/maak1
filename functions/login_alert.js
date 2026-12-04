// تنبيه الدخول: إيميل مع كل تسجيل دخول ناجح فيه الوقت والجهاز، وزر «مش أنا»
// يفتح صفحة آمنة تسجّل خروج الحساب من كل الأجهزة ثم تفتح صفحة تغيير كلمة
// المرور. القوالب والتنسيق هنا دوال خالصة بلا Firebase حتى تُختبر وحدها.
const {createHash, randomBytes} = require("crypto");

/** صلاحية رابط «مش أنا» من وقت الدخول. */
const NOT_ME_TTL_MS = 7 * 24 * 60 * 60 * 1000;

/** أقصى عمر للدخول الذي نقبل التنبيه عنه (بالثواني من auth_time). */
const MAX_SIGN_IN_AGE_S = 15 * 60;

/** ألوان هوية غيث (lib/src/core/theme/app_colors.dart). */
const C = {
  primary: "#1971BB",
  primaryDark: "#155E9C",
  navy: "#0F4C81",
  water50: "#EEF7FD",
  water100: "#DCEEFB",
  water400: "#4BA3E3",
  background: "#F5F9FC",
  text: "#0B2540",
  muted: "#5B7087",
  border: "#DCE7F0",
  danger: "#E53935",
  dangerSoft: "#FDECEC",
};

const FONT = "'IBM Plex Sans Arabic','Segoe UI',Tahoma,Arial,sans-serif";

/** يهرّب النص قبل وضعه داخل HTML. */
function esc(s) {
  return String(s == null ? "" : s)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
      .replace(/'/g, "&#39;");
}

/** نص قصير نظيف من مدخلات العميل: بلا أسطر أو رموز تحكم، وبطول محدود. */
function clean(s, max = 60) {
  if (typeof s !== "string") return "";
  // eslint-disable-next-line no-control-regex
  return s.replace(/[\u0000-\u001f\u007f]/g, " ").replace(/\s+/g, " ")
      .trim().slice(0, max);
}

/** وقت الدخول بتوقيت عمّان، مثل «الجمعة، 4 كانون الأول 2026 في 8:32 م». */
function formatAmmanTime(date) {
  return new Intl.DateTimeFormat("ar-JO-u-nu-latn", {
    timeZone: "Asia/Amman",
    weekday: "long",
    day: "numeric",
    month: "long",
    year: "numeric",
    hour: "numeric",
    minute: "2-digit",
  }).format(date) + " (بتوقيت عمّان)";
}

/** متصفح ونظام من User-Agent، لدخول لوحة المشرف من الويب. */
function describeUserAgent(ua) {
  ua = String(ua || "");
  const browser =
    /Edg\//.test(ua) ? "Edge" :
    /OPR\/|Opera/.test(ua) ? "Opera" :
    /SamsungBrowser/.test(ua) ? "Samsung Internet" :
    /Firefox\//.test(ua) ? "Firefox" :
    /Chrome\//.test(ua) ? "Chrome" :
    /Safari\//.test(ua) ? "Safari" : "";
  const os =
    /iPhone/.test(ua) ? "iPhone" :
    /iPad/.test(ua) ? "iPad" :
    /Android/.test(ua) ? "Android" :
    /Windows/.test(ua) ? "Windows" :
    /Mac OS X|Macintosh/.test(ua) ? "Mac" :
    /Linux/.test(ua) ? "Linux" : "";
  if (browser && os) return `متصفح ${browser} على ${os}`;
  if (browser || os) return `متصفح ${browser || os}`;
  return "متصفح ويب";
}

/**
 * وصف الجهاز كما يظهر في الإيميل. [info] من التطبيق:
 * {platform, model, os, app}؛ ودخول الويب يُوصف من User-Agent.
 */
function describeDevice(info, userAgent) {
  info = info && typeof info === "object" ? info : {};
  const platform = clean(info.platform, 20).toLowerCase();
  if (platform === "web") return describeUserAgent(userAgent);
  const model = clean(info.model);
  const os = clean(info.os, 40);
  const parts = [model, os].filter(Boolean);
  if (parts.length) return parts.join(" · ");
  if (platform === "android") return "جهاز أندرويد";
  if (platform === "ios") return "آيفون";
  return "جهاز غير معروف";
}

/** طريقة الدخول بالعربي من مزوّد Firebase في التوكن. */
function describeMethod(provider) {
  if (provider === "phone") return "رمز على رقم الجوال";
  if (provider === "password") return "البريد الإلكتروني وكلمة المرور";
  return "";
}

/** رمز «مش أنا» عشوائي، وبصمته التي تُخزَّن بدلاً منه. */
function newToken() {
  const token = randomBytes(32).toString("base64url");
  return {token, hash: hashToken(token)};
}

function hashToken(token) {
  return createHash("sha256").update(String(token)).digest("hex");
}

/** صف تفاصيل (أيقونة، عنوان، قيمة) في جدول الإيميل. */
function detailRow(icon, label, value, ltr = false) {
  return `
<tr>
  <td style="padding:12px 0;border-bottom:1px solid ${C.border};width:40px;vertical-align:top;font-size:20px;line-height:24px;">${icon}</td>
  <td style="padding:12px 0;border-bottom:1px solid ${C.border};vertical-align:top;">
    <div style="font-size:12px;line-height:18px;color:${C.muted};">${esc(label)}</div>
    <div style="font-size:15px;line-height:22px;color:${C.text};font-weight:600;${ltr ? "direction:ltr;unicode-bidi:embed;text-align:right;" : ""}">${esc(value)}</div>
  </td>
</tr>`;
}

/**
 * إيميل «تسجيل دخول إلى حسابك». جداول وأنماط مضمّنة لأن عملاء البريد
 * (Gmail وOutlook) يتجاهلون معظم CSS، وعرض أقصى 560px يتمدد على الموبايل.
 * @return {{subject: string, html: string, text: string}}
 */
function renderLoginAlertEmail({name, when, device, method, ip, notMeUrl}) {
  const subject = "تسجيل دخول إلى حسابك";
  const hello = name ? `مرحباً ${name}،` : "مرحباً،";
  const rows = [
    detailRow("🕒", "الوقت", when),
    detailRow("📱", "الجهاز", device),
    method ? detailRow("🔑", "طريقة الدخول", method) : "",
    ip ? detailRow("🌐", "عنوان IP", ip, true) : "",
  ].join("");

  const html = `<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light">
<meta name="supported-color-schemes" content="light">
<title>${esc(subject)}</title>
<style>
  @media (max-width:600px){
    .wrap{padding:12px 8px !important;}
    .card{padding:24px 18px !important;}
    .btn a{display:block !important;}
  }
</style>
</head>
<body style="margin:0;padding:0;background:${C.background};-webkit-text-size-adjust:100%;">
<div style="display:none;max-height:0;overflow:hidden;opacity:0;color:transparent;">تم تسجيل الدخول إلى حسابك في غيث من ${esc(device)}. إذا ما كنت أنت، اضغط «مش أنا».</div>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:${C.background};">
<tr><td class="wrap" align="center" style="padding:28px 16px;">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" dir="rtl" style="max-width:560px;font-family:${FONT};text-align:right;">

    <!-- الترويسة -->
    <tr><td align="center" bgcolor="${C.primary}" style="background:${C.primary};background-image:linear-gradient(135deg,${C.water400} 0%,${C.primary} 55%,${C.navy} 100%);border-radius:20px 20px 0 0;padding:28px 24px 24px;">
      <div style="font-size:30px;line-height:36px;">💧</div>
      <div style="font-size:26px;line-height:34px;font-weight:700;color:#ffffff;letter-spacing:0;">غيث</div>
      <div style="font-size:13px;line-height:20px;color:${C.water100};">تنبيه أمان لحسابك</div>
    </td></tr>

    <!-- البطاقة -->
    <tr><td class="card" bgcolor="#ffffff" style="background:#ffffff;padding:32px 28px;border-radius:0 0 20px 20px;box-shadow:0 8px 24px rgba(30,123,200,0.10);">
      <h1 style="margin:0 0 8px;font-size:22px;line-height:32px;color:${C.text};font-weight:700;">تسجيل دخول إلى حسابك</h1>
      <p style="margin:0 0 4px;font-size:15px;line-height:24px;color:${C.text};">${esc(hello)}</p>
      <p style="margin:0 0 20px;font-size:15px;line-height:24px;color:${C.muted};">تم تسجيل الدخول إلى حسابك في غيث بنجاح. هاي تفاصيل العملية:</p>

      <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background:${C.water50};border-radius:14px;padding:4px 16px;">
        <tr><td style="padding:4px 16px;">
          <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0">${rows}
          </table>
        </td></tr>
      </table>

      <p style="margin:20px 0 0;font-size:14px;line-height:22px;color:${C.muted};">✅ إذا كنت أنت، ما في داعي تعمل أي شي.</p>

      <!-- مش أنا -->
      <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="margin-top:24px;background:${C.dangerSoft};border-radius:14px;">
        <tr><td style="padding:20px 18px;" align="center">
          <div style="font-size:16px;line-height:24px;font-weight:700;color:${C.text};margin-bottom:4px;">ما تعرّفت على هذا الدخول؟</div>
          <div style="font-size:14px;line-height:22px;color:${C.muted};margin-bottom:16px;">أمّن حسابك فوراً: بنسجّل خروجه من كل الأجهزة وبتختار كلمة مرور جديدة.</div>
          <table role="presentation" cellpadding="0" cellspacing="0" border="0" class="btn" align="center"><tr>
            <td align="center" bgcolor="${C.danger}" style="border-radius:12px;background:${C.danger};">
              <a href="${esc(notMeUrl)}" target="_blank" style="display:inline-block;padding:14px 44px;font-family:${FONT};font-size:17px;line-height:24px;font-weight:700;color:#ffffff;text-decoration:none;border-radius:12px;">مش أنا</a>
            </td>
          </tr></table>
          <div style="font-size:12px;line-height:18px;color:${C.muted};margin-top:12px;">الرابط صالح لمدة 7 أيام.</div>
        </td></tr>
      </table>
    </td></tr>

    <!-- التذييل -->
    <tr><td align="center" style="padding:20px 16px 8px;font-size:12px;line-height:20px;color:${C.muted};">
      وصلك هذا الإيميل لأنه في تسجيل دخول جديد على حسابك في غيث، ويوصلك مع كل دخول لحماية حسابك.<br>
      فريق غيث ما رح يطلب منك كلمة المرور أو رمز التحقق أبداً.
    </td></tr>
  </table>
</td></tr>
</table>
</body>
</html>`;

  const text = [
    subject,
    "",
    hello,
    "تم تسجيل الدخول إلى حسابك في غيث بنجاح.",
    "",
    `الوقت: ${when}`,
    `الجهاز: ${device}`,
    method ? `طريقة الدخول: ${method}` : "",
    ip ? `عنوان IP: ${ip}` : "",
    "",
    "إذا كنت أنت، ما في داعي تعمل أي شي.",
    "ما تعرّفت على هذا الدخول؟ اضغط «مش أنا» لتأمين حسابك:",
    notMeUrl,
  ].filter((l, i, a) => l !== "" || a[i - 1] !== "").join("\n");

  return {subject, html, text};
}

/** صفحة ويب بنفس هوية الإيميل، لصفحة «مش أنا». */
function renderPage({title, body, tone = "info"}) {
  const accent = tone === "danger" ? C.danger : tone === "ok" ? "#2E9E5B" : C.primary;
  return `<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>${esc(title)} · غيث</title>
<style>
  *{box-sizing:border-box}
  body{margin:0;background:${C.background};font-family:${FONT};color:${C.text};}
  .wrap{max-width:520px;margin:0 auto;padding:24px 16px;}
  .head{background:linear-gradient(135deg,${C.water400},${C.primary} 55%,${C.navy});color:#fff;border-radius:20px 20px 0 0;padding:24px;text-align:center}
  .head .logo{font-size:24px;font-weight:700}
  .card{background:#fff;border-radius:0 0 20px 20px;padding:28px 22px;box-shadow:0 8px 24px rgba(30,123,200,.10)}
  h1{font-size:21px;margin:0 0 10px;color:${accent}}
  p{font-size:15px;line-height:1.8;margin:0 0 12px;color:${C.text}}
  .muted{color:${C.muted};font-size:13px}
  .box{background:${C.water50};border-radius:14px;padding:14px 16px;margin:16px 0}
  .box div{font-size:14px;line-height:1.9}
  .box b{color:${C.muted};font-weight:500}
  button{width:100%;border:0;border-radius:14px;background:${C.danger};color:#fff;font:700 17px ${FONT};padding:16px;cursor:pointer;margin-top:8px}
  button:active{opacity:.85}
  ul{padding-inline-start:20px;margin:0 0 12px} li{font-size:14px;line-height:1.9}
</style>
</head>
<body><div class="wrap">
  <div class="head"><div style="font-size:26px">💧</div><div class="logo">غيث</div></div>
  <div class="card"><h1>${esc(title)}</h1>${body}</div>
</div></body>
</html>`;
}

module.exports = {
  NOT_ME_TTL_MS,
  MAX_SIGN_IN_AGE_S,
  esc,
  clean,
  formatAmmanTime,
  describeDevice,
  describeUserAgent,
  describeMethod,
  newToken,
  hashToken,
  renderLoginAlertEmail,
  renderPage,
};
