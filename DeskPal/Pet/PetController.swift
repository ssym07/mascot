import AppKit
import DeskPalCore

/// 1体分のまとめ役。tick 処理、状態、位置を持つ。
/// 位置は「足元の位置 foot」を正とし、ウィンドウの原点はそこから計算する（DESIGN.md 5章）
@MainActor
final class PetController {
    private(set) var character: LoadedCharacter
    private(set) var state: PetState = .fall(velocity: .zero)
    var contextMenuProvider: (() -> NSMenu?)?

    private let window: PetWindow
    private let view: PetView
    private var geometry: SpriteGeometry
    private var engine: BehaviorEngine
    private let physics = Physics()
    private var rng = SystemRandomSource()
    private var animator = SpriteAnimator(key: "")
    private var animationFinished = false
    private var velocityTracker = VelocityTracker()
    private var hoverFade = HoverFade()

    private var foot: CGPoint = .zero
    private var facing: Facing = .right
    private var bounds = WorldBounds(platforms: [], minX: 0, maxX: 0, maxFootY: 0)

    init(character: LoadedCharacter) {
        self.character = character
        let screen = Self.screen
        geometry = SpriteGeometry(manifest: character.manifest, backingScale: Double(screen?.backingScaleFactor ?? 2))
        engine = Self.makeEngine(for: character)
        facing = character.manifest.facing ?? .right
        window = PetWindow(contentSize: geometry.windowSize)
        view = PetView(frame: NSRect(origin: .zero, size: geometry.windowSize))
        view.setPixelArt(character.manifest.pixelArt ?? false)
        window.contentView = view
        view.delegate = self
        recomputeBounds()
    }

    /// 画面下端の中央付近の空中から fall で登場する
    func spawn() {
        foot = CGPoint(x: (bounds.minX + bounds.maxX) / 2,
                       y: min(bounds.lowestFloorY + 300, bounds.maxFootY))
        state = .fall(velocity: .zero)
        render(dt: 0)
        window.orderFrontRegardless()
    }

    func close() {
        window.orderOut(nil)
    }

    // MARK: - tick

    func tick(dt rawDT: TimeInterval) {
        let dt = Physics.clampDeltaTime(rawDT)

        switch state {
        case .walk(let direction, let remaining, let gait):
            let result = physics.walk(footX: foot.x, direction: direction, speed: engine.speed(for: gait),
                                      dt: dt, bounds: bounds, halfWidth: geometry.halfWidth)
            foot.x = result.x
            if result.direction != direction {
                state = .walk(direction: result.direction, remainingDistance: remaining, gait: gait)
            }
        case .fall(let velocity):
            let result = physics.fall(foot: foot, velocity: velocity, dt: dt,
                                      bounds: bounds, halfWidth: geometry.halfWidth)
            foot = result.foot
            if result.landed {
                state = hasAnimation(AnimationKey.land) ? .land : engine.makeIdle(rng: &rng)
            } else {
                state = .fall(velocity: result.velocity)
            }
        default:
            break
        }

        // animationFinished は直前に描画したアニメーションのもの。状態が変わっていたら使わない
        let finished = animationFinished && animator.key == state.animationKey
        state = engine.step(state, dt: dt, animationFinished: finished, rng: &rng)
        if case .walk(let direction, _, _) = state { facing = direction }

        render(dt: dt)
        updateHoverFade(dt: dt)
    }

    /// カーソルが近づいたら半透明にする。一時停止中も PetManager から呼ばれる
    func updateHoverFade(dt: TimeInterval) {
        let hitRect = view.hitRect.offsetBy(dx: window.frame.minX, dy: window.frame.minY)
        var isDragging = false
        if case .dragged = state { isDragging = true }
        let alpha = hoverFade.update(cursor: NSEvent.mouseLocation, hitRect: hitRect,
                                     isDragging: isDragging, dt: Physics.clampDeltaTime(dt))
        if window.alphaValue != alpha {
            window.alphaValue = alpha
        }
    }

    // MARK: - キャラの差し替え（DESIGN.md 4.3）

    /// 足元の位置を基準にして入れ替えるので、サイズが違うキャラでも埋まったり浮いたりしない
    func swapCharacter(_ newCharacter: LoadedCharacter) {
        character = newCharacter
        engine = Self.makeEngine(for: newCharacter)
        geometry = SpriteGeometry(manifest: newCharacter.manifest, backingScale: Double(window.backingScaleFactor))
        view.setPixelArt(newCharacter.manifest.pixelArt ?? false)
        window.setContentSize(geometry.windowSize)
        recomputeBounds()
        animator = SpriteAnimator(key: "")
        state = .fall(velocity: .zero)
        render(dt: 0)
    }

