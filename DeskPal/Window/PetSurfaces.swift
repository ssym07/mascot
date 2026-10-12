import AppKit

/// キャラを表示するウィンドウの組。ディスプレイごとに1枚持ち、キャラのうちその画面に入っている部分だけを表示する。
/// 1枚のウィンドウが画面をまたぐと、「ディスプレイごとに個別の操作スペース」が有効なときに片方の画面にしか出ず、
/// 境目でちらつくため（DESIGN.md 5.1）
@MainActor
final class PetSurfaces {
    weak var delegate: PetViewDelegate? {
        didSet { surfaces.forEach { $0.view.delegate = delegate } }
    }

    private var surfaces: [(window: PetWindow, view: PetView)] = []
    private var screenFrames: [CGRect] = []
    private var isPixelArt = false
    private var alpha: CGFloat = 1

    /// 接続中のディスプレイの frame（スクリーン座標）。数が変わったらウィンドウを足したり減らしたりする
    func setScreens(_ frames: [CGRect]) {
        screenFrames = frames
        while surfaces.count < frames.count {
            let window = PetWindow(contentSize: NSSize(width: 1, height: 1))
            let view = PetView(frame: NSRect(x: 0, y: 0, width: 1, height: 1))
            view.autoresizingMask = [.width, .height]
            view.setPixelArt(isPixelArt)
            view.delegate = delegate
            window.contentView = view
            window.alphaValue = alpha
            surfaces.append((window, view))
        }
        while surfaces.count > frames.count {
            surfaces.removeLast().window.orderOut(nil)
        }
    }

    func setPixelArt(_ isPixelArt: Bool) {
        self.isPixelArt = isPixelArt
        surfaces.forEach { $0.view.setPixelArt(isPixelArt) }
    }

    func setAlpha(_ alpha: CGFloat) {
        guard alpha != self.alpha else { return }
        self.alpha = alpha
        surfaces.forEach { $0.window.alphaValue = alpha }
    }

    /// spriteFrame はスプライト全体の矩形（スクリーン座標）、hitRect はスプライトの左下を原点にした当たり判定
    func show(_ image: CGImage, mirrored: Bool, spriteFrame: CGRect, hitRect: CGRect) {
        for (index, surface) in surfaces.enumerated() {
            let part = spriteFrame.intersection(screenFrames[index])
            guard !part.isNull, part.width >= 1, part.height >= 1 else {
                hide(surface)
                continue
            }
            if surface.window.frame != part {
                surface.window.setFrame(part, display: false)
            }
            let offset = CGVector(dx: spriteFrame.minX - part.minX, dy: spriteFrame.minY - part.minY)
            surface.view.display(image, mirrored: mirrored, scale: surface.window.backingScaleFactor,
                                 spriteFrame: CGRect(origin: CGPoint(x: offset.dx, y: offset.dy),
                                                     size: spriteFrame.size))
            surface.view.hitRect = hitRect.offsetBy(dx: offset.dx, dy: offset.dy)
            if !surface.window.isVisible {
                surface.window.orderFrontRegardless()
            }
        }
    }

    func close() {
        surfaces.forEach { $0.window.orderOut(nil) }
    }

    /// ドラッグ中のウィンドウは閉じると以降のマウスのイベントが届かないので、中身だけ消しておく
    private func hide(_ surface: (window: PetWindow, view: PetView)) {
        if surface.view.isTracking {
            surface.view.clear()
        } else if surface.window.isVisible {
            surface.window.orderOut(nil)
        }
    }
}
