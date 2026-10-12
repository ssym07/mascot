#!/bin/zsh
# .app のアイコン（DeskPal/Resources/AppIcon.icns）を生成する。
#   ./scripts/generate_app_icon.sh [preview.png]
# コンパイラと SDK の版が合わないときは SDKROOT で SDK を指定する（build_app.sh と同じ）
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
swiftc -O scripts/generate_app_icon/main.swift DeskPal/App/BearIcon.swift -o build/generate_app_icon
./build/generate_app_icon "$PWD" "$@"
iconutil -c icns build/AppIcon.iconset -o DeskPal/Resources/AppIcon.icns
echo "wrote DeskPal/Resources/AppIcon.icns"
