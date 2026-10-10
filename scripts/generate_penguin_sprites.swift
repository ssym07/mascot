// ゆうびんペンギン（仮）のスプライトと character.json を生成する。
// 体のパーツ（胴体・フリッパー・足・帽子・カバン）をベクターで描き、回転や伸縮でアニメーションさせる（カットアウト方式）。
//
//   ./scripts/generate_sprites.sh penguin [preview.png]
//
// 出力先: DeskPal/Resources/Characters/penguin.deskpal/
// 第2引数を渡すと、全フレームを並べたプレビュー画像も書き出す。

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let canvas: CGFloat = 160          // 描画用の座標系（この中で絵を描く）
let scale: CGFloat = 1.6           // 書き出すときの倍率
let pixelSize = Int(canvas * scale) // 1フレームのピクセルサイズ（256px、Retinaで128pt）
let groundY: CGFloat = 3           // 足元（anchor の y、描画座標）

// MARK: - 色

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

enum Palette {
    static let outline = rgb(0x1E2438)
    static let body = rgb(0x34406A)
    static let bodyLight = rgb(0x46548A)
    static let belly = rgb(0xFBF8F1)
    static let beak = rgb(0xF6A93B)
    static let feet = rgb(0xF39A33)
    static let cheek = rgb(0xF59A9A, 0.75)
    static let eye = rgb(0x1E2438)
    static let cap = rgb(0xD8473B)
    static let capBand = rgb(0x2B3150)
    static let bag = rgb(0xC08A55)
    static let bagFlap = rgb(0xA0703F)
    static let letter = rgb(0xFFFDF6)
    static let stamp = rgb(0xD8473B)
    static let shadow = rgb(0x000000, 0.13)
}

// MARK: - ポーズ

enum Eyes { case open, blink, happy, surprised, squeeze }

struct Pose {
    var tilt: CGFloat = 0              // 体の傾き（度、正で右に傾く）
    var squash: CGFloat = 1            // 縦方向の伸縮（1未満でつぶれる）
    var bob: CGFloat = 0               // 体の上下
    var leftFlipper: CGFloat = -16     // フリッパーの角度（度、下向きが0、反時計回りが正）
    var rightFlipper: CGFloat = 16
    var leftFootLift: CGFloat = 0
    var rightFootLift: CGFloat = 0
    var eyes: Eyes = .open
    var mouthOpen = false
    var dangle = false                 // 掴まれて足が浮いている
    var capLift: CGFloat = 0
    var holdingLetter = false
    var looseLetter: (center: CGPoint, angle: CGFloat, alpha: CGFloat)? = nil
    var shadow = true
}

// MARK: - 描画

let flipperLength: CGFloat = 34
let leftShoulder = CGPoint(x: 45, y: 72)
let rightShoulder = CGPoint(x: 115, y: 72)

func render(_ pose: Pose) -> CGImage {
    let ctx = CGContext(data: nil, width: pixelSize, height: pixelSize, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: scale, y: scale)
    ctx.setLineJoin(.round)
    ctx.setLineCap(.round)

    if pose.shadow {
        ctx.setFillColor(Palette.shadow)
        ctx.fillEllipse(in: CGRect(x: 46, y: groundY - 3, width: 68, height: 9))
    }

    // 足は地面に残し、胴体だけを傾ける
    let footY = pose.dangle ? groundY + 2 : groundY + 6
    drawFoot(ctx, CGPoint(x: pose.dangle ? 66 : 64, y: footY + pose.leftFootLift), angle: pose.dangle ? -12 : 0)
    drawFoot(ctx, CGPoint(x: pose.dangle ? 94 : 96, y: footY + pose.rightFootLift), angle: pose.dangle ? 12 : 0)

    ctx.saveGState()
    let pivot = CGPoint(x: 80, y: 12)
    ctx.translateBy(x: pivot.x, y: pivot.y + pose.bob + (pose.dangle ? 5 : 0))
    ctx.rotate(by: -pose.tilt * .pi / 180)
    ctx.scaleBy(x: 1 + (1 - pose.squash) * 0.9, y: pose.squash)
    ctx.translateBy(x: -pivot.x, y: -pivot.y)

    // 下ろしているフリッパーは胴体の後ろ、上げているフリッパーは手前に描く
    let leftInFront = abs(pose.leftFlipper) > 100
    let rightInFront = abs(pose.rightFlipper) > 100 || pose.holdingLetter
    if !leftInFront { drawFlipper(ctx, at: leftShoulder, angle: pose.leftFlipper, letter: false) }
    if !rightInFront { drawFlipper(ctx, at: rightShoulder, angle: pose.rightFlipper, letter: pose.holdingLetter) }

    drawBody(ctx, pose)

    if leftInFront { drawFlipper(ctx, at: leftShoulder, angle: pose.leftFlipper, letter: false) }
    if rightInFront { drawFlipper(ctx, at: rightShoulder, angle: pose.rightFlipper, letter: pose.holdingLetter) }
    ctx.restoreGState()

    if let loose = pose.looseLetter {
        drawLetter(ctx, center: loose.center, angle: loose.angle, alpha: loose.alpha)
    }
    return ctx.makeImage()!
}

