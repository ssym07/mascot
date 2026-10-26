import CoreGraphics
import Foundation

/// 歩き方。run は character.json に run アニメーションがあるキャラだけが使う
public enum Gait: Equatable, Sendable {
    case walk
    case run
}

public enum TeleportPhase: Equatable, Sendable {
    case disappearing, appearing
}

/// 1体分の状態（DESIGN.md 6.1）
public enum PetState: Equatable, Sendable {
    case idle(remaining: TimeInterval)
    case walk(direction: Direction, remainingDistance: CGFloat, gait: Gait = .walk)
    case pose(name: String, remaining: TimeInterval?)   // nilなら1回再生して終わる
    case dragged(grabOffset: CGVector)
    case fall(velocity: CGVector)
    case land                                            // 着地アニメーション。なければ飛ばす
    case teleport(TeleportPhase)

    /// SpriteAtlas のキー
    public var animationKey: String {
        switch self {
        case .idle: return AnimationKey.idle
        case .walk(_, _, .walk): return AnimationKey.walk
        case .walk(_, _, .run): return AnimationKey.run
        case .pose(let name, _): return AnimationKey.pose(name)
        case .dragged: return AnimationKey.drag
        case .fall: return AnimationKey.fall
        case .land: return AnimationKey.land
        case .teleport(.disappearing): return AnimationKey.pose("teleport")
        case .teleport(.appearing): return AnimationKey.teleportIn
        }
    }

    /// 床の上にいる状態か
    public var isGrounded: Bool {
        switch self {
        case .idle, .walk, .pose, .land, .teleport: return true
        case .dragged, .fall: return false
        }
    }
}
