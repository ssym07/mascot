#!/bin/zsh
# ベクター描画、またはイラストアトラスからスプライトを生成する。
#   ./scripts/generate_sprites.sh penguin [preview.png]
#   ./scripts/generate_sprites.sh neko [preview.png]
#   ./scripts/generate_sprites.sh inu [preview.png]
#   ./scripts/generate_sprites.sh kitsune [preview.png]
#   ./scripts/generate_sprites.sh luna [preview.png]
# コンパイラと SDK の版が合わないときは SDKROOT で SDK を指定する（build_app.sh と同じ）
set -euo pipefail
cd "$(dirname "$0")/.."
name="${1:?キャラ名（penguin / neko / inu / kitsune / luna）を指定してください}"
shift
mkdir -p build
swiftc -O "scripts/generate_${name}_sprites.swift" -o "build/generate_${name}_sprites"
"./build/generate_${name}_sprites" "$PWD" "$@"