func fillStroke(_ ctx: CGContext, _ path: CGPath, _ fill: CGColor, lineWidth: CGFloat = 3) {
    ctx.addPath(path)
    ctx.setFillColor(fill)
    ctx.setStrokeColor(Palette.outline)
    ctx.setLineWidth(lineWidth)
    ctx.drawPath(using: .fillStroke)
}

func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> CGPath {
    CGPath(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2), transform: nil)
}

func drawFoot(_ ctx: CGContext, _ center: CGPoint, angle: CGFloat) {
    ctx.saveGState()
    ctx.translateBy(x: center.x, y: center.y)
    ctx.rotate(by: angle * .pi / 180)
    fillStroke(ctx, ellipse(0, 0, 13, 5.5), Palette.feet, lineWidth: 2.5)
    ctx.restoreGState()
}

func drawFlipper(_ ctx: CGContext, at shoulder: CGPoint, angle: CGFloat, letter: Bool) {
    ctx.saveGState()
    ctx.translateBy(x: shoulder.x, y: shoulder.y)
    ctx.rotate(by: angle * .pi / 180)
    let l = flipperLength
    let path = CGMutablePath()
    path.move(to: CGPoint(x: -7, y: 3))
    path.addCurve(to: CGPoint(x: 1, y: -l), control1: CGPoint(x: -10, y: -l * 0.45), control2: CGPoint(x: -5, y: -l))
    path.addCurve(to: CGPoint(x: 7, y: 3), control1: CGPoint(x: 9, y: -l * 0.85), control2: CGPoint(x: 10, y: -l * 0.3))
    path.closeSubpath()
    fillStroke(ctx, path, Palette.body)
    if letter {
        // 手紙は画面に対してまっすぐに持つ
        drawLetter(ctx, center: CGPoint(x: 1, y: -l + 2), angle: -angle + 8, alpha: 1)
    }
    ctx.restoreGState()
}

func drawLetter(_ ctx: CGContext, center: CGPoint, angle: CGFloat, alpha: CGFloat) {
    ctx.saveGState()
    ctx.setAlpha(alpha)
    ctx.translateBy(x: center.x, y: center.y)
    ctx.rotate(by: angle * .pi / 180)
    let rect = CGRect(x: -11, y: -7.5, width: 22, height: 15)
    fillStroke(ctx, CGPath(roundedRect: rect, cornerWidth: 2, cornerHeight: 2, transform: nil), Palette.letter, lineWidth: 2)
    // 封筒のふた
    let flap = CGMutablePath()
    flap.move(to: CGPoint(x: -10, y: 6.5))
    flap.addLine(to: CGPoint(x: 0, y: -1))
    flap.addLine(to: CGPoint(x: 10, y: 6.5))
    ctx.addPath(flap)
    ctx.setStrokeColor(Palette.outline)
    ctx.setLineWidth(1.6)
    ctx.strokePath()
    // 切手
    ctx.setFillColor(Palette.stamp)
    ctx.fill(CGRect(x: 4.5, y: -5.5, width: 4.5, height: 4.5))
    ctx.restoreGState()
}

