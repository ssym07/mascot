// いぬ（仮）のスプライトと character.json を生成する。
// 横向きの白いいぬ（立ち耳・巻き尾・薄茶の足）。パーツ（奥の足・しっぽ・胴体と頭・手前の足）を
// 64×48 の座標系で描き（書き出しは4倍）、パーツごとに輪郭を付けてから重ねる。
// 手前の足は胴体と同じパーツとして描き、前足は胸の下、後ろ足はお尻の下から生やす。
// 前足はまっすぐな短い円柱、後ろ足は丸い太ももから後ろへゆるく曲がる。歩く・走るときは足先の位置を動かす。
//
//   ./scripts/generate_sprites.sh inu [preview.png]
//
// 出力先: DeskPal/Resources/Characters/inu.deskpal/

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let unit: CGFloat = 4              // 描画座標の1を何pxで書き出すか
let unitsWide: CGFloat = 64        // 描画座標の大きさ
let unitsHigh: CGFloat = 48
let width = Int(unitsWide * unit)  // 1フレームのピクセルサイズ（256 × 192px）
let height = Int(unitsHigh * unit)
let pawY: CGFloat = 2.5            // 肉球の中心の高さ（肉球の下が y = 1 の地面に着く）
let outlineWidth: CGFloat = 0.8    // 輪郭線の太さ（描画座標）
let displayScale = 1.75            // Retinaで描画座標の1 = 3.5pt

// MARK: - 色

struct RGB { var r, g, b: UInt8 }

func rgb(_ hex: UInt32) -> RGB {
    RGB(r: UInt8((hex >> 16) & 0xFF), g: UInt8((hex >> 8) & 0xFF), b: UInt8(hex & 0xFF))
}

func cg(_ c: RGB) -> CGColor {
    CGColor(srgbRed: CGFloat(c.r) / 255, green: CGFloat(c.g) / 255, blue: CGFloat(c.b) / 255, alpha: 1)
}

enum Palette {
    static let outline = rgb(0x4A3226)
    static let fur = rgb(0xFFF7EA)          // 白い毛
    static let furShade = rgb(0xEBD9C0)     // おなか・しっぽの下の影
    static let legFar = rgb(0xE2CFB2)       // 奥の足（体の影の色に寄せて、少しだけ見せる）
    static let earInner = rgb(0xEFA5A5)
    static let eye = rgb(0x2A1A12)
    static let shine = rgb(0xFFFFFF)
    static let mouth = rgb(0x8C3A3A)
    static let tongue = rgb(0xF27C8E)
}

// MARK: - ポーズ

enum Eyes { case open, wide, closed, squeeze }
enum Mouth { case smile, blep, pant, open }
enum View { case stand, sit }

struct Pose {
    var view: View = .stand
    var eyes: Eyes = .open
    var mouth: Mouth = .smile
    var bob: CGFloat = 0               // 胴体の上下（描画座標）。足は地面に残るので曲がる
    var lift: CGFloat = 0              // 体ごと浮く（掴まれる・落ちる）
    var stretch: CGFloat = 0           // 胴体を前後に伸ばす（走って伸びきったとき）
    var pitch: CGFloat = 0             // 体ごと前に傾ける（度）
    var headDY: CGFloat = 0
    var headTilt: CGFloat = 0          // 度、正で鼻先が上がる
    var earBack: CGFloat = 0           // 耳を後ろへ倒す角度（度）
    var tail: CGFloat = 0              // しっぽを付け根で回す角度（度、正で後ろへ倒れる）
    var tailDroop = false              // しっぽを垂らす
    var feet: [CGPoint]? = nil         // 足先（奥の後ろ足・奥の前足・手前の後ろ足・手前の前足）。nil なら立っている位置
    var shadow = true
}

// MARK: - レイヤー（パーツを描き、外側に輪郭を付けて重ねる）

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

final class Layer {
    let ctx: CGContext

    init() {
        ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: unit, y: unit)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
    }

    /// パーツの形を輪郭の色で塗りつぶしたものを周囲にずらして敷き、その上にパーツを重ねる
    func outlined() -> CGImage {
        let image = ctx.makeImage()!
        let silhouette = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                   space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let full = CGRect(x: 0, y: 0, width: width, height: height)
        silhouette.draw(image, in: full)
        silhouette.setBlendMode(.sourceIn)
        silhouette.setFillColor(cg(Palette.outline))
        silhouette.fill(full)
        let shape = silhouette.makeImage()!

        let out = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let r = outlineWidth * unit
        for k in 0..<16 {
            let a = CGFloat(k) / 16 * 2 * .pi
            out.draw(shape, in: full.offsetBy(dx: r * cos(a), dy: r * sin(a)))
        }
        out.draw(image, in: full)
        return out.makeImage()!
    }
}

