// لقطة العمولة: عند تسليم الطلب تُحفظ النسبة المطبّقة يومها ومبلغها على الطلب
// نفسه، فلا يعيد تغيير النسبة لاحقاً كتابة ديون الماضي (GHA-05)، وتحسب لوحة
// المشرف وتطبيق صاحب المحطة وحذف الحساب نفس الرقم من نفس المصدر.
//
// أساس العمولة كما هو اليوم: إجمالي الطلب (الأصناف + التوصيل + الطابق).

const DEFAULT_RATE = 0.10;

/**
 * النسبة الفعلية لمحطة: نسبتها الخاصة (كسر عشري) إن كانت أكبر من صفر، وإلا
 * نسبة المنصّة (config/platform.commissionRate، نسبة مئوية)، وإلا 10%.
 * نفس قاعدة التطبيق (resolveCommissionRate) ولوحة الويب.
 * @param {*} stationRate
 * @param {*} platformPct
 * @return {number}
 */
function resolveRate(stationRate, platformPct) {
  if (typeof stationRate === "number" && Number.isFinite(stationRate) &&
      stationRate > 0 && stationRate <= 1) {
    return stationRate;
  }
  if (typeof platformPct === "number" && Number.isFinite(platformPct) &&
      platformPct > 0 && platformPct <= 100) {
    return platformPct / 100;
  }
  return DEFAULT_RATE;
}

/** تقريب لثلاث منازل (فلس). */
const round3 = (x) => Math.round(x * 1000) / 1000;

/**
 * هل يحتاج هذا التحديث لقطة عمولة؟ الطلب صار «تم التوصيل» الآن، ليس تجريبياً،
 * ولا لقطة عليه بعد.
 * @param {object|undefined} before
 * @param {object|undefined} after
 * @return {boolean}
 */
function needsSnapshot(before, after) {
  return !!after && after.status === "delivered" &&
    (!before || before.status !== "delivered") &&
    !after.isTest && typeof after.commissionAmount !== "number";
}

/**
 * حقول اللقطة لطلب بإجمالي [total] ونسبة [rate].
 * @param {*} total
 * @param {number} rate
 * @return {{commissionRate: number, commissionBase: number,
 *   commissionAmount: number}}
 */
function snapshotFields(total, rate) {
  const base = Number(total);
  const safeBase = Number.isFinite(base) && base > 0 ? base : 0;
  return {
    commissionRate: rate,
    commissionBase: round3(safeBase),
    commissionAmount: round3(safeBase * rate),
  };
}

/**
 * عمولة طلب موصَّل: لقطته إن وُجدت، وإلا (طلب سُلّم قبل اللقطة) إجماليه ×
 * النسبة الحالية.
 * @param {object} o
 * @param {number} currentRate
 * @return {number}
 */
function orderCommission(o, currentRate) {
  if (typeof o.commissionAmount === "number" &&
      Number.isFinite(o.commissionAmount)) {
    return o.commissionAmount;
  }
  return (Number(o.total) || 0) * currentRate;
}

/**
 * مجموع عمولة طلبات محطة الموصَّلة غير التجريبية.
 * @param {Array<object>} orders
 * @param {number} currentRate
 * @return {number}
 */
function deliveredCommission(orders, currentRate) {
  return orders
      .filter((o) => o.status === "delivered" && !o.isTest)
      .reduce((s, o) => s + orderCommission(o, currentRate), 0);
}

module.exports = {DEFAULT_RATE, resolveRate, needsSnapshot, snapshotFields,
  orderCommission, deliveredCommission, round3};
