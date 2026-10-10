import Foundation

/// 状態と経過時間から表示するフレームを決める（DESIGN.md 8.2）
public struct SpriteAnimator: Equatable, Sendable {
    public private(set) var key: String
    public private(set) var elapsed: TimeInterval = 0

    public init(key: String) { self.key = key }

    /// キーが変わったときだけ elapsed を0に戻す（walk → walk の方向反転では戻さない）
    public mutating func setKey(_ newKey: String) {
        guard newKey != key else { return }
        key = newKey
        elapsed = 0
    }

    public mutating func update(dt: TimeInterval, spec: AnimationSpec, frameCount: Int)
        -> (frameIndex: Int, finished: Bool) {
        elapsed += dt
        return frame(spec: spec, frameCount: frameCount)
    }

    public func frame(spec: AnimationSpec, frameCount: Int) -> (frameIndex: Int, finished: Bool) {
        guard frameCount > 0, spec.fps > 0 else { return (0, true) }
        let raw = Int(elapsed * spec.fps)
        if spec.loop { return (raw % frameCount, false) }
        return raw >= frameCount ? (frameCount - 1, true) : (raw, false)
    }
}
