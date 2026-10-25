// くろねこ（仮）のスプライトと character.json を生成する。
// ペンギンと同じカットアウト方式：パーツ（頭・耳・胴体・足・しっぽ）をベクターで描き、回転や伸縮でアニメーションさせる。
// 絵柄は見本（大きな頭・ジト目・ω口・太い輪郭線のデフォルメ）を左右反転して右向きにしたもの。
//
//   ./scripts/generate_sprites.sh neko [preview.png]
//
// 出力先: DeskPal/Resources/Characters/neko.deskpal/

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let canvas: CGFloat = 160          // 描画用の座標系（この中で絵を描く）
let scale: CGFloat = 1.6           // 書き出すときの倍率
let pixelSize = Int(canvas * scale) // 1フレームのピクセルサイズ（256px、Retinaで128pt）
let groundY: CGFloat = 3           // 足元（anchor の y、描画座標）
let lineWidth: CGFloat = 2.2       // 輪郭線の太さ

// MARK: - 色

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

enum Palette {
    static let outline = rgb(0x141414)
    static let fur = rgb(0x393C46)
    static let furFar = rgb(0x2C2F37)       // 奥の足
    static let earInner = rgb(0xFDC9DD)
    static let eyeWhite = rgb(0xFFF5C8)
    static let pupil = rgb(0x141414)
    static let shine = rgb(0xFFFFFF)
    static let tongue = rgb(0xF28AA0)
    static let shadow = rgb(0x000000, 0.13)
}

// MARK: - ポーズ

enum Eyes {
    case smug       // ジト目（上が平ら）
    case wide       // びっくり（まんまる）
    case closed     // 目を閉じる
    case angry      // 目頭側を下げた怒り目
    case squeeze    // > <
}

enum Mouth { case cat, catTongue, open }   // ω、ωから舌ぺろ、小さく開けた口

enum View { case stand, sit }

struct Pose {
    var view: View = .stand
    var eyes: Eyes = .smug
    var mouth: Mouth = .cat
    var headDY: CGFloat = 0
    var headTilt: CGFloat = 0          // 度、正で右に傾く
    var squash: CGFloat = 1
    var bob: CGFloat = 0
    var lift: CGFloat = 0              // 掴まれて体ごと浮く
    var legs: [CGFloat] = [0, 0, 0, 0] // 奥の後ろ足・奥の前足・手前の後ろ足・手前の前足 の振り（度、正で前へ）
    var legStretch: [CGFloat] = [1, 1, 1, 1]
    var tail: CGFloat = 0              // しっぽの揺れ（-1〜1）
    var tailHang = false
    var tailStream = false             // 走るときにしっぽを後ろへ流す
    var tilt: CGFloat = 0              // 体ごと前に傾ける（度）
    var fluffy = false                 // 毛を逆立てる
    var shadow = true
}

// MARK: - 描画の部品

func newContext(_ size: Int) -> CGContext {
    CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpace(name: CGColorSpace.sRGB)!,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> CGPath {
    CGPath(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2), transform: nil)
}

func fillStroke(_ ctx: CGContext, _ path: CGPath, _ fill: CGColor, width: CGFloat = lineWidth) {
    ctx.addPath(path)
    ctx.setFillColor(fill)
    ctx.setStrokeColor(Palette.outline)
    ctx.setLineWidth(width)
    ctx.drawPath(using: .fillStroke)
}

func stroke(_ ctx: CGContext, _ path: CGPath, width: CGFloat = lineWidth, color: CGColor = Palette.outline) {
    ctx.addPath(path)
    ctx.setStrokeColor(color)
    ctx.setLineWidth(width)
    ctx.strokePath()
}

/// 輪郭線付きの太い線（しっぽ）
func thickLine(_ ctx: CGContext, _ path: CGPath, width: CGFloat) {
    ctx.setLineCap(.round)
    stroke(ctx, path, width: width + lineWidth * 2)
    stroke(ctx, path, width: width, color: Palette.fur)
}