/// 輪郭を付けたパーツを重ねる
func composite(_ layer: Layer, onto canvas: Layer) {
    canvas.ctx.draw(layer.outlined(), in: CGRect(x: 0, y: 0, width: unitsWide, height: unitsHigh))
}

// MARK: - 描画の部品

func fillEllipse(_ ctx: CGContext, _ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ c: RGB) {
    ctx.setFillColor(cg(c))
    ctx.fillEllipse(in: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
}

func fillPolygon(_ ctx: CGContext, _ points: [CGPoint], _ c: RGB) {
    ctx.setFillColor(cg(c))
    ctx.addLines(between: points)
    ctx.closePath()
    ctx.fillPath()
}

/// 角の丸い小さな四角（口・舌など）
func dot(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ c: RGB, w: CGFloat = 1, h: CGFloat = 1) {
    let r = min(w, h) * 0.4
    ctx.setFillColor(cg(c))
    ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil))
    ctx.fillPath()
}

func line(_ ctx: CGContext, _ from: CGPoint, _ to: CGPoint, width w: CGFloat, _ c: RGB) {
    ctx.setStrokeColor(cg(c))
    ctx.setLineWidth(w)
    ctx.move(to: from)
    ctx.addLine(to: to)
    ctx.strokePath()
}

/// すでに描いた部分の上にだけ塗る（影など）
func shade(_ ctx: CGContext, _ draw: () -> Void) {
    ctx.saveGState()
    ctx.setBlendMode(.sourceAtop)
    draw()
    ctx.restoreGState()
}

func rotated(_ ctx: CGContext, around c: CGPoint, degrees: CGFloat, _ draw: () -> Void) {
    ctx.saveGState()
    ctx.translateBy(x: c.x, y: c.y)
    ctx.rotate(by: degrees * .pi / 180)
    ctx.translateBy(x: -c.x, y: -c.y)
    draw()
    ctx.restoreGState()
}

func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }

// MARK: - 頭

/// 頭（横顔）。c は頭の丸みの中心。鼻先は右（+x）
func drawHead(_ ctx: CGContext, center c: CGPoint, _ pose: Pose) {
    rotated(ctx, around: c, degrees: pose.headTilt) {
        // 立ち耳（奥 → 手前）。付け根を中心に後ろへ倒せる
        for (base, tip, inner) in [(CGPoint(x: -5, y: 4), CGPoint(x: -4, y: 13), false),
                                   (CGPoint(x: -1, y: 5), CGPoint(x: 1, y: 14), true)] {
            let root = c + base + CGPoint(x: 3, y: 0)
            rotated(ctx, around: root, degrees: pose.earBack) {
                let ear = [c + base, c + tip, c + base + CGPoint(x: 6, y: 0.5)]
                fillPolygon(ctx, ear, Palette.fur)
                if inner {
                    line(ctx, c + base + CGPoint(x: 3, y: 1.5), c + tip + CGPoint(x: 0.5, y: -3.5), width: 1.5, Palette.earInner)
                }
            }
        }
        // 頭・マズル・首まわりのふさ毛
        fillEllipse(ctx, c.x, c.y, 7.5, 6.5, Palette.fur)
        fillEllipse(ctx, c.x + 7, c.y - 2.5, 4.5, 3.2, Palette.fur)
        fillEllipse(ctx, c.x - 3, c.y - 4.5, 5, 5, Palette.fur)
        shade(ctx) {
            fillEllipse(ctx, c.x + 1, c.y - 9, 8, 3, Palette.furShade)
        }

        drawMouth(ctx, c, pose.mouth)
        // 鼻
        fillEllipse(ctx, c.x + 11.2, c.y - 1.1, 1.3, 1.05, Palette.eye)
        fillEllipse(ctx, c.x + 11, c.y - 0.6, 0.4, 0.3, Palette.shine)
        drawEye(ctx, CGPoint(x: c.x + 3.5, y: c.y + 1), pose.eyes)
    }
}