    // MARK: - 一時停止・画面の変化

    func showPausedFrame() {
        animator = SpriteAnimator(key: AnimationKey.idle)
        guard let image = character.atlas.frames(for: AnimationKey.idle).first else { return }
        view.display(image, mirrored: geometry.isMirrored(facing: facing), scale: window.backingScaleFactor)
    }

    /// Dockの位置や解像度が変わったら境界を計算し直し、範囲外なら fall で床まで戻す
    func screenParametersChanged() {
        geometry.backingScale = Self.screen.map { Double($0.backingScaleFactor) } ?? geometry.backingScale
        window.setContentSize(geometry.windowSize)
        recomputeBounds()

        foot.x = foot.x.clamped(to: bounds.footXRange(halfWidth: geometry.halfWidth))
        foot.y = min(foot.y, bounds.maxFootY)
        if case .dragged = state {
            // ドラッグ中はそのまま
        } else if foot.y < bounds.lowestFloorY {
            foot.y = bounds.lowestFloorY
        } else if foot.y > bounds.lowestFloorY + 0.5, state.isGrounded {
            state = .fall(velocity: .zero)
        }
        updateWindowPosition()
    }

    // MARK: - 描画

    private func render(dt: TimeInterval) {
        let key = hasAnimation(state.animationKey) ? state.animationKey : AnimationKey.idle
        animator.setKey(key)
        let frames = character.atlas.frames(for: key)
        guard let spec = character.atlas.specs[key], !frames.isEmpty else { return }
        let frame = animator.update(dt: dt, spec: spec, frameCount: frames.count)
        animationFinished = frame.finished
        view.display(frames[frame.frameIndex], mirrored: geometry.isMirrored(facing: facing),
                     scale: window.backingScaleFactor)
        view.hitRect = geometry.hitRect(facing: facing)
        updateWindowPosition()
    }

    private func updateWindowPosition() {
        let origin = geometry.windowOrigin(foot: foot, facing: facing)
        if window.frame.origin != origin {
            window.setFrameOrigin(origin)
        }
    }

    // MARK: - ヘルパー

    private func hasAnimation(_ key: String) -> Bool {
        !character.atlas.frames(for: key).isEmpty
    }

    private func recomputeBounds() {
        guard let frame = Self.screen?.visibleFrame else { return }
        bounds = WorldBounds(
            platforms: [Platform(minX: frame.minX, maxX: frame.maxX, y: frame.minY)],
            minX: frame.minX,
            maxX: frame.maxX,
            maxFootY: frame.maxY - geometry.windowSize.height)
    }

    /// MVPではメインディスプレイ（メニューバーのある画面）だけを使う
    private static var screen: NSScreen? { NSScreen.screens.first }

    private static func makeEngine(for character: LoadedCharacter) -> BehaviorEngine {
        BehaviorEngine(params: BehaviorParams.default.applying(character.manifest.behavior),
                       poses: character.manifest.poses ?? [],
                       canRun: !character.atlas.frames(for: AnimationKey.run).isEmpty)
    }
}

// MARK: - マウス入力（DESIGN.md 9.2）

extension PetController: PetViewDelegate {
    func petViewMouseDown(at screenPoint: CGPoint) {
        state = .dragged(grabOffset: CGVector(dx: screenPoint.x - foot.x, dy: screenPoint.y - foot.y))
        velocityTracker.reset()
        velocityTracker.add(screenPoint, at: ProcessInfo.processInfo.systemUptime)
        render(dt: 0)
    }

    func petViewMouseDragged(to screenPoint: CGPoint) {
        guard case .dragged(let offset) = state else { return }
        foot = CGPoint(x: screenPoint.x - offset.dx, y: screenPoint.y - offset.dy)
        foot.x = foot.x.clamped(to: bounds.footXRange(halfWidth: geometry.halfWidth))
        foot.y = foot.y.clamped(to: bounds.lowestFloorY...max(bounds.lowestFloorY, bounds.maxFootY))
        velocityTracker.add(screenPoint, at: ProcessInfo.processInfo.systemUptime)
        updateWindowPosition()
    }

    /// 放したときの勢いで投げる
    func petViewMouseUp(at screenPoint: CGPoint) {
        guard case .dragged = state else { return }
        let v = velocityTracker.velocity(at: ProcessInfo.processInfo.systemUptime)
        let scale = physics.params.throwVelocityScale
        state = .fall(velocity: CGVector(dx: v.dx * scale, dy: v.dy * scale))
        if abs(v.dx) > 1 { facing = v.dx > 0 ? .right : .left }
    }

    func petViewContextMenu() -> NSMenu? {
        contextMenuProvider?()
    }
}

private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
