import AppKit
import CoreGraphics

/// アプリのアイコン（ハートを抱えた茶色のくま）。メニューバーのアイコンと、.app のアイコン（scripts/generate_app_icon）の両方で使う。
/// 100×100 の座標（左下が原点）で描き、渡された矩形に合わせて拡大する
enum BearIcon {
    struct Colors {
        var outline: CGColor
        var fur: CGColor        // 体・頭・耳
        var light: CGColor      // 耳の内側・鼻先・肉球
        var heart: CGColor

        static let bear = Colors(outline: rgb(0x4A2F1E), fur: rgb(0xB57B4C), light: rgb(0xEBCB9F), heart: rgb(0xF0899A))
    }

    struct Style {
        var lineWidth: CGFloat
        var colors: Colors
        /// 耳の内側・足の肉球・腕の線・鼻先の輪を描くか（小さく表示するときは省き、目を大きくする）
        var details: Bool
    }

    static func draw(in ctx: CGContext, rect: CGRect, style: Style) {
        ctx.saveGState()
        let s = min(rect.width, rect.height) / 100
        ctx.translateBy(x: rect.midX - 50 * s, y: rect.midY - 50 * s)
        ctx.scaleBy(x: s, y: s)
        ctx.setLineWidth(style.lineWidth)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        let c = style.colors

        /// 後ろの線を隠すように中を塗ってから、輪郭を描く
        func shape(_ path: CGPath, _ fill: CGColor) {
            ctx.addPath(path)
            ctx.setFillColor(fill)
            ctx.setStrokeColor(c.outline)
            ctx.drawPath(using: .fillStroke)
        }
        func line(_ path: CGPath) {
            ctx.addPath(path)
            ctx.setStrokeColor(c.outline)
            ctx.strokePath()
        }
        func dot(_ path: CGPath) {
            ctx.addPath(path)
            ctx.setFillColor(c.outline)
            ctx.fillPath()
        }
        func circle(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat? = nil) -> CGPath {
            let ry = ry ?? rx
            return CGPath(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2), transform: nil)
        }

        // 体（頭の下から、足の外側を回る）
        let body = CGMutablePath()
        body.move(to: CGPoint(x: 25, y: 46))
        body.addCurve(to: CGPoint(x: 15, y: 14), control1: CGPoint(x: 21, y: 36), control2: CGPoint(x: 14, y: 23))
        body.addCurve(to: CGPoint(x: 50, y: 2), control1: CGPoint(x: 17, y: 4), control2: CGPoint(x: 34, y: 2))
        body.addCurve(to: CGPoint(x: 85, y: 14), control1: CGPoint(x: 66, y: 2), control2: CGPoint(x: 83, y: 4))
        body.addCurve(to: CGPoint(x: 75, y: 46), control1: CGPoint(x: 86, y: 23), control2: CGPoint(x: 79, y: 36))
        body.closeSubpath()
        shape(body, c.fur)

        // 耳 → 頭
        for x in [CGFloat(28), 72] {
            shape(circle(x, 88, 10.5), c.fur)
            if style.details { shape(circle(x + (x < 50 ? 1.5 : -1.5), 86.5, 5), c.light) }
        }
        shape(circle(50, 66, 29, 27), c.fur)

        // 目
        let eye: CGFloat = style.details ? 2.9 : 4.2
        dot(circle(40.5, 72, eye))
        dot(circle(59.5, 72, eye))

        // ハート（胸の前）
        let heart = CGMutablePath()
        heart.move(to: CGPoint(x: 50, y: 41))
        heart.addCurve(to: CGPoint(x: 30.5, y: 35), control1: CGPoint(x: 46, y: 48.5), control2: CGPoint(x: 30.5, y: 48.5))
        heart.addCurve(to: CGPoint(x: 50, y: 12), control1: CGPoint(x: 30.5, y: 25), control2: CGPoint(x: 43, y: 18))
        heart.addCurve(to: CGPoint(x: 69.5, y: 35), control1: CGPoint(x: 57, y: 18), control2: CGPoint(x: 69.5, y: 25))
        heart.addCurve(to: CGPoint(x: 50, y: 41), control1: CGPoint(x: 69.5, y: 48.5), control2: CGPoint(x: 54, y: 48.5))
        heart.closeSubpath()
        shape(heart, c.heart)

        // 鼻先（ハートの上に重ねる）
        if style.details {
            shape(circle(50, 58.5, 11), c.light)
            dot(circle(50, 61, 3.4, 2.5))
        } else {
            dot(circle(50, 60, 4.4, 3.4))
        }

        // ハートを抱える腕
        if style.details {
            let arms = CGMutablePath()
            arms.move(to: CGPoint(x: 26.5, y: 27))
            arms.addQuadCurve(to: CGPoint(x: 35, y: 22.5), control: CGPoint(x: 30, y: 22))
            arms.move(to: CGPoint(x: 73.5, y: 27))
            arms.addQuadCurve(to: CGPoint(x: 65, y: 22.5), control: CGPoint(x: 70, y: 22))
            line(arms)
        }

        // 足（肉球）
        for x in [CGFloat(25), 75] {
            shape(circle(x, 12.5, 9.5), c.fur)
            if style.details { shape(circle(x, 12.5, 4.8), c.light) }
        }
        ctx.restoreGState()
    }

    static func rgb(_ hex: UInt32) -> CGColor {
        CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    /// メニューバー用。茶色のくまなので、ライト／ダークどちらの背景でも見える（テンプレート画像にはしない）
    static func menuBarImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            draw(in: ctx, rect: rect.insetBy(dx: 0.5, dy: 0.5),
                 style: Style(lineWidth: 6.5, colors: .bear, details: false))
            return true
        }
        image.isTemplate = false
        return image
    }
}