func drawEye(_ ctx: CGContext, _ e: CGPoint, _ eyes: Eyes) {
    ctx.setLineCap(.round)
    switch eyes {
    case .open:
        fillEllipse(ctx, e.x + 1, e.y + 0.5, 1.15, 1.5, Palette.eye)
        fillEllipse(ctx, e.x + 1.45, e.y + 1.1, 0.45, 0.5, Palette.shine)
    case .wide:
        fillEllipse(ctx, e.x + 1, e.y + 0.5, 1.5, 1.8, Palette.eye)
        fillEllipse(ctx, e.x + 1.6, e.y + 1.2, 0.55, 0.6, Palette.shine)
    case .closed:
        ctx.setStrokeColor(cg(Palette.eye))
        ctx.setLineWidth(0.6)
        ctx.move(to: CGPoint(x: e.x - 0.2, y: e.y + 0.4))
        ctx.addQuadCurve(to: CGPoint(x: e.x + 2.2, y: e.y + 0.4), control: CGPoint(x: e.x + 1, y: e.y - 0.8))
        ctx.strokePath()
    case .squeeze:
        // >
        ctx.setStrokeColor(cg(Palette.eye))
        ctx.setLineWidth(0.6)
        ctx.addLines(between: [CGPoint(x: e.x, y: e.y + 1.6), CGPoint(x: e.x + 2, y: e.y + 0.5), CGPoint(x: e.x, y: e.y - 0.6)])
        ctx.strokePath()
    }
}

/// 口。マズルの下に描く
func drawMouth(_ ctx: CGContext, _ c: CGPoint, _ mouth: Mouth) {
    switch mouth {
    case .smile, .blep:
        if mouth == .blep {
            dot(ctx, c.x + 6.6, c.y - 6.6, Palette.tongue, w: 1.8, h: 2.2)
        }
        ctx.setStrokeColor(cg(Palette.outline))
        ctx.setLineWidth(0.55)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: c.x + 4.2, y: c.y - 3.8))
        ctx.addQuadCurve(to: CGPoint(x: c.x + 8.8, y: c.y - 4.6), control: CGPoint(x: c.x + 5.5, y: c.y - 5.6))
        ctx.strokePath()
    case .open:
        dot(ctx, c.x + 6, c.y - 6, Palette.mouth, w: 3, h: 2)
    case .pant:
        // 口を開けて、マズルの下に舌を垂らす
        fillEllipse(ctx, c.x + 6.4, c.y - 5.2, 2.8, 1.1, Palette.mouth)
        fillEllipse(ctx, c.x + 6, c.y - 7, 1.4, 2.2, Palette.tongue)
        ctx.setStrokeColor(cg(Palette.mouth))
        ctx.setLineWidth(0.35)
        ctx.move(to: CGPoint(x: c.x + 6, y: c.y - 5.6))
        ctx.addLine(to: CGPoint(x: c.x + 6, y: c.y - 7.4))
        ctx.strokePath()
    }
}

// MARK: - 足

enum LegKind { case front, hind }

/// 足の長さ（付け根から足先の中心まで）と太さ
let frontLegLength: CGFloat = 9.6
let hindLegLength: CGFloat = 10.8
let frontLegWidth: CGFloat = 3.6
let hindLegWidth: CGFloat = 3.4

let legKinds: [LegKind] = [.hind, .front, .hind, .front]

/// 立っているときの胴体の中心
let bodyCenter = CGPoint(x: 27, y: 17)

/// 足の付け根。前足は胸の下、後ろ足はお尻の下。順番: 奥の後ろ足・奥の前足・手前の後ろ足・手前の前足
func legPivots(body b: CGPoint, stretch: CGFloat = 0) -> [CGPoint] {
    [b + CGPoint(x: -6.5 - stretch, y: -4), b + CGPoint(x: 8 + stretch, y: -5),
     b + CGPoint(x: -9.5 - stretch, y: -4), b + CGPoint(x: 11 + stretch, y: -5)]
}

/// 立っているときの足先
let restFeet: [CGPoint] = legPivots(body: bodyCenter).enumerated().map { i, p in
    CGPoint(x: p.x + (legKinds[i] == .front ? 0.3 : 0.5), y: pawY)
}

