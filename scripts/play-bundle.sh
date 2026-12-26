#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${THINKLY_KEYSTORE:?Supply upload keystore path}"
: "${THINKLY_KEY_ALIAS:?Supply upload key alias}"
: "${THINKLY_STORE_PASSWORD:?Supply keystore password}"
: "${THINKLY_KEY_PASSWORD:?Supply key password}"
: "${THINKLY_CERT_SHA256:?Supply registered upload certificate fingerprint}"
bash scripts/setup_llama.sh
bash scripts/voice.sh
flutter pub get
flutter test --no-pub
flutter build appbundle --release --target-platform android-arm64
bundle=build/app/outputs/bundle/release/app-release.aab
unzip -tq "$bundle"
unzip -tq "$bundle" base/assets/voice-en/am/final.mdl base/lib/arm64-v8a/libcitecoach_llm.so base/lib/arm64-v8a/libapp.so
jarsigner -verify "$bundle" | grep 'jar verified'
actual=$(keytool -printcert -jarfile "$bundle" | awk '/SHA256:/{print $2;exit}' | tr -d ':' | tr '[:upper:]' '[:lower:]')
test "$actual" = "$THINKLY_CERT_SHA256"
if [[ -n "${BUNDLETOOL_JAR:-}" ]]; then
 java -jar "$BUNDLETOOL_JAR" validate --bundle="$bundle"
 java -jar "$BUNDLETOOL_JAR" dump config --bundle="$bundle" | grep PAGE_ALIGNMENT_16K
fi
cp "$bundle" Thinkly.aab
if [[ -z "${THINKLY_PLAY_PUBLIC_KEY:-}" ]]; then
 echo 'First upload only. Play purchases disabled until the app licensing key is provided.'
fi
