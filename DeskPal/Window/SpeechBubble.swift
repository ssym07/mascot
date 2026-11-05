import AppKit

/// キャラの頭の上に出す吹き出し。クリックは素通りさせ、キャラの移動に合わせて付いていく。
/// 小さいので1枚のウィンドウにし、今いる画面の中に収まるように位置を寄せる（画面をまたがない）
@MainActor
final class SpeechBubble {
    private static let fadeInDuration: TimeInterval = 0.15
    private static let fadeOutDuration: TimeInterval = 0.25

    private let window: PetWindow
    private let view = SpeechBubbleView()
    private var remaining: TimeInterval = 0
    /// 0〜1。フェードの進み具合
    private var fade: CGFloat = 0
    private var hoverAlpha: CGFloat = 1
    private var anchor: CGPoint?
    private var clampRect: CGRect = .zero

    init() {
        window = PetWindow(contentSize: NSSize(width: 1, height: 1))
        window.ignoresMouseEvents = true
        window.hasShadow = true
        window.alphaValue = 0
        window.contentView = view
    }

    var isVisible: Bool { window.isVisible }

    func say(_ text: String, duration: TimeInterval) {
        view.text = text
        window.setContentSize(view.fittingBubbleSize)
        remaining = duration
        if let anchor { place(anchor: anchor) }
        applyAlpha()
        window.orderFrontRegardless()
        window.invalidateShadow()
    }

    func hide() {
        remaining = 0
        fade = 0
        window.alphaValue = 0
        window.orderOut(nil)
    }

    /// anchor は吹き出しのしっぽの先（スクリーン座標）。clampRect は吹き出しを収める範囲（今いる画面の visibleFrame）
    func move(anchor: CGPoint, within clampRect: CGRect) {
        self.anchor = anchor
        self.clampRect = clampRect
        if window.isVisible { place(anchor: anchor) }
    }

    /// 表示時間とフェードを進める。hoverAlpha はキャラと同じ半透明の度合い
    func update(dt: TimeInterval, hoverAlpha: CGFloat) {
        self.hoverAlpha = hoverAlpha
        guard window.isVisible else { return }
        if remaining > 0 {
            remaining -= dt
            fade = min(1, fade + CGFloat(dt / Self.fadeInDuration))
        } else {
            fade = max(0, fade - CGFloat(dt / Self.fadeOutDuration))
            if fade == 0 {
                hide()
                return
            }
        }
        applyAlpha()
    }

    private func applyAlpha() {
        let alpha = fade * hoverAlpha
        if window.alphaValue != alpha { window.alphaValue = alpha }
    }

    private func place(anchor: CGPoint) {
        let size = window.frame.size
        var origin = CGPoint(x: anchor.x - size.width / 2, y: anchor.y - SpeechBubbleView.margin)
        if !clampRect.isEmpty {
            origin.x = min(max(origin.x, clampRect.minX), max(clampRect.minX, clampRect.maxX - size.width))
            origin.y = min(max(origin.y, clampRect.minY), max(clampRect.minY, clampRect.maxY - size.height))
        }
        // integral は外側へ丸めて大きさが毎回伸びるので、原点だけを丸める
        let frame = CGRect(origin: CGPoint(x: origin.x.rounded(), y: origin.y.rounded()), size: size)
        if window.frame != frame { window.setFrame(frame, display: false) }
        // 画面の端で吹き出しが寄せられても、しっぽはキャラを指したままにする
        view.setTailX(anchor.x - frame.minX)
    }
}

/// 角の丸い吹き出しと、下向きのしっぽ
final class SpeechBubbleView: NSView {
    static let margin: CGFloat = 4          // 影の分の余白
    private static let padding = NSSize(width: 12, height: 8)
    private static let tailHeight: CGFloat = 10
    private static let tailWidth: CGFloat = 14
    private static let radius: CGFloat = 12
    private static let maxTextWidth: CGFloat = 220

    var text = "" {
        didSet { needsDisplay = true }
    }
    private var tailX: CGFloat?

    private var attributes: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byWordWrapping
        return [.font: NSFont.systemFont(ofSize: 13, weight: .medium),
                .foregroundColor: NSColor(white: 0.12, alpha: 1),
                .paragraphStyle: paragraph]
    }

    private var textSize: NSSize {
        let rect = (text as NSString).boundingRect(
            with: NSSize(width: Self.maxTextWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes)
        return NSSize(width: ceil(rect.width), height: ceil(rect.height))
    }

    var fittingBubbleSize: NSSize {
        let t = textSize
        return NSSize(width: t.width + Self.padding.width * 2 + Self.margin * 2,
                      height: t.height + Self.padding.height * 2 + Self.tailHeight + Self.margin * 2)
    }

    func setTailX(_ x: CGFloat) {
        guard x != tailX else { return }
        tailX = x
        needsDisplay = true
        window?.invalidateShadow()
    }

    private var bodyRect: CGRect {
        CGRect(x: Self.margin, y: Self.margin + Self.tailHeight,
               width: bounds.width - Self.margin * 2,
               height: bounds.height - Self.margin * 2 - Self.tailHeight)
    }

    override func draw(_ dirtyRect: NSRect) {
        let body = bodyRect
        guard body.width > 0, body.height > 0 else { return }
        let r = min(Self.radius, body.height / 2)
        let halfTail = Self.tailWidth / 2
        let lower = body.minX + r + halfTail, upper = body.maxX - r - halfTail
        let baseX = lower <= upper ? min(max(tailX ?? body.midX, lower), upper) : body.midX
        // しっぽの先は、寄せきれなかった分だけ斜めにしてキャラの方へ向ける
        let tipX = min(max(tailX ?? baseX, body.minX + 2), body.maxX - 2)

        let path = NSBezierPath()
        path.move(to: CGPoint(x: baseX + halfTail, y: body.minY))
        path.line(to: CGPoint(x: body.maxX - r, y: body.minY))
        path.appendArc(withCenter: CGPoint(x: body.maxX - r, y: body.minY + r), radius: r, startAngle: 270, endAngle: 360)
        path.line(to: CGPoint(x: body.maxX, y: body.maxY - r))
        path.appendArc(withCenter: CGPoint(x: body.maxX - r, y: body.maxY - r), radius: r, startAngle: 0, endAngle: 90)
        path.line(to: CGPoint(x: body.minX + r, y: body.maxY))
        path.appendArc(withCenter: CGPoint(x: body.minX + r, y: body.maxY - r), radius: r, startAngle: 90, endAngle: 180)
        path.line(to: CGPoint(x: body.minX, y: body.minY + r))
        path.appendArc(withCenter: CGPoint(x: body.minX + r, y: body.minY + r), radius: r, startAngle: 180, endAngle: 270)
        path.line(to: CGPoint(x: baseX - halfTail, y: body.minY))
        path.line(to: CGPoint(x: tipX, y: Self.margin))
        path.close()
        path.lineJoinStyle = .round

        NSColor(white: 1, alpha: 0.97).setFill()
        path.fill()
        NSColor(white: 0, alpha: 0.28).setStroke()
        path.lineWidth = 1.5
        path.stroke()

        let t = textSize
        let textRect = CGRect(x: body.midX - t.width / 2, y: body.midY - t.height / 2, width: t.width, height: t.height)
        (text as NSString).draw(with: textRect, options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes)
    }
}
