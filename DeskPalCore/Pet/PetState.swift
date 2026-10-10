import CoreGraphics
import Foundation

/// 1体分の状態（DESIGN.md 6.1）
public enum PetState: Equatable, Sendable {
    case idle(remaining: TimeInterval)
    case walk(direction: Direction, remainingDistance: CGFloat)
    case pose(name: String, remaining: TimeInterval?)   // nilなら1回再生して終わる
    case dragged(grabOffset: CGVector)
    case fall(velocity: CGVector)
    case land                                            // 着地アニメーション。なければ飛ばす

    /// SpriteAtlas のキー
    public var animationKey: String {
        switch self {
        case .idle: return AnimationKey.idle
        case .walk: return AnimationKey.walk
        case .pose(let name, _): return AnimationKey.pose(name)
        case .dragged: return AnimationKey.drag
        case .fall: return AnimationKey.fall
        case .land: return AnimationKey.land
        }
    }

    /// 床の上にいる状態か
    public var isGrounded: Bool {
        switch self {
        case .idle, .walk, .pose, .land: return true
        case .dragged, .fall: return false
        }
    }
}
