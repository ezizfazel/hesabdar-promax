#!/usr/bin/env bash
# امضای ثابت اپ. کلید فقط در Secret گیت‌هاب با نام PROMAX_SIGN_KEY است و هیچ‌وقت در کد نمی‌آید.
#   sign.sh setup        قبل از ساخت: آماده کردن کلید و وصل کردنش به Gradle
#   sign.sh check <apk>  بعد از ساخت: اپ واقعاً با همین کلید امضا شده باشد
set -euo pipefail
umask 077
W="${RUNNER_TEMP:?}/promax-sign"
fail() { echo "::error::$1"; exit 1; }
print() { openssl x509 -in "$W/cert.pem" -noout -fingerprint -sha256 | cut -d= -f2 | tr -d ':' | tr 'A-F' 'a-f'; }

case "${1:-}" in
setup)
  mkdir -p "$W"
  if [ -n "${PROMAX_SIGN_KEY:-}" ]; then
    printf %s "$PROMAX_SIGN_KEY" | tr -d '[:space:]' | base64 -d > "$W/all.pem" 2>/dev/null || fail 'کلید امضا کامل کپی نشده است.'
    openssl pkey -in "$W/all.pem" -out "$W/key.pem" 2>/dev/null || fail 'کلید امضا خوانده نشد؛ دوباره کامل کپی شود.'
    openssl x509 -in "$W/all.pem" -out "$W/cert.pem" 2>/dev/null || fail 'گواهی کلید امضا خوانده نشد؛ دوباره کامل کپی شود.'
    echo 'امضای ثابت'
  elif [ "${GITHUB_REF:-}" = refs/heads/main ]; then
    fail 'کلید امضا (PROMAX_SIGN_KEY) در تنظیمات گیت‌هاب ذخیره نشده است؛ نسخه‌ی اصلی بدون آن ساخته نمی‌شود.'
  else
    openssl req -x509 -newkey rsa:2048 -nodes -keyout "$W/key.pem" -out "$W/cert.pem" -days 30 -subj '/CN=Promax temporary' 2>/dev/null
    echo '::warning::کلید ثابت نیست؛ این نسخه‌ی آزمایشی با کلید موقت امضا شد.'
  fi
  [ "$(openssl pkey -in "$W/key.pem" -pubout)" = "$(openssl x509 -in "$W/cert.pem" -noout -pubkey)" ] || fail 'کلید و گواهی به هم نمی‌خورند.'
  P=$(openssl rand -hex 24); echo "::add-mask::$P"
  P="$P" openssl pkcs12 -export -inkey "$W/key.pem" -in "$W/cert.pem" -name promax -passout env:P -out "$W/promax.p12"
  rm -f "$W/all.pem" "$W/key.pem"
  { echo "PROMAX_KS=$W/promax.p12"; echo "PROMAX_KS_PASS=$P"; } >> "${GITHUB_ENV:?}"
  cat >> android/app/build.gradle.kts <<'K'

android {
    signingConfigs {
        create("promax") {
            storeFile = file(System.getenv("PROMAX_KS"))
            storePassword = System.getenv("PROMAX_KS_PASS")
            keyAlias = "promax"
            keyPassword = System.getenv("PROMAX_KS_PASS")
        }
    }
    buildTypes { getByName("release") { signingConfig = signingConfigs.getByName("promax") } }
}
K
  echo "اثر انگشت کلید: $(print)"
  ;;
check)
  S=$(ls -d "${ANDROID_HOME:?}"/build-tools/*/ | sort -V | tail -1)apksigner
  G=$("$S" verify --print-certs "$2" | grep -oiE 'certificate SHA-256 digest: [0-9a-f]{64}' | head -1 | awk '{print $NF}')
  [ "$G" = "$(print)" ] || fail 'اپ با کلید درست امضا نشده است.'
  echo "امضا درست است: $G"
  rm -rf "$W"
  ;;
*) fail 'setup یا check' ;;
esac
