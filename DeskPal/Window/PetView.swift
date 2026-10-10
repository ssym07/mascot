import AppKit

@MainActor
protocol PetViewDelegate: AnyObject {
    func petViewMouseDown(at screenPoint: CGPoint)
    func petViewMouseDragged(to screenPoint: CGPoint)
    func petViewMouseUp(at screenPoint: CGPoint)
    func petViewContextMenu() -> NSMenu?
}

/// スプライトの表示とマウスイベントの受け取り（DESIGN.md 8.3 / 9.2）。
/// 左右反転を中心で行うため、ビュー自身の layer（anchorPoint が左下）ではなくサブレイヤーに描く
final class PetView: NSView {
    weak var delegate: PetViewDelegate?
    /// 当たり判定の矩形（ビュー座標）。この外での mouseDown は何もしない
    var hitRect: CGRect = .zero

    private let spriteLayer = CALayer()
    private var isTracking = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        spriteLayer.contentsGravity = .resizeAspect
        // 暗黙のアニメーションを止める
        spriteLayer.actions = ["contents": NSNull(), "transform": NSNull(),
                               "bounds": NSNull(), "position": NSNull()]
        layer?.addSublayer(spriteLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        spriteLayer.bounds = bounds
        spriteLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }

    /// ドット絵のキャラは拡大しても補間しない
    func setPixelArt(_ isPixelArt: Bool) {
        spriteLayer.magnificationFilter = isPixelArt ? .nearest : .linear
        spriteLayer.minificationFilter = isPixelArt ? .nearest : .linear
    }

    func display(_ image: CGImage, mirrored: Bool, scale: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        spriteLayer.contents = image
        spriteLayer.contentsScale = scale
        spriteLayer.setAffineTransform(mirrored ? CGAffineTransform(scaleX: -1, y: 1) : .identity)
        CATransaction.commit()
    }

    // MARK: - マウス

    /// ほかのアプリがアクティブなときでも1回のクリックで掴めるようにする
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard hitRect.contains(point) else { return }
        isTracking = true
        delegate?.petViewMouseDown(at: NSEvent.mouseLocation)
    }

    override func mouseDragged(with event: NSEvent) {
        guard isTracking else { return }
        delegate?.petViewMouseDragged(to: NSEvent.mouseLocation)
    }

    override func mouseUp(with event: NSEvent) {
        guard isTracking else { return }
        isTracking = false
        delegate?.petViewMouseUp(at: NSEvent.mouseLocation)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        delegate?.petViewContextMenu()
    }
}
