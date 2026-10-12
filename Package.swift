// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DeskPal",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "DeskPal", targets: ["DeskPal"]),
    ],
    targets: [
        // AppKitに依存しないロジック（マニフェスト・状態機械・物理・アニメーション）。テストはここに対して書く
        .target(
            name: "DeskPalCore",
            path: "DeskPalCore"
        ),
        // メニューバー・ウィンドウ・マウス入力など、AppKit / SwiftUI に依存する部分
        .executableTarget(
            name: "DeskPal",
            dependencies: ["DeskPalCore"],
            path: "DeskPal",
            exclude: ["Info.plist", "Resources/AppIcon.icns"],
            resources: [.copy("Resources/Characters")]
        ),
        .testTarget(
            name: "DeskPalCoreTests",
            dependencies: ["DeskPalCore"],
            path: "Tests/DeskPalCoreTests"
        ),
    ]
)
