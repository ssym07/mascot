import AppKit
import DeskPalCore

/// 1体分のまとめ役。tick 処理、状態、位置を持つ。
/// 位置は「足元の位置 foot」を正とし、ウィンドウの原点はそこから計算する（DESIGN.md 5章）
@MainActor
final class PetController {
    private(set) var character: LoadedCharacter
    private(set) var state: PetState = .fall(velocity: .zero)
    var contextMenuProvider: (() -> NSMenu?)?

    private let surfaces = PetSurfaces()
    /// 今表示しているフレーム。位置だけ変わったときに描き直すために持っておく
    private var currentImage: CGImage?
    private var geometry: SpriteGeometry
    private var engine: BehaviorEngine
    private let physics = Physics()
    private var rng = SystemRandomSource()
    private var animator = SpriteAnimator(key: "")
    private var animationFinished = false
    private var velocityTracker = VelocityTracker()
    private var hoverFade = HoverFade()
    private var teleportDestination: CGPoint?
    private let bubble = SpeechBubble()
    private var speech: SpeechEngine
    /// メニューの「おしゃべり」。オフなら吹き出しを出さない
    var isSpeechEnabled = true {
        didSet { if !isSpeechEnabled { bubble.hide() } }
    }
    /// ドラッグの開始位置と、動かしたか（動かさずに放したらクリックとみなす）
    private var dragStart: CGPoint?
    private var didDragMove = false

    private var foot: CGPoint = .zero
    private var facing: Facing = .right
    private var bounds = WorldBounds(platforms: [], minX: 0, maxX: 0, maxFootY: 0)
    /// 接続中のディスプレイと、キャラが今いる画面の番号
    private var screens: [ScreenArea] = PetController.currentScreens()
    private var screenIndex = 0

    init(character: LoadedCharacter) {
        self.character = character
        geometry = SpriteGeometry(manifest: character.manifest,
                                  backingScale: Double(Self.currentScreens().first?.backingScale ?? 2))
        engine = Self.makeEngine(for: character)
        speech = SpeechEngine(lines: character.speech)
        facing = character.manifest.facing ?? .right
        surfaces.setScreens(screens.map(\.frame))
        surfaces.setPixelArt(character.manifest.pixelArt ?? false)
        surfaces.delegate = self
        recomputeBounds()
    }

    /// メインディスプレイの下端の中央付近の空中から fall で登場する
    func spawn() {
        setScreen(0)
        let main = screens.first?.visibleFrame ?? .zero
        foot = CGPoint(x: main.midX, y: min(main.minY + 300, bounds.maxFootY))
        state = .fall(velocity: .zero)
        render(dt: 0)
        say(.hello)
    }

    func close() {
        surfaces.close()
        bubble.hide()
    }

    // MARK: - tick