func drawBody(_ ctx: CGContext, _ pose: Pose) {
    // 胴体（たまご形）
    let body = CGMutablePath()
    body.move(to: CGPoint(x: 80, y: 13))
    body.addCurve(to: CGPoint(x: 121, y: 56), control1: CGPoint(x: 108, y: 13), control2: CGPoint(x: 121, y: 31))
    body.addCurve(to: CGPoint(x: 80, y: 111), control1: CGPoint(x: 121, y: 89), control2: CGPoint(x: 104, y: 111))
    body.addCurve(to: CGPoint(x: 39, y: 56), control1: CGPoint(x: 56, y: 111), control2: CGPoint(x: 39, y: 89))
    body.addCurve(to: CGPoint(x: 80, y: 13), control1: CGPoint(x: 39, y: 31), control2: CGPoint(x: 52, y: 13))
    body.closeSubpath()
    fillStroke(ctx, body, Palette.body)

    // 頭のつや
    ctx.setFillColor(Palette.bodyLight)
    ctx.addPath(ellipse(64, 98, 9, 5))
    ctx.fillPath()

    // おなかと顔（右向きに見えるよう少し右に寄せる）
    ctx.setFillColor(Palette.belly)
    ctx.addPath(ellipse(84, 44, 27, 28))
    ctx.fillPath()
    let face = CGMutablePath()
    face.addPath(ellipse(74, 80, 15, 15))
    face.addPath(ellipse(96, 80, 15, 15))
    face.addPath(ellipse(85, 71, 21, 12))
    ctx.addPath(face)
    ctx.fillPath()

    // ほっぺ
    ctx.setFillColor(Palette.cheek)
    ctx.addPath(ellipse(67, 71, 5.5, 3.2))
    ctx.addPath(ellipse(104, 71, 5.5, 3.2))
    ctx.fillPath()

    drawEyes(ctx, pose.eyes)
    drawBeak(ctx, open: pose.mouthOpen)
    drawBag(ctx)
    drawCap(ctx, lift: pose.capLift)
}

func drawEyes(_ ctx: CGContext, _ eyes: Eyes) {
    for (x, side) in [(CGFloat(76), CGFloat(-1)), (CGFloat(95), CGFloat(1))] {
        let y: CGFloat = 81
        ctx.setStrokeColor(Palette.eye)
        ctx.setLineWidth(2.6)
        switch eyes {
        case .open, .surprised:
            let big: CGFloat = eyes == .surprised ? 1.25 : 1
            ctx.setFillColor(Palette.eye)
            ctx.addPath(ellipse(x, y, 4.3 * big, 5.8 * big))
            ctx.fillPath()
            ctx.setFillColor(Palette.belly)
            ctx.addPath(ellipse(x + 1.4, y + 2.4, 1.7, 1.9))
            ctx.fillPath()
        case .blink:
            ctx.move(to: CGPoint(x: x - 4.5, y: y))
            ctx.addQuadCurve(to: CGPoint(x: x + 4.5, y: y), control: CGPoint(x: x, y: y - 3))
            ctx.strokePath()
        case .happy:
            ctx.move(to: CGPoint(x: x - 4.5, y: y - 1.5))
            ctx.addQuadCurve(to: CGPoint(x: x + 4.5, y: y - 1.5), control: CGPoint(x: x, y: y + 5))
            ctx.strokePath()
        case .squeeze:
            // > <
            ctx.move(to: CGPoint(x: x - 4 * side, y: y + 4))
            ctx.addLine(to: CGPoint(x: x + 3 * side, y: y))
            ctx.addLine(to: CGPoint(x: x - 4 * side, y: y - 4))
            ctx.strokePath()
        }
    }
}

