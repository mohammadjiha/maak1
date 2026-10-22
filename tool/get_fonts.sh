#!/usr/bin/env bash
# ينزّل خط غيث (IBM Plex Sans Arabic — رخصة SIL OFL) إلى assets/fonts.
# شغّله مرة واحدة من جذر المشروع:  bash tool/get_fonts.sh
set -euo pipefail

cd "$(dirname "$0")/.."
mkdir -p assets/fonts

base="https://github.com/google/fonts/raw/main/ofl/ibmplexsansarabic"
for weight in Regular Medium SemiBold Bold; do
  file="IBMPlexSansArabic-${weight}.ttf"
  echo "⬇  ${file}"
  curl -fsSL -o "assets/fonts/${file}" "${base}/${file}"
done

echo "✅ تم تنزيل الخط إلى assets/fonts — شغّل: flutter pub get"
