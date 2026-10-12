// .app のアイコン（DeskPal/Resources/AppIcon.icns）を生成する。
// くまの形は DeskPal/App/BearIcon.swift と共通（このファイルと一緒にコンパイルする）。
//
//   ./scripts/generate_app_icon.sh [preview.png]

import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func rgb(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

/// macOS のアイコンの形（角丸四角）に、クリーム色のグラデーションを敷いてくまを載せる
func renderIcon(size: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let s = CGFloat(size) / 1024
    let tile = CGRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let shape = CGPath(roundedRect: tile, cornerWidth: 185 * s, cornerHeight: 185 * s, transform: nil)

    // 影
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 24 * s, color: CGColor(gray: 0, alpha: 0.25))
    ctx.addPath(shape)
    ctx.setFillColor(rgb(0xF7E2C8))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                              colors: [rgb(0xFFF6EA), rgb(0xF6DDBF)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: tile.maxY), end: CGPoint(x: 0, y: tile.minY), options: [])
    ctx.restoreGState()

    // 小さいサイズでは線を太くし、細かい線を省く
    let small = size <= 32
    BearIcon.draw(in: ctx, rect: tile.insetBy(dx: 130 * s, dy: 120 * s),
                  style: BearIcon.Style(lineWidth: small ? 7 : 4.6, colors: .bear, details: !small))
    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) {
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    precondition(CGImageDestinationFinalize(dest), "failed to write \(url.path)")
}

let root = URL(fileURLWithPath: CommandLine.arguments[1])
let iconset = root.appendingPathComponent("build/AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    writePNG(renderIcon(size: base), to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    writePNG(renderIcon(size: base * 2), to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
print("wrote \(iconset.path)")

if CommandLine.arguments.count > 2 {
    // プレビュー：メニューバー用（ライト／ダーク）と .app 用を並べる
    let ctx = CGContext(data: nil, width: 720, height: 256, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(rgb(0xF2F2F2)); ctx.fill(CGRect(x: 0, y: 0, width: 230, height: 256))
    ctx.setFillColor(rgb(0x2B2B2E)); ctx.fill(CGRect(x: 230, y: 0, width: 230, height: 256))
    ctx.setFillColor(rgb(0xFFFFFF)); ctx.fill(CGRect(x: 460, y: 0, width: 260, height: 256))
    for x in [CGFloat(16), 246] {
        // メニューバーと同じ 18pt を 2倍（36px）と、拡大表示（180px）で。左がライト、右がダークのメニューバー
        let style = BearIcon.Style(lineWidth: 6.5, colors: .bear, details: false)
        let layer = CGLayer(ctx, size: CGSize(width: 200, height: 200), auxiliaryInfo: nil)!
        BearIcon.draw(in: layer.context!, rect: CGRect(x: 10, y: 10, width: 180, height: 180), style: style)
        ctx.draw(layer, in: CGRect(x: x, y: 40, width: 180, height: 180))
        let small = CGLayer(ctx, size: CGSize(width: 36, height: 36), auxiliaryInfo: nil)!
        BearIcon.draw(in: small.context!, rect: CGRect(x: 1, y: 1, width: 34, height: 34), style: style)
        ctx.draw(small, in: CGRect(x: x + 180, y: 8, width: 36, height: 36))
    }
    ctx.draw(renderIcon(size: 256), in: CGRect(x: 462, y: 0, width: 256, height: 256))
    writePNG(ctx.makeImage()!, to: URL(fileURLWithPath: CommandLine.arguments[2]))
    print("wrote preview \(CommandLine.arguments[2])")
}