    func tick(dt rawDT: TimeInterval) {
        let dt = Physics.clampDeltaTime(rawDT)
        speech.advance(dt: dt)

        switch state {
        case .walk(let direction, let remaining, let gait):
            let result = physics.walk(footX: foot.x, direction: direction, speed: engine.speed(for: gait),
                                      dt: dt, bounds: bounds, halfWidth: geometry.halfWidth)
            // 隣の画面との境目では、床の高さに応じて降りる・跳んで上る・折り返す
            switch physics.footing(atX: result.x, footY: foot.y, bounds: bounds) {
            case .ground:
                foot.x = result.x
                if result.direction != direction {
                    state = .walk(direction: result.direction, remainingDistance: remaining, gait: gait)
                }
            case .ledge:
                foot.x = result.x
                state = .fall(velocity: .zero)
            case .step(let height):
                state = .fall(velocity: physics.stepJumpVelocity(height: height, direction: result.direction))
            case .wall:
                state = .walk(direction: result.direction.flipped, remainingDistance: remaining, gait: gait)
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
        followScreen(at: foot)

        // animationFinished は直前に描画したアニメーションのもの。状態が変わっていたら使わない
        let finished = animationFinished && animator.key == state.animationKey
        let previous = state
        state = engine.step(state, dt: dt, animationFinished: finished, rng: &rng)
        if state == .teleport(.disappearing), previous != state {
            teleportDestination = screens.indices.contains(screenIndex)
                ? TeleportDestination.pick(from: foot, visibleFrame: screens[screenIndex].visibleFrame,
                                           geometry: geometry, facing: facing, rng: &rng) : nil
            if teleportDestination == nil { state = engine.makeIdle(rng: &rng) }
        }
        if previous == .teleport(.disappearing), state == .teleport(.appearing) {
            // 消失の末尾と出現の先頭は透明。移動中の狐を描画しない。
            if let destination = teleportDestination { foot = destination }
            teleportDestination = nil
        }
        if case .walk(let direction, _, _) = state { facing = direction }
        if state != previous { speakOnTransition(from: previous) }

        render(dt: dt)
        updateHoverFade(dt: dt)
    }

    /// カーソルが近づいたら半透明にする。一時停止中も PetManager から呼ばれる
    func updateHoverFade(dt: TimeInterval) {
        let origin = geometry.windowOrigin(foot: foot, facing: facing)
        let hitRect = geometry.hitRect(facing: facing).offsetBy(dx: origin.x, dy: origin.y)
        var isDragging = false
        if case .dragged = state { isDragging = true }
        let alpha = hoverFade.update(cursor: NSEvent.mouseLocation, hitRect: hitRect,
                                     isDragging: isDragging, dt: Physics.clampDeltaTime(dt))
        surfaces.setAlpha(alpha)
        bubble.update(dt: Physics.clampDeltaTime(dt), hoverAlpha: alpha)
    }

    // MARK: - 吹き出し

    /// 待機に入ったら独り言、ポーズを取り始めたらポーズの台詞
    private func speakOnTransition(from previous: PetState) {
        switch state {
        case .idle:
            if case .idle = previous { return }
            say(.idle)
        case .pose(let name, _):
            say(.pose(name))
        case .teleport(.disappearing):
            say(.pose("teleport"))
        default:
            break
        }
    }

    private func say(_ event: SpeechEvent) {
        guard isSpeechEnabled else { return }
        let hour = Calendar.current.component(.hour, from: Date())
        guard let text = speech.line(for: event, hour: hour, rng: &rng) else { return }
        updateBubblePosition()
        bubble.say(text, duration: SpeechEngine.displayDuration(for: text))
    }

    /// しっぽの先を当たり判定の上端の中央（頭の上）に合わせる
    private func updateBubblePosition() {
        let origin = geometry.windowOrigin(foot: foot, facing: facing)
        let hit = geometry.hitRect(facing: facing).offsetBy(dx: origin.x, dy: origin.y)
        let anchor = CGPoint(x: hit.midX, y: hit.maxY - 4)
        let clampRect = screens.indices.contains(screenIndex) ? screens[screenIndex].visibleFrame : .zero
        bubble.move(anchor: anchor, within: clampRect)
    }

    // MARK: - キャラの差し替え（DESIGN.md 4.3）

    /// 足元の位置を基準にして入れ替えるので、サイズが違うキャラでも埋まったり浮いたりしない
    func swapCharacter(_ newCharacter: LoadedCharacter) {
        teleportDestination = nil
        character = newCharacter
        engine = Self.makeEngine(for: newCharacter)
        speech = SpeechEngine(lines: newCharacter.speech)
        bubble.hide()
        geometry = SpriteGeometry(manifest: newCharacter.manifest, backingScale: geometry.backingScale)
        surfaces.setPixelArt(newCharacter.manifest.pixelArt ?? false)
        recomputeBounds()
        animator = SpriteAnimator(key: "")
        state = .fall(velocity: .zero)
        render(dt: 0)
        say(.hello)
    }

    // MARK: - 一時停止・画面の変化

    func showPausedFrame() {
        cancelTeleport()
        bubble.hide()
        animator = SpriteAnimator(key: AnimationKey.idle)
        guard let image = character.atlas.frames(for: AnimationKey.idle).first else { return }
        currentImage = image
        updateWindowPosition()
    }

    /// ディスプレイの抜き差しや、Dockの位置・解像度が変わったら境界を計算し直し、範囲外なら fall で床まで戻す
    func screenParametersChanged() {
        cancelTeleport()
        screens = Self.currentScreens()
        surfaces.setScreens(screens.map(\.frame))
        // キャラの大きさはメインディスプレイの倍率で決め、どの画面にいても変えない
        geometry.backingScale = screens.first.map { Double($0.backingScale) } ?? geometry.backingScale
        // 今いた画面が外されたら、メインディスプレイに移す
        setScreen(ScreenLayout.screenIndex(containing: foot, in: screens, current: nil) ?? 0)

        foot.x = foot.x.clamped(to: bounds.footXRange(halfWidth: geometry.halfWidth))
        foot.y = min(foot.y, bounds.maxFootY)
        let floorY = bounds.floorY(atX: foot.x) ?? bounds.lowestFloorY
        if case .dragged = state {
            // ドラッグ中はそのまま
        } else if foot.y < floorY {
            foot.y = floorY
        } else if foot.y > floorY + 0.5, state.isGrounded {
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
        currentImage = frames[frame.frameIndex]
        updateWindowPosition()
    }

    private func updateWindowPosition() {
        guard let currentImage else { return }
        let origin = geometry.windowOrigin(foot: foot, facing: facing)
        surfaces.show(currentImage, mirrored: geometry.isMirrored(facing: facing),
                      spriteFrame: CGRect(origin: origin, size: geometry.windowSize),
                      hitRect: geometry.hitRect(facing: facing))
        if bubble.isVisible { updateBubblePosition() }
    }

    // MARK: - ヘルパー

    private func cancelTeleport() {
        teleportDestination = nil
        if case .teleport = state {
            state = engine.makeIdle(rng: &rng)
            animator = SpriteAnimator(key: "")
            render(dt: 0)
        }
    }

    private func hasAnimation(_ key: String) -> Bool {
        !character.atlas.frames(for: key).isEmpty
    }

    private func recomputeBounds() {
        guard screens.indices.contains(screenIndex) else { return }
        bounds = ScreenLayout.bounds(current: screenIndex, in: screens, characterHeight: geometry.windowSize.height)
    }

    /// point が別の画面に入っていたら、その画面を基準に境界を組み直す
    private func followScreen(at point: CGPoint) {
        if let index = ScreenLayout.screenIndex(containing: point, in: screens, current: screenIndex),
           index != screenIndex {
            setScreen(index)
        }
    }

    private func setScreen(_ index: Int) {
        guard screens.indices.contains(index) else { return }
        screenIndex = index
        recomputeBounds()
    }

    /// 先頭がメインディスプレイ（メニューバーのある画面）
    private static func currentScreens() -> [ScreenArea] {
        NSScreen.screens.map {
            ScreenArea(frame: $0.frame, visibleFrame: $0.visibleFrame, backingScale: $0.backingScaleFactor)
        }
    }

    private static func makeEngine(for character: LoadedCharacter) -> BehaviorEngine {
        BehaviorEngine(params: BehaviorParams.default.applying(character.manifest.behavior),
                       poses: (character.manifest.poses ?? []).filter {
                           $0.name != "teleport" || (!$0.loop &&
                               character.atlas.specs[AnimationKey.teleportIn]?.loop == false &&
                               !character.atlas.frames(for: AnimationKey.teleportIn).isEmpty)
                       },
                       canRun: !character.atlas.frames(for: AnimationKey.run).isEmpty)
    }
}

// MARK: - マウス入力（DESIGN.md 9.2）

extension PetController: PetViewDelegate {
    func petViewMouseDown(at screenPoint: CGPoint) {
        teleportDestination = nil
        state = .dragged(grabOffset: CGVector(dx: screenPoint.x - foot.x, dy: screenPoint.y - foot.y))
        velocityTracker.reset()
        velocityTracker.add(screenPoint, at: ProcessInfo.processInfo.systemUptime)
        dragStart = screenPoint
        didDragMove = false
        render(dt: 0)
    }

    func petViewMouseDragged(to screenPoint: CGPoint) {
        guard case .dragged(let offset) = state else { return }
        if !didDragMove, let start = dragStart, hypot(screenPoint.x - start.x, screenPoint.y - start.y) > 6 {
            didDragMove = true
            say(.grab)
        }
        // カーソルのある画面へ運べるようにする
        followScreen(at: screenPoint)
        foot = CGPoint(x: screenPoint.x - offset.dx, y: screenPoint.y - offset.dy)
        foot.x = foot.x.clamped(to: bounds.footXRange(halfWidth: geometry.halfWidth))
        let floorY = bounds.floorY(atX: foot.x) ?? bounds.lowestFloorY
        foot.y = foot.y.clamped(to: floorY...max(floorY, bounds.maxFootY))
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
        if !didDragMove {
            say(.poke)
        } else if hypot(v.dx, v.dy) > 900 {
            say(.toss)
        }
        dragStart = nil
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