/// 毛を逆立てたときのトゲ。楕円の外周のうち from〜to 度の範囲に三角を並べる（この後に描く体で根元が隠れる）
func spikes(_ ctx: CGContext, cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat, count: Int, length: CGFloat,
            from: CGFloat, to: CGFloat) {
    for k in 0..<count {
        let deg = from + (to - from) * (CGFloat(k) + 0.5) / CGFloat(count)
        let half = (to - from) / CGFloat(count) * 0.55
        func point(_ d: CGFloat, _ extra: CGFloat) -> CGPoint {
            let a = d * .pi / 180
            return CGPoint(x: cx + (rx + extra) * cos(a), y: cy + (ry + extra) * sin(a))
        }
        let l = length * (0.75 + 0.25 * CGFloat((k * 5) % 4) / 3)
        let spike = CGMutablePath()
        spike.addLines(between: [point(deg - half, -3), point(deg + (k % 2 == 0 ? 3 : -3), l), point(deg + half, -3)])
        spike.closeSubpath()
        fillStroke(ctx, spike, Palette.fur)
    }
}

// MARK: - 頭（見本の輪郭を左右反転して写したもの）

let headCenter = CGPoint(x: 92, y: 68)

func drawHead(_ ctx: CGContext, _ pose: Pose) {
    ctx.saveGState()
    ctx.translateBy(x: headCenter.x, y: headCenter.y + pose.headDY)
    ctx.rotate(by: -pose.headTilt * .pi / 180)
    ctx.translateBy(x: -headCenter.x, y: -headCenter.y)

    // 耳（頭の後ろ）
    let rightEar = CGMutablePath()
    rightEar.move(to: CGPoint(x: 140, y: 88))
    rightEar.addQuadCurve(to: CGPoint(x: 128, y: 126), control: CGPoint(x: 139, y: 112))
    rightEar.addQuadCurve(to: CGPoint(x: 101, y: 106), control: CGPoint(x: 117, y: 120))
    rightEar.closeSubpath()
    let leftEar = CGMutablePath()
    leftEar.move(to: CGPoint(x: 43, y: 88))
    leftEar.addQuadCurve(to: CGPoint(x: 63, y: 126), control: CGPoint(x: 49, y: 113))
    leftEar.addQuadCurve(to: CGPoint(x: 86, y: 106), control: CGPoint(x: 74, y: 119))
    leftEar.closeSubpath()
    fillStroke(ctx, rightEar, Palette.fur)
    fillStroke(ctx, leftEar, Palette.fur)

    if pose.fluffy {
        // 頭のてっぺんの毛
        for (x, h) in [(CGFloat(80), CGFloat(8)), (88, 11), (96, 9)] {
            let tuft = CGMutablePath()
            tuft.addLines(between: [CGPoint(x: x - 4, y: 104), CGPoint(x: x + 1, y: 104 + h), CGPoint(x: x + 4, y: 104)])
            tuft.closeSubpath()
            fillStroke(ctx, tuft, Palette.fur)
        }
    }

    // 頭（下がふくらんだ大きなおもち形）
    let head = CGMutablePath()
    head.move(to: CGPoint(x: 104, y: 108.5))
    head.addCurve(to: CGPoint(x: 138, y: 91), control1: CGPoint(x: 116, y: 106), control2: CGPoint(x: 130, y: 100))
    head.addCurve(to: CGPoint(x: 148, y: 62), control1: CGPoint(x: 145, y: 82), control2: CGPoint(x: 148.5, y: 72))
    head.addCurve(to: CGPoint(x: 125, y: 35), control1: CGPoint(x: 147.5, y: 50), control2: CGPoint(x: 138, y: 40))
    head.addCurve(to: CGPoint(x: 92, y: 29), control1: CGPoint(x: 114, y: 31), control2: CGPoint(x: 102, y: 29))
    head.addCurve(to: CGPoint(x: 50, y: 42), control1: CGPoint(x: 75, y: 30), control2: CGPoint(x: 58, y: 34))
    head.addCurve(to: CGPoint(x: 37, y: 65), control1: CGPoint(x: 42, y: 50), control2: CGPoint(x: 37, y: 57))
    head.addCurve(to: CGPoint(x: 46, y: 90), control1: CGPoint(x: 37, y: 74), control2: CGPoint(x: 40, y: 83))
    head.addCurve(to: CGPoint(x: 82, y: 109), control1: CGPoint(x: 55, y: 100), control2: CGPoint(x: 70, y: 108))
    head.addCurve(to: CGPoint(x: 104, y: 108.5), control1: CGPoint(x: 89, y: 109.5), control2: CGPoint(x: 97, y: 109.5))
    head.closeSubpath()
    fillStroke(ctx, head, Palette.fur)

    // 耳の内側（ピンク）。頭の上に重ねる
    let rightInner = CGMutablePath()
    rightInner.move(to: CGPoint(x: 133, y: 96))
    rightInner.addQuadCurve(to: CGPoint(x: 125.5, y: 119.5), control: CGPoint(x: 131, y: 112))
    rightInner.addQuadCurve(to: CGPoint(x: 112, y: 105), control: CGPoint(x: 117, y: 112))
    rightInner.addQuadCurve(to: CGPoint(x: 133, y: 96), control: CGPoint(x: 123, y: 99))
    let leftInner = CGMutablePath()
    leftInner.move(to: CGPoint(x: 52, y: 93))
    leftInner.addQuadCurve(to: CGPoint(x: 64, y: 120), control: CGPoint(x: 54, y: 111))
    leftInner.addQuadCurve(to: CGPoint(x: 81, y: 103), control: CGPoint(x: 73, y: 112))
    leftInner.addQuadCurve(to: CGPoint(x: 52, y: 93), control: CGPoint(x: 66, y: 96))
    for inner in [rightInner, leftInner] {
        ctx.addPath(inner)
        ctx.setFillColor(Palette.earInner)
        ctx.fillPath()
    }
    // 耳のふちの線（見本の、耳の先から内側へ下りる線）
    let earLines = CGMutablePath()
    earLines.move(to: CGPoint(x: 128, y: 126))
    earLines.addQuadCurve(to: CGPoint(x: 133, y: 96), control: CGPoint(x: 133, y: 112))
    earLines.move(to: CGPoint(x: 63, y: 126))
    earLines.addQuadCurve(to: CGPoint(x: 81, y: 103), control: CGPoint(x: 74, y: 115))
    stroke(ctx, earLines)

    // 目（左の目のほうが手前で大きい）
    drawEye(ctx, x0: 53, x1: 96, top: 80, bottom: 51, pupil: CGPoint(x: 77.5, y: 67), pupilR: CGSize(width: 10.5, height: 12),
            inner: .right, pose.eyes)
    drawEye(ctx, x0: 111, x1: 145, top: 80, bottom: 52, pupil: CGPoint(x: 127, y: 67), pupilR: CGSize(width: 9.5, height: 11.5),
            inner: .left, pose.eyes)

    drawMouth(ctx, pose.mouth)

    // ヒゲ（左は体に重なる）
    let whiskers = CGMutablePath()
    whiskers.move(to: CGPoint(x: 140, y: 50)); whiskers.addLine(to: CGPoint(x: 151, y: 45.5))
    whiskers.move(to: CGPoint(x: 137.5, y: 46.5)); whiskers.addLine(to: CGPoint(x: 146, y: 38.5))
    whiskers.move(to: CGPoint(x: 49, y: 50)); whiskers.addLine(to: CGPoint(x: 36.5, y: 45.5))
    whiskers.move(to: CGPoint(x: 52.5, y: 46.5)); whiskers.addLine(to: CGPoint(x: 42, y: 37.5))
    ctx.setLineCap(.round)
    stroke(ctx, whiskers, width: 1.5)
    ctx.restoreGState()
}