/// 足。前足はまっすぐな短い円柱、後ろ足は後ろへゆるく曲げる（足先が近いほど少し深く曲がる）。
/// 足先が届かないときは、届く長さまで伸ばしてその方向へ向ける。足先は足とほぼ同じ幅の小さな楕円
func drawLeg(_ ctx: CGContext, pivot: CGPoint, foot target: CGPoint, kind: LegKind, color: RGB) {
    let length = kind == .front ? frontLegLength : hindLegLength
    var dx = target.x - pivot.x, dy = target.y - pivot.y
    let d = max(hypot(dx, dy), 0.01)
    if d > length {
        dx *= length / d; dy *= length / d
    }
    let reach = min(d, length)
    let foot = CGPoint(x: pivot.x + dx, y: pivot.y + dy)

    ctx.setStrokeColor(cg(color))
    ctx.setLineCap(.round)
    ctx.move(to: pivot)
    switch kind {
    case .front:
        ctx.setLineWidth(frontLegWidth)
        ctx.addLine(to: foot)
    case .hind:
        let slack = min(sqrt(max(0, length * length - reach * reach)) / 2, 2)
        let bulge = -(1 + slack)
        // 付け根 → 足先の向きに垂直な向き（下向きの足では前）。後ろ足は逆向きにふくらませる
        let normal = CGPoint(x: -dy / reach, y: dx / reach)
        let control = CGPoint(x: (pivot.x + foot.x) / 2 + normal.x * bulge, y: (pivot.y + foot.y) / 2 + normal.y * bulge)
        ctx.setLineWidth(hindLegWidth)
        ctx.addQuadCurve(to: foot, control: control)
    }
    ctx.strokePath()
    fillEllipse(ctx, foot.x + 0.4, foot.y - 0.1, 2.1, 1.3, color)
}

/// 太ももの前のふちの線（胴体の中に描き、後ろ足がお尻から生えていることを見せる）
func thighLine(_ ctx: CGContext, from: CGPoint, to: CGPoint, control: CGPoint) {
    ctx.setStrokeColor(cg(Palette.outline))
    ctx.setLineWidth(0.6)
    ctx.setLineCap(.round)
    ctx.move(to: from)
    ctx.addQuadCurve(to: to, control: control)
    ctx.strokePath()
}

// MARK: - しっぽ

/// ふさふさの巻き尾。root（付け根）から背中の上へ反り上がる
func drawTail(_ ctx: CGContext, root r: CGPoint, angle: CGFloat, droop: Bool) {
    rotated(ctx, around: r, degrees: angle) {
        ctx.setStrokeColor(cg(Palette.fur))
        ctx.setLineWidth(6)
        ctx.move(to: r)
        if droop {
            ctx.addQuadCurve(to: r + CGPoint(x: -3, y: -9), control: r + CGPoint(x: -6, y: -2))
            ctx.strokePath()
            fillEllipse(ctx, r.x - 3, r.y - 9, 2.5, 3, Palette.fur)
        } else {
            ctx.addQuadCurve(to: r + CGPoint(x: -3, y: 11), control: r + CGPoint(x: -10, y: 3))
            ctx.strokePath()
            // 先のふさ（前へ巻く）
            fillEllipse(ctx, r.x - 1.5, r.y + 11, 4, 3.5, Palette.fur)
            fillEllipse(ctx, r.x + 2, r.y + 10, 2.5, 2.5, Palette.fur)
            shade(ctx) {
                fillEllipse(ctx, r.x - 7, r.y + 3, 2.5, 4, Palette.furShade)
            }
        }
    }
}

// MARK: - 立ち姿

