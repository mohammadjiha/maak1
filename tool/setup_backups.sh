#!/usr/bin/env bash
# النسخ الاحتياطي لقاعدة بيانات غيث (Firestore) — يُشغَّل مرة واحدة.
#
# ينشئ:
#   1) نسخة يومية تُحفظ 7 أيام.
#   2) نسخة أسبوعية (كل جمعة) تُحفظ 14 أسبوع.
#   3) الاسترجاع لأي لحظة خلال آخر 7 أيام (PITR) — مفيد لو انحذفت بيانات بالغلط.
#
# التشغيل (بحساب صاحب المشروع):
#   gcloud auth login
#   bash tool/setup_backups.sh
#
# يتطلب خطة Blaze. الإعادة آمنة: لو الجدول موجود بيطلع خطأ «already exists» وبنكمل.
set -uo pipefail

PROJECT="${PROJECT:-maak-app-4f605}"
DB="(default)"

echo "== المشروع: $PROJECT"

echo "== نسخة يومية (تُحفظ 7 أيام)"
gcloud firestore backups schedules create --project="$PROJECT" \
  --database="$DB" --recurrence=daily --retention=7d || true

echo "== نسخة أسبوعية كل جمعة (تُحفظ 14 أسبوع)"
gcloud firestore backups schedules create --project="$PROJECT" \
  --database="$DB" --recurrence=weekly --day-of-week=FRI --retention=14w || true

echo "== تفعيل الاسترجاع لأي لحظة (PITR)"
gcloud firestore databases update --project="$PROJECT" \
  --database="$DB" --enable-pitr

echo "== منع حذف قاعدة البيانات بالغلط"
gcloud firestore databases update --project="$PROJECT" \
  --database="$DB" --delete-protection

echo
echo "== جداول النسخ الحالية:"
gcloud firestore backups schedules list --project="$PROJECT" --database="$DB"
echo
echo "تمام. جرّب الاسترجاع مرة (docs/LAUNCH_RUNBOOK.md، قسم «جرّب الاسترجاع»)."
