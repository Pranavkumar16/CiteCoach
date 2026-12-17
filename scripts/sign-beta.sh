#!/usr/bin/env bash
set -euo pipefail
: "${BETA_STORE:?Set private keystore path}" "${BETA_PASS:?Supply keystore password}" "${APK_SIGNER_JAR:?Set path to Android apksigner.jar}"
test -f "$BETA_STORE"
test "$1" != "$2"
java -jar "$APK_SIGNER_JAR" sign --ks "$BETA_STORE" --ks-pass env:BETA_PASS --ks-key-alias thinklybeta --v4-signing-enabled false --out "$2" "$1"
java -jar "$APK_SIGNER_JAR" verify --verbose --print-certs "$2"