func renderStanding(_ pose: Pose, into canvas: Layer) {
    let b = CGPoint(x: bodyCenter.x, y: bodyCenter.y + pose.bob)
    let pivots = legPivots(body: b, stretch: pose.stretch)
    let feet = pose.feet ?? restFeet
    // 全体を持ち上げ・前に傾ける
    func rig(_ layer: Layer) -> CGContext {
        let ctx = layer.ctx
        ctx.translateBy(x: 0, y: pose.lift)
        ctx.translateBy(x: 30, y: 14)
        ctx.rotate(by: -pose.pitch * .pi / 180)
        ctx.translateBy(x: -30, y: -14)
        return ctx
    }

    let farLegs = Layer()
    let ctxFar = rig(farLegs)
    for i in [0, 1] {
        drawLeg(ctxFar, pivot: pivots[i], foot: feet[i], kind: legKinds[i], color: Palette.legFar)
    }

    let tail = Layer()
    drawTail(rig(tail), root: b + CGPoint(x: -11 - pose.stretch, y: 4), angle: pose.tail, droop: pose.tailDroop)

    // 胴体と手前の足は1つのパーツにして、足の付け根に輪郭線を出さない。
    // 足 → 太もも → 胴体の順に重ね、最後に影をかけて、胴体の下から足が出ているように見せる
    let torso = Layer()
    let ctx = rig(torso)
    let s = pose.stretch
    for i in [2, 3] {
        drawLeg(ctx, pivot: pivots[i], foot: feet[i], kind: legKinds[i], color: Palette.fur)
    }
    let hip = pivots[2]
    fillEllipse(ctx, hip.x, hip.y + 1.5, 4.5, 5.5, Palette.fur)                 // 太もも
    fillEllipse(ctx, b.x - 1, b.y + 0.8, 12.5 + s, 7.2, Palette.fur)            // 胴体（おなかは少し引き上げる）
    fillEllipse(ctx, b.x - 9.5 - s, b.y, 6.5, 7.5, Palette.fur)                 // お尻
    fillEllipse(ctx, b.x + 10 + s, b.y + 0.5, 7.5, 8.5, Palette.fur)            // 厚めの胸
    fillEllipse(ctx, b.x + 14 + s, b.y + 6, 5.5, 6.5, Palette.fur)              // 首
    fillPolygon(ctx, [b + CGPoint(x: 10 + s, y: -7), b + CGPoint(x: 14 + s, y: -10),
                      b + CGPoint(x: 16.5 + s, y: -4.5)], Palette.fur)          // 胸の毛先
    shade(ctx) {
        fillEllipse(ctx, b.x - 1, b.y - 8, 14 + s, 2.2, Palette.furShade)
    }
    thighLine(ctx, from: hip + CGPoint(x: 3.2, y: 6), to: hip + CGPoint(x: 2.6, y: -3), control: hip + CGPoint(x: 6, y: 1.5))
    drawHead(ctx, center: b + CGPoint(x: 17 + s, y: 9 + pose.headDY), pose)

    for layer in [farLegs, tail, torso] {
        composite(layer, onto: canvas)
    }
}

// MARK: - おすわり

func renderSitting(_ pose: Pose, into canvas: Layer) {
    let tail = Layer()
    // 地面に沿って後ろへのばし、先を上げる
    let tctx = tail.ctx
    rotated(tctx, around: CGPoint(x: 17, y: 5), degrees: pose.tail) {
        tctx.setStrokeColor(cg(Palette.fur))
        tctx.setLineWidth(4)
        tctx.move(to: CGPoint(x: 17, y: 5))
        tctx.addQuadCurve(to: CGPoint(x: 8, y: 9), control: CGPoint(x: 10, y: 2))
        tctx.strokePath()
        fillEllipse(tctx, 8, 10, 3, 3.5, Palette.fur)
        shade(tctx) { fillEllipse(tctx, 12, 2, 5, 2, Palette.furShade) }
    }

    let farLeg = Layer()
    drawLeg(farLeg.ctx, pivot: CGPoint(x: 34, y: 13), foot: CGPoint(x: 34.3, y: pawY), kind: .front, color: Palette.legFar)

    // 胴体・後ろ足・手前の前足は1つのパーツ
    let torso = Layer()
    let ctx = torso.ctx
    drawLeg(ctx, pivot: CGPoint(x: 37, y: 13), foot: CGPoint(x: 37.5, y: pawY), kind: .front, color: Palette.fur)
    // 前に出した後ろ足の先
    line(ctx, CGPoint(x: 24, y: 5), CGPoint(x: 28.5, y: pawY), width: 3, Palette.fur)
    fillEllipse(ctx, 29, pawY - 0.1, 2.1, 1.3, Palette.fur)
    // 前を起こした胴体と胸、地面についた太もも
    rotated(ctx, around: CGPoint(x: 25, y: 13), degrees: 48) {
        fillEllipse(ctx, 25, 13, 11.5, 8.5, Palette.fur)
    }
    fillEllipse(ctx, 32, 17, 7.5, 9, Palette.fur)
    fillEllipse(ctx, 35, 23, 5.5, 6.5, Palette.fur)
    fillPolygon(ctx, [CGPoint(x: 32, y: 10), CGPoint(x: 37, y: 7), CGPoint(x: 39, y: 12)], Palette.fur)
    fillEllipse(ctx, 21, 9, 6.5, 6, Palette.fur)
    shade(ctx) {
        fillEllipse(ctx, 23, 3, 11, 2.5, Palette.furShade)
    }
    thighLine(ctx, from: CGPoint(x: 15.5, y: 13), to: CGPoint(x: 27, y: 6.5), control: CGPoint(x: 25, y: 16.5))
    drawHead(ctx, center: CGPoint(x: 40, y: 30 + pose.headDY), pose)

    for layer in [tail, farLeg, torso] {
        composite(layer, onto: canvas)
    }
}