enum Side { case left, right }

/// 目。上のふちが平らな「D」の形。inner は目頭（顔の中心）側
func drawEye(_ ctx: CGContext, x0: CGFloat, x1: CGFloat, top: CGFloat, bottom: CGFloat,
             pupil: CGPoint, pupilR: CGSize, inner: Side, _ eyes: Eyes) {
    let h = top - bottom
    let xm = (x0 + x1) / 2
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)

    switch eyes {
    case .closed:
        // 目の下半分に沿った、ゆるい弧
        let line = CGMutablePath()
        line.move(to: CGPoint(x: x0 + 2, y: bottom + h * 0.55))
        line.addQuadCurve(to: CGPoint(x: x1 - 2, y: bottom + h * 0.55), control: CGPoint(x: xm, y: bottom + h * 0.05))
        stroke(ctx, line, width: lineWidth * 1.2)
        return
    case .squeeze:
        let s: CGFloat = inner == .right ? 1 : -1
        let mark = CGMutablePath()
        mark.move(to: CGPoint(x: xm - 8 * s, y: bottom + h * 0.85))
        mark.addLine(to: CGPoint(x: xm + 7 * s, y: bottom + h * 0.5))
        mark.addLine(to: CGPoint(x: xm - 8 * s, y: bottom + h * 0.15))
        stroke(ctx, mark, width: lineWidth * 1.3)
        return
    case .wide:
        let eye = ellipse(xm, bottom + h / 2 + 2, (x1 - x0) / 2 - 2, h / 2 + 3)
        fillStroke(ctx, eye, Palette.eyeWhite)
        ctx.setFillColor(Palette.pupil)
        ctx.addPath(ellipse(pupil.x, pupil.y + 2, pupilR.width * 0.7, pupilR.height * 0.75))
        ctx.fillPath()
        ctx.setFillColor(Palette.shine)
        ctx.addPath(ellipse(pupil.x + 3, pupil.y + 6, 2.8, 3.2))
        ctx.fillPath()
        return
    case .smug, .angry:
        break
    }

    // 上のふち。怒り目では目頭側を下げる
    let drop: CGFloat = eyes == .angry ? 9 : 0
    let topLeft = CGPoint(x: x0, y: top - (inner == .left ? drop : 0) + (inner == .left ? -1 : 1))
    let topRight = CGPoint(x: x1, y: top - (inner == .right ? drop : 0) + (inner == .right ? -1 : 1))
    let eye = CGMutablePath()
    eye.move(to: topLeft)
    eye.addLine(to: topRight)
    eye.addCurve(to: CGPoint(x: xm, y: bottom), control1: CGPoint(x: x1 + 2, y: top - h * 0.7), control2: CGPoint(x: x1 - 3, y: bottom))
    eye.addCurve(to: topLeft, control1: CGPoint(x: x0 + 3, y: bottom), control2: CGPoint(x: x0 - 2, y: top - h * 0.7))
    eye.closeSubpath()

    ctx.saveGState()
    ctx.addPath(eye)
    ctx.clip()
    ctx.setFillColor(Palette.eyeWhite)
    ctx.fill(CGRect(x: x0 - 4, y: bottom - 2, width: x1 - x0 + 8, height: h + 6))
    ctx.setFillColor(Palette.pupil)
    ctx.addPath(ellipse(pupil.x, pupil.y, pupilR.width, pupilR.height))
    ctx.fillPath()
    ctx.setFillColor(Palette.shine)
    ctx.addPath(ellipse(pupil.x + 4.5, pupil.y + 5, 2.6, 3.1))
    ctx.fillPath()
    ctx.restoreGState()
    stroke(ctx, eye)
    // まぶたの線は少し太く、少しはみ出させる
    let lid = CGMutablePath()
    lid.move(to: CGPoint(x: topLeft.x - 1.5, y: topLeft.y))
    lid.addLine(to: CGPoint(x: topRight.x + 1.5, y: topRight.y))
    stroke(ctx, lid, width: lineWidth * 1.3)
}

