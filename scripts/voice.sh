#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=android/app/src/main/assets/voice-en
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
curl --fail --silent --show-error --location --retry 3 --max-time 180 https://alphacephei.com/vosk/models/vosk-model-small-en-us-0.15.zip -o "$tmp/model.zip"
echo "30f26242c4eb449f948e42cb302dd7a686cb29a3423a8367f99ff41780942498  $tmp/model.zip" | sha256sum -c -
unzip -q "$tmp/model.zip" -d "$tmp"
mkdir -p "$out"
cp -R "$tmp/vosk-model-small-en-us-0.15/." "$out/"