func render(_ pose: Pose) -> CGImage {
    let canvas = Layer()
    if pose.shadow {
        canvas.ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.13))
        canvas.ctx.fillEllipse(in: CGRect(x: 13, y: 0, width: 36, height: 2.6))
    }
    switch pose.view {
    case .stand: renderStanding(pose, into: canvas)
    case .sit: renderSitting(pose, into: canvas)
    }
    return canvas.ctx.makeImage()!
}

// MARK: - アニメーション

/// 1本の足先の動き。phase（0〜1）のうち duty の間は地面について後ろへ動き、残りは持ち上げて前へ戻す
func gaitFoot(_ leg: Int, phase: Double, duty: Double, stride: CGFloat, lift: CGFloat) -> (point: CGPoint, grounded: Bool) {
    let t = phase - floor(phase)
    let rest = restFeet[leg]
    if t < duty {
        let u = CGFloat(t / duty)
        return (CGPoint(x: rest.x + stride * (0.5 - u), y: rest.y), true)
    }
    let u = CGFloat((t - duty) / (1 - duty))
    let ease = (1 - cos(u * .pi)) / 2
    return (CGPoint(x: rest.x + stride * (ease - 0.5), y: rest.y + lift * sin(u * .pi)), false)
}

/// 足どりの1周を frames 枚に分ける。landing は各足が地面に着く時刻（0〜1）。
/// 地面に着いている足の数で胴体の上下を決める（着いている足は地面に残り、曲がって受け止める）
func gait(frames: Int, landing: [Double], duty: Double, stride: CGFloat, lift: CGFloat,
          bob: (Int) -> CGFloat, _ configure: (inout Pose, Double, Int) -> Void) -> [Pose] {
    (0..<frames).map { i in
        let t = Double(i) / Double(frames)
        let steps = (0..<4).map { gaitFoot($0, phase: t - landing[$0], duty: duty, stride: stride, lift: lift) }
        let grounded = steps.filter(\.grounded).count
        var p = Pose()
        p.bob = bob(grounded)
        p.feet = steps.map(\.point)
        configure(&p, t, grounded)
        return p
    }
}

func idle() -> [Pose] {
    (0..<12).map { i in
        var p = Pose()
        p.tail = CGFloat(sin(Double(i) / 12 * 2 * .pi)) * 8
        p.earBack = i == 5 || i == 6 ? 12 : 0          // 耳をぴくっとさせる
        p.eyes = i == 9 ? .closed : .open
        return p
    }
}

/// 歩く：奥の後ろ足 → 奥の前足 → 手前の後ろ足 → 手前の前足 の順に1本ずつ着く4拍子
func walk() -> [Pose] {
    gait(frames: 8, landing: [0, 0.25, 0.5, 0.75], duty: 0.62, stride: 9, lift: 3,
         bob: { $0 <= 2 ? 1 : 0 }) { p, t, _ in
        p.headDY = p.bob > 0 ? -1 : 0
        p.tail = CGFloat(sin(t * 4 * .pi)) * 10
    }
}

/// 走る（ギャロップ）：後ろ足2本で蹴って体を伸ばして宙に浮き、前足2本で着地し、体を縮めてまた浮く。
/// 耳を後ろへ倒し、舌を出し、しっぽは後ろへ流す
func run() -> [Pose] {
    gait(frames: 8, landing: [0, 0.4, 0.06, 0.46], duty: 0.3, stride: 14, lift: 5,
         bob: { [2, 1, 0, 0, 0][$0] }) { p, t, grounded in
        let extended = t > 0.3 && t < 0.45               // 後ろ足が離れてから前足が着くまで
        p.stretch = extended ? 2 : grounded == 0 ? -1 : 0
        p.pitch = 4 * CGFloat(sin((t - 0.2) * 2 * .pi))
        p.earBack = 35
        p.mouth = .pant
        p.tail = 40 + 10 * CGFloat(sin(t * 2 * .pi))
        p.headDY = -1
    }
}