/// ω の口。舌ぺろのときは真ん中の下に舌を出す
func drawMouth(_ ctx: CGContext, _ mouth: Mouth) {
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    if mouth == .open {
        fillStroke(ctx, ellipse(103, 50.5, 2.6, 3.2), Palette.pupil, width: 1.5)
        return
    }
    if mouth == .catTongue {
        let tongue = CGMutablePath()
        tongue.addRoundedRect(in: CGRect(x: 98.5, y: 40.5, width: 9, height: 11), cornerWidth: 4.5, cornerHeight: 4.5)
        fillStroke(ctx, tongue, Palette.tongue, width: 1.6)
    }
    let w = CGMutablePath()
    w.move(to: CGPoint(x: 94, y: 55))
    w.addCurve(to: CGPoint(x: 103, y: 53), control1: CGPoint(x: 93.5, y: 49), control2: CGPoint(x: 101, y: 48.5))
    w.addCurve(to: CGPoint(x: 112, y: 55), control1: CGPoint(x: 105, y: 48.5), control2: CGPoint(x: 112.5, y: 49))
    stroke(ctx, w, width: lineWidth * 0.95)
}

// MARK: - 体

/// 短い足。pivot（付け根）から下に伸び、先が少し太い
func drawLeg(_ ctx: CGContext, pivot: CGPoint, angle: CGFloat, stretch: CGFloat, far: Bool) {
    ctx.saveGState()
    ctx.translateBy(x: pivot.x, y: pivot.y)
    ctx.rotate(by: angle * .pi / 180)
    let h = (pivot.y - groundY) * stretch
    let leg = CGMutablePath()
    leg.move(to: CGPoint(x: -6, y: 2))
    leg.addCurve(to: CGPoint(x: -6.5, y: -h + 4), control1: CGPoint(x: -6.5, y: -h * 0.4), control2: CGPoint(x: -7.5, y: -h * 0.7))
    leg.addCurve(to: CGPoint(x: 7, y: -h + 3), control1: CGPoint(x: -6, y: -h - 1), control2: CGPoint(x: 6, y: -h - 1))
    leg.addCurve(to: CGPoint(x: 6, y: 2), control1: CGPoint(x: 7.5, y: -h * 0.6), control2: CGPoint(x: 6.5, y: -h * 0.3))
    leg.closeSubpath()
    fillStroke(ctx, leg, far ? Palette.furFar : Palette.fur)
    ctx.restoreGState()
}