func drawBeak(_ ctx: CGContext, open: Bool) {
    if open {
        let upper = CGMutablePath()
        upper.move(to: CGPoint(x: 79, y: 75))
        upper.addQuadCurve(to: CGPoint(x: 93, y: 75), control: CGPoint(x: 86, y: 78))
        upper.addLine(to: CGPoint(x: 86, y: 70))
        upper.closeSubpath()
        fillStroke(ctx, upper, Palette.beak, lineWidth: 2)
        let lower = CGMutablePath()
        lower.move(to: CGPoint(x: 81, y: 68.5))
        lower.addLine(to: CGPoint(x: 91, y: 68.5))
        lower.addLine(to: CGPoint(x: 86, y: 63))
        lower.closeSubpath()
        fillStroke(ctx, lower, Palette.beak, lineWidth: 2)
    } else {
        let beak = CGMutablePath()
        beak.move(to: CGPoint(x: 79, y: 74))
        beak.addQuadCurve(to: CGPoint(x: 93, y: 74), control: CGPoint(x: 86, y: 77.5))
        beak.addLine(to: CGPoint(x: 86, y: 66.5))
        beak.closeSubpath()
        fillStroke(ctx, beak, Palette.beak, lineWidth: 2)
    }
}

func drawBag(_ ctx: CGContext) {
    // たすき掛けのベルト（左肩から右の腰へ）
    let strap = CGMutablePath()
    strap.move(to: CGPoint(x: 46, y: 70))
    strap.addQuadCurve(to: CGPoint(x: 108, y: 42), control: CGPoint(x: 72, y: 46))
    ctx.addPath(strap)
    ctx.setStrokeColor(Palette.outline)
    ctx.setLineWidth(8)
    ctx.strokePath()
    ctx.addPath(strap)
    ctx.setStrokeColor(Palette.bagFlap)
    ctx.setLineWidth(4.5)
    ctx.strokePath()

    // カバンからのぞく手紙
    drawLetter(ctx, center: CGPoint(x: 108, y: 44), angle: 12, alpha: 1)

    let bag = CGRect(x: 95, y: 18, width: 30, height: 26)
    fillStroke(ctx, CGPath(roundedRect: bag, cornerWidth: 6, cornerHeight: 6, transform: nil), Palette.bag, lineWidth: 2.5)
    let flap = CGMutablePath()
    flap.move(to: CGPoint(x: 95, y: 40))
    flap.addLine(to: CGPoint(x: 95, y: 32))
    flap.addQuadCurve(to: CGPoint(x: 125, y: 32), control: CGPoint(x: 110, y: 22))
    flap.addLine(to: CGPoint(x: 125, y: 40))
    flap.addQuadCurve(to: CGPoint(x: 95, y: 40), control: CGPoint(x: 110, y: 45))
    flap.closeSubpath()
    fillStroke(ctx, flap, Palette.bagFlap, lineWidth: 2.5)
    ctx.setFillColor(Palette.beak)
    ctx.addPath(ellipse(110, 29.5, 2.6, 2.6))
    ctx.fillPath()
}

func drawCap(_ ctx: CGContext, lift: CGFloat) {
    ctx.saveGState()
    ctx.translateBy(x: 83, y: 103 + lift)
    ctx.rotate(by: -8 * .pi / 180)
    // つば（右向き）
    fillStroke(ctx, ellipse(19, 1, 15, 4.5), Palette.capBand, lineWidth: 2.5)
    // 本体
    let dome = CGMutablePath()
    dome.move(to: CGPoint(x: -21, y: 0))
    dome.addCurve(to: CGPoint(x: 21, y: 0), control1: CGPoint(x: -21, y: 26), control2: CGPoint(x: 21, y: 26))
    dome.closeSubpath()
    fillStroke(ctx, dome, Palette.cap)
    fillStroke(ctx, CGPath(roundedRect: CGRect(x: -22, y: -3, width: 44, height: 7), cornerWidth: 3, cornerHeight: 3, transform: nil),
               Palette.capBand, lineWidth: 2.5)
    // 封筒のマーク
    ctx.setFillColor(Palette.letter)
    ctx.fill(CGRect(x: -5.5, y: 8, width: 11, height: 7.5))
    ctx.setStrokeColor(Palette.cap)
    ctx.setLineWidth(1.3)
    ctx.move(to: CGPoint(x: -5, y: 15))
    ctx.addLine(to: CGPoint(x: 0, y: 11))
    ctx.addLine(to: CGPoint(x: 5, y: 15))
    ctx.strokePath()
    ctx.restoreGState()
}