/// 掴まれる：足をだらんと下げ、しっぽも垂らす
func drag() -> [Pose] {
    [CGFloat(-1), 1].map { swing in
        var p = Pose()
        p.lift = 3
        p.shadow = false
        p.tailDroop = true
        p.feet = legPivots(body: bodyCenter).enumerated().map { i, pivot in
            CGPoint(x: pivot.x + (legKinds[i] == .front ? 1 + swing : -1 - swing), y: pivot.y - 20)
        }
        p.earBack = -8
        p.eyes = .wide
        p.mouth = .open
        return p
    }
}

/// 落ちる：前足を前へ、後ろ足を後ろへ広げる
func fall() -> [Pose] {
    [CGFloat(6), 8].map { spread in
        var p = Pose()
        p.lift = 4
        p.shadow = false
        p.feet = legPivots(body: bodyCenter).enumerated().map { i, pivot in
            CGPoint(x: pivot.x + (legKinds[i] == .front ? spread : -spread), y: pivot.y - 10)
        }
        p.tail = -10
        p.earBack = -15
        p.eyes = .squeeze
        p.mouth = .open
        return p
    }
}

/// 着地：足を曲げて受け止め、もとに戻る
func land() -> [Pose] {
    [(-3, 3, Eyes.squeeze), (-1, 1, .open), (0, 0, .open)].map { bob, spread, eyes in
        var p = Pose()
        p.bob = CGFloat(bob)
        p.feet = restFeet.enumerated().map { i, f in
            CGPoint(x: f.x + (legKinds[i] == .front ? 1 : -1) * CGFloat(spread), y: pawY)
        }
        p.earBack = bob < 0 ? 15 : 0
        p.eyes = eyes
        return p
    }
}

func sitFrame(_ configure: (inout Pose) -> Void) -> Pose {
    var p = Pose()
    p.view = .sit
    configure(&p)
    return p
}

/// おすわり：目は開けたまま、しっぽをゆらし、ときどき首をかしげる
func sit() -> [Pose] {
    (0..<36).map { i in
        sitFrame { p in
            p.tail = CGFloat(sin(Double(i) / 9 * 2 * .pi)) * 8
            p.headTilt = i >= 16 && i < 28 ? 8 : 0
            p.earBack = i >= 16 && i < 28 ? -6 : 0
        }
    }
}

/// 舌ぺろ：おすわりで舌をちょこっと出す。目は開けたまま
func blep() -> [Pose] {
    (0..<30).map { i in
        sitFrame { p in
            p.tail = CGFloat(sin(Double(i) / 10 * 2 * .pi)) * 6
            p.mouth = i >= 4 && i < 27 ? .blep : .smile
            p.headTilt = i >= 4 ? -6 : 0
        }
    }
}

/// よろこび：しっぽをぶんぶん振り、舌を出してはっはっ。その場で小さく跳ね、跳ねるたびに前足を浮かせる
func happy() -> [Pose] {
    (0..<32).map { i in
        var p = Pose()
        let active = i >= 2 && i < 30
        let hop = active && i % 4 >= 2
        p.tail = active ? (i % 2 == 0 ? -15 : 20) : 0
        p.mouth = active ? .pant : .smile
        p.lift = hop ? 2 : 0
        p.pitch = hop ? -5 : 0
        p.earBack = active ? 10 : 0
        p.feet = restFeet.enumerated().map { k, f in
            let tuck: CGFloat = hop && legKinds[k] == .front ? 3 : 0
            return CGPoint(x: f.x + tuck * 0.5, y: f.y + tuck)
        }
        return p
    }
}

// MARK: - 書き出し

func writePNG(_ image: CGImage, to url: URL) {
    try! FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    precondition(CGImageDestinationFinalize(dest), "failed to write \(url.path)")
}

/// 縦横比を保って size × size の正方形に収める（サムネイル）
func thumbnail(_ image: CGImage, size: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    let h = CGFloat(size) * CGFloat(image.height) / CGFloat(image.width)
    ctx.draw(image, in: CGRect(x: 0, y: (CGFloat(size) - h) / 2, width: CGFloat(size), height: h))
    return ctx.makeImage()!
}