// 順番: 奥の後ろ足・奥の前足・手前の後ろ足・手前の前足
let legPivots = [CGPoint(x: 42, y: 24), CGPoint(x: 72, y: 24), CGPoint(x: 24, y: 25), CGPoint(x: 82, y: 25)]
let legRest: [CGFloat] = [-6, 8, -8, 12]

func drawStanding(_ ctx: CGContext, _ pose: Pose) {
    // しっぽ（外側にふくらんで上がり、先が丸い）
    let tail = CGMutablePath()
    tail.move(to: CGPoint(x: 20, y: 46))
    if pose.tailHang {
        tail.addCurve(to: CGPoint(x: 12, y: 14), control1: CGPoint(x: 8, y: 40), control2: CGPoint(x: 6, y: 24))
    } else if pose.tailStream {
        let s = pose.tail * 3
        tail.addCurve(to: CGPoint(x: 7, y: 62 + s), control1: CGPoint(x: 11, y: 47), control2: CGPoint(x: 7, y: 55 + s))
    } else {
        let s = pose.tail * 4
        tail.addCurve(to: CGPoint(x: 12 + s * 1.5, y: 99), control1: CGPoint(x: 4, y: 60), control2: CGPoint(x: 2 + s, y: 86))
    }
    thickLine(ctx, tail, width: 6.5)

    for i in [0, 1] {
        drawLeg(ctx, pivot: legPivots[i], angle: legRest[i] + pose.legs[i], stretch: pose.legStretch[i], far: true)
    }

    let body = CGMutablePath()
    body.move(to: CGPoint(x: 60, y: 50))
    body.addCurve(to: CGPoint(x: 16, y: 47), control1: CGPoint(x: 40, y: 58), control2: CGPoint(x: 24, y: 56))
    body.addCurve(to: CGPoint(x: 12, y: 24), control1: CGPoint(x: 10, y: 40), control2: CGPoint(x: 10, y: 30))
    body.addCurve(to: CGPoint(x: 34, y: 15), control1: CGPoint(x: 14, y: 17), control2: CGPoint(x: 24, y: 15))
    body.addCurve(to: CGPoint(x: 76, y: 15), control1: CGPoint(x: 50, y: 14), control2: CGPoint(x: 64, y: 13))
    body.addCurve(to: CGPoint(x: 90, y: 30), control1: CGPoint(x: 86, y: 17), control2: CGPoint(x: 92, y: 24))
    body.addCurve(to: CGPoint(x: 60, y: 50), control1: CGPoint(x: 84, y: 42), control2: CGPoint(x: 72, y: 48))
    body.closeSubpath()
    if pose.fluffy {
        spikes(ctx, cx: 40, cy: 32, rx: 28, ry: 20, count: 9, length: 7, from: 60, to: 200)
    }
    fillStroke(ctx, body, Palette.fur)

    for i in [2, 3] {
        drawLeg(ctx, pivot: legPivots[i], angle: legRest[i] + pose.legs[i], stretch: pose.legStretch[i], far: false)
    }
}

