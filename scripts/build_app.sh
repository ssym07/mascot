#!/bin/zsh
# DeskPal.app を build/ に組み立てる（Ad-hoc 署名）。
# SwiftPM を使わず swiftc で直接ビルドするので、Xcode がなくても Command Line Tools だけで動く。
#
#   ./scripts/build_app.sh
#   SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk ./scripts/build_app.sh
#     （コンパイラと SDK の版が合わないときは、合う SDK を SDKROOT で指定する）
set -euo pipefail
cd "$(dirname "$0")/.."

TARGET="$(uname -m)-apple-macos13.0"
OBJ="build/obj"
APP="build/DeskPal.app"
rm -rf "$OBJ" "$APP"
mkdir -p "$OBJ" "$APP/Contents/MacOS" "$APP/Contents/Resources"

# 1. DeskPalCore（静的ライブラリ）
swiftc -target "$TARGET" -swift-version 5 -O -parse-as-library \
  -emit-library -static -emit-module -module-name DeskPalCore \
  -emit-module-path "$OBJ/DeskPalCore.swiftmodule" \
  DeskPalCore/**/*.swift -o "$OBJ/libDeskPalCore.a"

# 2. アプリ本体。Bundle.module は SwiftPM が生成するものなので代わりを用意する
#    （.app では Contents/Resources/Characters が先に見つかるので使われない）
print 'import Foundation\nextension Foundation.Bundle { static var module: Bundle { Bundle.main } }' > "$OBJ/BundleModule.swift"
swiftc -target "$TARGET" -swift-version 5 -O -parse-as-library \
  -I "$OBJ" -L "$OBJ" -lDeskPalCore \
  DeskPal/**/*.swift "$OBJ/BundleModule.swift" -o "$APP/Contents/MacOS/DeskPal"

# 3. バンドル。同梱キャラは DESIGN.md 3.1 のとおり Contents/Resources/Characters に置く
cp DeskPal/Info.plist "$APP/Contents/Info.plist"
cp -R DeskPal/Resources/Characters "$APP/Contents/Resources/Characters"
cp DeskPal/Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP"
echo "built $APP"