/// 全フレームを並べたプレビュー（半分の大きさ、1行の上限を超えたら折り返す）
func contactSheet(_ rows: [[CGImage]], columns: Int = 12) -> CGImage {
    let wrapped = rows.flatMap { row in stride(from: 0, to: row.count, by: columns).map { Array(row[$0..<min($0 + columns, row.count)]) } }
    let cellW = width / 2, cellH = height / 2
    let sheet = CGContext(data: nil, width: columns * cellW, height: wrapped.count * cellH, bitsPerComponent: 8, bytesPerRow: 0,
                          space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    sheet.interpolationQuality = .high
    for (r, row) in wrapped.enumerated() {
        for c in 0..<columns {
            let rect = CGRect(x: c * cellW, y: (wrapped.count - 1 - r) * cellH, width: cellW, height: cellH)
            sheet.setFillColor(cg(rgb((r + c) % 2 == 0 ? 0xBFD8E8 : 0xCFE3EF)))
            sheet.fill(rect)
            if c < row.count { sheet.draw(row[c], in: rect) }
        }
    }
    return sheet.makeImage()!
}

/// 不透明な部分を囲む矩形（影は除く）。当たり判定に使う
func opaqueBounds(_ images: [CGImage]) -> (top: Int, left: Int, bottom: Int, right: Int) {
    var minX = width, maxX = 0, minRow = height, maxRow = 0
    for image in images {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: sRGB,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let p = ctx.data!.assumingMemoryBound(to: UInt8.self)
        for row in 0..<height {          // row 0 が画像の上端
            for x in 0..<width where p[(row * width + x) * 4 + 3] > 200 {
                minX = min(minX, x); maxX = max(maxX, x); minRow = min(minRow, row); maxRow = max(maxRow, row)
            }
        }
    }
    return (minRow, minX, height - 1 - maxRow, width - 1 - maxX)
}

let root = URL(fileURLWithPath: CommandLine.arguments[1])
let package = root.appendingPathComponent("DeskPal/Resources/Characters/inu.deskpal")
try? FileManager.default.removeItem(at: package)

let animations: [(key: String, dir: String, frames: [Pose])] = [
    ("idle", "idle", idle()), ("walk", "walk", walk()), ("run", "run", run()), ("drag", "drag", drag()),
    ("fall", "fall", fall()), ("land", "land", land()),
    ("sit", "pose/sit", sit()), ("blep", "pose/blep", blep()), ("happy", "pose/happy", happy()),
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
writePNG(thumbnail(render(idle()[0]), size: 64),
         to: package.appendingPathComponent("thumbnail.png"))

// 当たり判定は、待機と歩きのフレームで不透明な部分を囲む矩形
let hit = opaqueBounds(sheetRows[0] + sheetRows[1])

// 走る確率はねこ（0.3）より高い
let manifest = """
{
  "formatVersion": 1,
  "id": "jp.sasayama.inu",
  "name": "こむぎちゃん",
  "version": "0.3.0",
  "author": "ささやま",
  "spriteSize": { "width": \(width), "height": \(height) },
  "displayScale": \(displayScale),
  "anchor": { "x": \(width / 2), "y": \(Int(unit)) },
  "facing": "right",
  "hitInset": { "top": \(hit.top), "left": \(hit.left), "bottom": 0, "right": \(hit.right) },
  "animations": {
    "idle": { "path": "sprites/idle", "fps": 6, "loop": true },
    "walk": { "path": "sprites/walk", "fps": 10, "loop": true },
    "run": { "path": "sprites/run", "fps": 14, "loop": true },
    "drag": { "path": "sprites/drag", "fps": 6, "loop": true },
    "fall": { "path": "sprites/fall", "fps": 10, "loop": true },
    "land": { "path": "sprites/land", "fps": 12, "loop": false }
  },
  "poses": [
    { "name": "sit", "path": "sprites/pose/sit", "fps": 6, "loop": false, "weight": 3 },
    { "name": "blep", "path": "sprites/pose/blep", "fps": 6, "loop": false, "weight": 1 },
    { "name": "happy", "path": "sprites/pose/happy", "fps": 12, "loop": false, "weight": 2 }
  ],
  "behavior": { "walkSpeed": 50, "idleDuration": [2, 4], "poseProbability": 0.4,
                "runSpeed": 190, "runDistance": [300, 700], "runProbability": 0.6 }
}

"""
try! manifest.write(to: package.appendingPathComponent("character.json"), atomically: true, encoding: .utf8)
print("wrote \(package.path)")

if CommandLine.arguments.count > 2 {
    writePNG(contactSheet(sheetRows), to: URL(fileURLWithPath: CommandLine.arguments[2]))
    print("wrote preview \(CommandLine.arguments[2])")
}