/// おすわり：胴体は丸いかたまりになり、しっぽは足元に回す
func drawSitting(_ ctx: CGContext, _ pose: Pose) {
    if pose.fluffy {
        spikes(ctx, cx: 42, cy: 26, rx: 30, ry: 22, count: 11, length: 8, from: 50, to: 205)
    }
    // 奥の前足 → 胴体 → 手前の前足
    drawLeg(ctx, pivot: CGPoint(x: 74, y: 26), angle: 4, stretch: 1, far: true)
    let body = CGMutablePath()
    body.move(to: CGPoint(x: 70, y: 48))
    body.addCurve(to: CGPoint(x: 14, y: 30), control1: CGPoint(x: 44, y: 54), control2: CGPoint(x: 16, y: 48))
    body.addCurve(to: CGPoint(x: 34, y: 4), control1: CGPoint(x: 12, y: 14), control2: CGPoint(x: 20, y: 4))
    body.addCurve(to: CGPoint(x: 72, y: 6), control1: CGPoint(x: 48, y: 4), control2: CGPoint(x: 62, y: 3))
    body.addCurve(to: CGPoint(x: 70, y: 48), control1: CGPoint(x: 86, y: 14), control2: CGPoint(x: 84, y: 40))
    body.closeSubpath()
    fillStroke(ctx, body, Palette.fur)
    // 後ろ足の先が少しのぞく
    fillStroke(ctx, ellipse(40, 6, 8, 4.5), Palette.fur)
    drawLeg(ctx, pivot: CGPoint(x: 84, y: 26), angle: 6, stretch: 1, far: false)

    // しっぽ（体の前を回って、先が上がる）
    let tail = CGMutablePath()
    tail.move(to: CGPoint(x: 16, y: 16))
    let tip = pose.tail * 3
    tail.addCurve(to: CGPoint(x: 104 + tip, y: 14 + abs(tip)), control1: CGPoint(x: 18, y: -2), control2: CGPoint(x: 96, y: 0))
    thickLine(ctx, tail, width: pose.fluffy ? 9 : 6.5)
}

func render(_ pose: Pose) -> CGImage {
    let ctx = newContext(pixelSize)
    ctx.scaleBy(x: scale, y: scale)
    ctx.translateBy(x: 2, y: 0)
    ctx.setLineJoin(.round)
    if pose.shadow {
        ctx.setFillColor(Palette.shadow)
        ctx.fillEllipse(in: CGRect(x: 12, y: groundY - 3.5, width: 128, height: 9))
    }
    ctx.saveGState()
    ctx.translateBy(x: 80, y: groundY + pose.bob + pose.lift)
    ctx.scaleBy(x: 1 + (1 - pose.squash) * 0.8, y: pose.squash)
    ctx.translateBy(x: -80, y: -groundY)
    ctx.translateBy(x: 80, y: 30)
    ctx.rotate(by: -pose.tilt * .pi / 180)
    ctx.translateBy(x: -80, y: -30)
    switch pose.view {
    case .stand: drawStanding(ctx, pose)
    case .sit: drawSitting(ctx, pose)
    }
    drawHead(ctx, pose)
    ctx.restoreGState()
    return ctx.makeImage()!
}

// MARK: - アニメーション

func idle() -> [Pose] {
    (0..<12).map { i in
        let s = CGFloat(sin(Double(i) / 12 * 2 * .pi))
        var p = Pose()
        p.tail = s
        p.headDY = s * 0.8
        p.squash = 1 + 0.01 * s
        p.eyes = i == 9 ? .closed : .smug
        return p
    }
}

