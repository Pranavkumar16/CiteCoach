#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
target=android/app/src/main/cpp/llama.cpp
if [ -f "$target/CMakeLists.txt" ]; then exit 0; fi
git clone --depth 1 --branch b7548 https://github.com/ggml-org/llama.cpp.git "$target"