// MARK: - アニメーション

func idle() -> [Pose] {
    (0..<10).map { i in
        let s = sin(Double(i) / 10 * 2 * .pi)
        var p = Pose()
        p.squash = 1 + 0.018 * CGFloat(s)
        p.leftFlipper = -16 - 3 * CGFloat(s)
        p.rightFlipper = 16 + 3 * CGFloat(s)
        p.eyes = i == 7 ? .blink : .open
        return p
    }
}

/// よちよち歩き：左右に傾きながら、浮いた側の足を上げる
func walk() -> [Pose] {
    let tilts: [CGFloat] = [-8, 0, 8, 0]
    return (0..<4).map { i in
        var p = Pose()
        p.tilt = tilts[i]
        p.bob = i % 2 == 1 ? 2 : 0
        if i == 0 { p.rightFootLift = 5 }
        if i == 2 { p.leftFootLift = 5 }
        p.leftFlipper = i % 2 == 0 ? -30 : -18
        p.rightFlipper = i % 2 == 0 ? 30 : 18
        return p
    }
}

func drag() -> [Pose] {
    [(-125, 125), (-105, 105)].map { l, r in
        var p = Pose()
        p.dangle = true
        p.shadow = false
        p.squash = 1.04
        p.eyes = .surprised
        p.mouthOpen = true
        p.leftFlipper = CGFloat(l)
        p.rightFlipper = CGFloat(r)
        return p
    }
}

func fall() -> [Pose] {
    [(-150, 150, 5), (-162, 162, 8)].map { l, r, cap in
        var p = Pose()
        p.dangle = true
        p.shadow = false
        p.squash = 1.05
        p.eyes = .squeeze
        p.mouthOpen = true
        p.leftFlipper = CGFloat(l)
        p.rightFlipper = CGFloat(r)
        p.capLift = CGFloat(cap)
        return p
    }
}

func land() -> [Pose] {
    [(0.84, 55, Eyes.squeeze), (0.93, 32, .blink), (1.03, 18, .open)].map { squash, flipper, eyes in
        var p = Pose()
        p.squash = CGFloat(squash)
        p.leftFlipper = -CGFloat(flipper)
        p.rightFlipper = CGFloat(flipper)
        p.eyes = eyes
        return p
    }
}

/// 敬礼：右のフリッパーを帽子のつばの横に添える（顔は隠さない）
func salute() -> [Pose] {
    let angles: [CGFloat] = [16, 80, 140, 170, 170, 170, 170, 170, 130, 60, 16]
    return angles.enumerated().map { i, angle in
        var p = Pose()
        p.rightFlipper = angle
        let holding = (3...7).contains(i)
        p.eyes = holding ? .happy : .open
        p.squash = holding ? 1.025 : 1
        p.tilt = holding ? -2 : 0
        return p
    }
}

/// 手紙を落とす：カバンから手紙を出して掲げ、手を離す
func drop() -> [Pose] {
    var frames: [Pose] = []
    func add(_ angle: CGFloat, eyes: Eyes = .open, holding: Bool = false, mouth: Bool = false,
             loose: (CGPoint, CGFloat, CGFloat)? = nil) {
        var p = Pose()
        p.rightFlipper = angle
        p.eyes = eyes
        p.holdingLetter = holding
        p.mouthOpen = mouth
        if let loose { p.looseLetter = (loose.0, loose.1, loose.2) }
        frames.append(p)
    }
    add(16)
    add(2)                                              // カバンに手を入れる
    add(30, holding: true)
    add(55, holding: true)
    add(65, eyes: .happy, holding: true)
    add(65, eyes: .happy, holding: true)
    add(65, eyes: .happy, holding: true)
    add(55, mouth: true, loose: (CGPoint(x: 145, y: 50), 0, 1))     // 手を離す
    add(40, eyes: .surprised, mouth: true, loose: (CGPoint(x: 142, y: 34), -18, 1))
    add(16, eyes: .surprised, mouth: true, loose: (CGPoint(x: 139, y: 18), 14, 1))
    add(16, loose: (CGPoint(x: 137, y: 9), 0, 1))
    add(16, eyes: .happy, loose: (CGPoint(x: 137, y: 9), 0, 1))
    add(16, eyes: .happy, loose: (CGPoint(x: 137, y: 9), 0, 0.55))
    add(16, loose: (CGPoint(x: 137, y: 9), 0, 0.2))
    return frames
}