/// 短い足でとことこ歩く。対角の足（手前の前足と奥の後ろ足など）が同じ向きに動く
func walk() -> [Pose] {
    (0..<6).map { i in
        let phase = Double(i) / 6 * 2 * .pi
        var p = Pose()
        let a = CGFloat(sin(phase)) * 18
        let swingA = CGFloat(max(0, cos(phase))), swingB = CGFloat(max(0, -cos(phase)))
        p.legs = [a, -a, -a, a]
        p.legStretch = [1 - 0.15 * swingA, 1 - 0.15 * swingB, 1 - 0.15 * swingB, 1 - 0.15 * swingA]
        p.bob = CGFloat(abs(sin(phase))) * 1.5
        p.headDY = -CGFloat(abs(sin(phase))) * 0.8
        p.tail = CGFloat(sin(phase)) * 0.6
        return p
    }
}

/// 走る（ギャロップ）：前足どうし・後ろ足どうしを揃えて、伸ばす → 縮めるを繰り返す。
/// 伸びた瞬間は宙に浮き、体は前に傾け、しっぽは後ろに流す
func run() -> [Pose] {
    (0..<6).map { i in
        let c = CGFloat(cos(Double(i) / 6 * 2 * .pi))
        var p = Pose()
        let front = 38 * c - 4, hind = -38 * c + 4
        p.legs = [hind - 8, front - 10, hind, front]
        p.legStretch = Array(repeating: c > 0 ? 1.08 : 0.9, count: 4)
        p.bob = 5 * max(0, c)
        p.squash = c < 0 ? 0.94 : 1.02
        p.tilt = 3 * c + 2
        p.headDY = -1.5
        p.tailStream = true
        p.tail = c
        return p
    }
}

func drag() -> [Pose] {
    [CGFloat(-6), 6].map { swing in
        var p = Pose()
        p.lift = 4
        p.shadow = false
        p.tailHang = true
        p.legs = [swing + 6, -swing - 8, -swing + 8, swing - 12]
        p.legStretch = [1.15, 1.15, 1.15, 1.15]
        p.eyes = .wide
        p.mouth = .open
        return p
    }
}

func fall() -> [Pose] {
    [CGFloat(34), 42].map { spread in
        var p = Pose()
        p.lift = 4
        p.shadow = false
        p.legs = [-spread, spread, -spread, spread]
        p.tail = 1
        p.eyes = .squeeze
        p.mouth = .open
        p.headDY = 2
        return p
    }
}

func land() -> [Pose] {
    [(0.86, 14, Eyes.squeeze), (0.94, 6, .closed), (1.02, 0, .smug)].map { squash, spread, eyes in
        var p = Pose()
        p.squash = CGFloat(squash)
        p.legs = [-CGFloat(spread), CGFloat(spread), -CGFloat(spread), CGFloat(spread)]
        p.eyes = eyes
        return p
    }
}

func sitFrame(_ configure: (inout Pose) -> Void) -> Pose {
    var p = Pose()
    p.view = .sit
    p.headDY = -5
    configure(&p)
    return p
}

/// おすわり：ジト目のまま、ときどきまばたきと首かしげ
func sit() -> [Pose] {
    (0..<36).map { i in
        sitFrame { p in
            p.tail = CGFloat(sin(Double(i) / 9 * 2 * .pi))
            p.eyes = (i == 14 || i == 30) ? .closed : .smug
            p.headTilt = i >= 16 && i < 28 ? 5 : 0
        }
    }
}

/// 舌ぺろ：目を閉じて ω から舌を出す
func blep() -> [Pose] {
    (0..<30).map { i in
        sitFrame { p in
            p.tail = CGFloat(sin(Double(i) / 10 * 2 * .pi)) * 0.5
            p.eyes = i < 3 ? .smug : .closed
            p.mouth = i >= 4 && i < 27 ? .catTongue : .cat
            p.headTilt = i >= 4 ? -4 : 0
        }
    }
}

/// 不機嫌：毛を逆立て、怒り目で舌を出す
func grumpy() -> [Pose] {
    (0..<28).map { i in
        sitFrame { p in
            let puffed = i >= 2 && i < 26
            p.fluffy = puffed
            p.squash = puffed ? 1.03 : 1
            p.eyes = puffed ? .angry : .smug
            p.mouth = puffed && i >= 6 ? .catTongue : .cat
            p.tail = i % 4 < 2 ? 1 : -1
        }
    }
}

// MARK: - 書き出し

func writePNG(_ image: CGImage, to url: URL) {
    try! FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    precondition(CGImageDestinationFinalize(dest), "failed to write \(url.path)")
}

func scaled(_ image: CGImage, to size: Int) -> CGImage {
    let ctx = newContext(size)
    ctx.interpolationQuality = .high
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
    return ctx.makeImage()!
}

/// 全フレームを並べたプレビュー（1行の上限を超えたら折り返す）
func contactSheet(_ rows: [[CGImage]], columns: Int = 12) -> CGImage {
    let wrapped = rows.flatMap { row in stride(from: 0, to: row.count, by: columns).map { Array(row[$0..<min($0 + columns, row.count)]) } }
    let cell = pixelSize / 2
    let sheet = CGContext(data: nil, width: columns * cell, height: wrapped.count * cell, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    sheet.interpolationQuality = .high
    for (r, row) in wrapped.enumerated() {
        for c in 0..<columns {
            let rect = CGRect(x: c * cell, y: (wrapped.count - 1 - r) * cell, width: cell, height: cell)
            sheet.setFillColor(rgb((r + c) % 2 == 0 ? 0xECECEC : 0xF8F8F8))
            sheet.fill(rect)
            if c < row.count { sheet.draw(row[c], in: rect) }
        }
    }
    return sheet.makeImage()!
}

let root = URL(fileURLWithPath: CommandLine.arguments[1])
let package = root.appendingPathComponent("DeskPal/Resources/Characters/neko.deskpal")
try? FileManager.default.removeItem(at: package)

let animations: [(key: String, dir: String, frames: [Pose])] = [
    ("idle", "idle", idle()), ("walk", "walk", walk()), ("run", "run", run()), ("drag", "drag", drag()),
    ("fall", "fall", fall()), ("land", "land", land()),
    ("sit", "pose/sit", sit()), ("blep", "pose/blep", blep()), ("grumpy", "pose/grumpy", grumpy()),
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
  "id": "jp.sasayama.neko",
  "name": "ノワールちゃん",
  "version": "0.3.0",
  "author": "ささやま",
  "spriteSize": { "width": \(pixelSize), "height": \(pixelSize) },
  "displayScale": 1.25,
  "anchor": { "x": \(pixelSize / 2), "y": \(Int(groundY * scale)) },
  "facing": "right",
  "hitInset": { "top": 54, "left": 20, "bottom": 0, "right": 14 },
  "animations": {
    "idle": { "path": "sprites/idle", "fps": 6, "loop": true },
    "walk": { "path": "sprites/walk", "fps": 8, "loop": true },
    "run": { "path": "sprites/run", "fps": 12, "loop": true },
    "drag": { "path": "sprites/drag", "fps": 6, "loop": true },
    "fall": { "path": "sprites/fall", "fps": 10, "loop": true },
    "land": { "path": "sprites/land", "fps": 12, "loop": false }
  },
  "poses": [
    { "name": "sit", "path": "sprites/pose/sit", "fps": 6, "loop": false, "weight": 3 },
    { "name": "blep", "path": "sprites/pose/blep", "fps": 6, "loop": false, "weight": 1 },
    { "name": "grumpy", "path": "sprites/pose/grumpy", "fps": 6, "loop": false, "weight": 1 }
  ],
  "behavior": { "walkSpeed": 40, "idleDuration": [2, 5], "poseProbability": 0.4,
                "runSpeed": 170, "runDistance": [250, 600], "runProbability": 0.3 }
}

"""
try! manifest.write(to: package.appendingPathComponent("character.json"), atomically: true, encoding: .utf8)
print("wrote \(package.path)")

if CommandLine.arguments.count > 2 {
    writePNG(contactSheet(sheetRows), to: URL(fileURLWithPath: CommandLine.arguments[2]))
    print("wrote preview \(CommandLine.arguments[2])")
}