// MARK: - 書き出し

func writePNG(_ image: CGImage, to url: URL) {
    try! FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    precondition(CGImageDestinationFinalize(dest), "failed to write \(url.path)")
}

func scaled(_ image: CGImage, to size: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
    return ctx.makeImage()!
}

/// 全フレームを1行ずつ並べたプレビュー
func contactSheet(_ rows: [[CGImage]]) -> CGImage {
    let cell = pixelSize
    let cols = rows.map(\.count).max()!
    let ctx = CGContext(data: nil, width: cols * cell, height: rows.count * cell, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    for (r, row) in rows.enumerated() {
        for c in 0..<cols {
            let rect = CGRect(x: c * cell, y: (rows.count - 1 - r) * cell, width: cell, height: cell)
            ctx.setFillColor(rgb((r + c) % 2 == 0 ? 0xECECEC : 0xF8F8F8))
            ctx.fill(rect)
            if c < row.count { ctx.draw(row[c], in: rect) }
        }
    }
    return ctx.makeImage()!
}

let root = URL(fileURLWithPath: CommandLine.arguments[1])
let package = root.appendingPathComponent("DeskPal/Resources/Characters/penguin.deskpal")
try? FileManager.default.removeItem(at: package)

let animations: [(key: String, dir: String, frames: [Pose])] = [
    ("idle", "idle", idle()), ("walk", "walk", walk()), ("drag", "drag", drag()),
    ("fall", "fall", fall()), ("land", "land", land()),
    ("salute", "pose/salute", salute()), ("drop", "pose/drop", drop()),
]
var sheetRows: [[CGImage]] = []
for animation in animations {
    let images = animation.frames.map(render)
    for (i, image) in images.enumerated() {
        let name = "\(animation.key)_\(String(format: "%02d", i)).png"
        writePNG(image, to: package.appendingPathComponent("sprites/\(animation.dir)/\(name)"))
    }
    sheetRows.append(images)
}
writePNG(scaled(render(idle()[0]), to: 64), to: package.appendingPathComponent("thumbnail.png"))

let manifest = """
{
  "formatVersion": 1,
  "id": "jp.sasayama.penguin",
  "name": "ゆうびんペンギン（仮）",
  "version": "0.1.0",
  "author": "ささやま",
  "spriteSize": { "width": \(pixelSize), "height": \(pixelSize) },
  "displayScale": 1.0,
  "anchor": { "x": \(pixelSize / 2), "y": \(Int(groundY * scale)) },
  "facing": "right",
  "hitInset": { "top": 48, "left": 51, "bottom": 0, "right": 48 },
  "animations": {
    "idle": { "path": "sprites/idle", "fps": 6, "loop": true },
    "walk": { "path": "sprites/walk", "fps": 6, "loop": true },
    "drag": { "path": "sprites/drag", "fps": 6, "loop": true },
    "fall": { "path": "sprites/fall", "fps": 10, "loop": true },
    "land": { "path": "sprites/land", "fps": 12, "loop": false }
  },
  "poses": [
    { "name": "salute", "path": "sprites/pose/salute", "fps": 8, "loop": false, "weight": 2 },
    { "name": "drop", "path": "sprites/pose/drop", "fps": 8, "loop": false, "weight": 2 }
  ],
  "behavior": { "walkSpeed": 30, "idleDuration": [2, 5], "poseProbability": 0.35 }
}

"""
try! manifest.write(to: package.appendingPathComponent("character.json"), atomically: true, encoding: .utf8)
print("wrote \(package.path)")

if CommandLine.arguments.count > 2 {
    writePNG(contactSheet(sheetRows), to: URL(fileURLWithPath: CommandLine.arguments[2]))
    print("wrote preview \(CommandLine.arguments[2])")
}
