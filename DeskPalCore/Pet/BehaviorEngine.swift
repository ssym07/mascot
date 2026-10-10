import CoreGraphics
import Foundation

/// アプリの既定値にキャラの上書きを重ねたもの。単位は pt/s と秒
public struct BehaviorParams: Equatable, Sendable {
    public var walkSpeed: Double = 60
    public var idleDuration: ClosedRange<Double> = 2...6
    public var walkDistance: ClosedRange<Double> = 100...400
    public var poseProbability: Double = 0.3
    /// ループするポーズに duration がないときに使う秒数
    public var defaultPoseDuration: ClosedRange<Double> = 3...6

    public init() {}

    public static let `default` = BehaviorParams()

    public func applying(_ overrides: BehaviorOverrides?) -> BehaviorParams {
        guard let overrides else { return self }
        var p = self
        if let v = overrides.walkSpeed { p.walkSpeed = v }
        if let v = overrides.idleDuration { p.idleDuration = v }
        if let v = overrides.walkDistance { p.walkDistance = v }
        if let v = overrides.poseProbability { p.poseProbability = v }
        return p
    }
}

/// 時間経過による状態遷移（DESIGN.md 6.2 / 6.3）。
/// マウスのイベント（dragged）と物理（fall の着地、walk の壁での反転）は PetController が直接状態を書き換える
public struct BehaviorEngine {
    public var params: BehaviorParams
    public var poses: [PoseSpec]

    public init(params: BehaviorParams, poses: [PoseSpec]) {
        self.params = params
        self.poses = poses
    }

    public func step<R: RandomSource>(_ state: PetState, dt: TimeInterval,
                                      animationFinished: Bool, rng: inout R) -> PetState {
        switch state {
        case .idle(let remaining):
            let left = remaining - dt
            return left > 0 ? .idle(remaining: left) : nextAfterIdle(rng: &rng)

        case .walk(let direction, let remainingDistance):
            let left = remainingDistance - CGFloat(params.walkSpeed * dt)
            return left > 0 ? .walk(direction: direction, remainingDistance: left) : makeIdle(rng: &rng)

        case .pose(let name, let remaining):
            if let remaining {
                let left = remaining - dt
                return left > 0 ? .pose(name: name, remaining: left) : makeIdle(rng: &rng)
            }
            return animationFinished ? makeIdle(rng: &rng) : state

        case .land:
            return animationFinished ? makeIdle(rng: &rng) : state

        case .dragged, .fall:
            return state
        }
    }

    public func makeIdle<R: RandomSource>(rng: inout R) -> PetState {
        .idle(remaining: rng.next(in: params.idleDuration))
    }

    /// 確率 poseProbability でポーズ（重み付き抽選）、それ以外は歩行（方向はランダム）
    func nextAfterIdle<R: RandomSource>(rng: inout R) -> PetState {
        if rng.chance(params.poseProbability), let pose = pickPose(rng: &rng) {
            let remaining = pose.loop ? rng.next(in: pose.duration ?? params.defaultPoseDuration) : nil
            return .pose(name: pose.name, remaining: remaining)
        }
        let direction: Direction = rng.chance(0.5) ? .left : .right
        return .walk(direction: direction, remainingDistance: CGFloat(rng.next(in: params.walkDistance)))
    }

    func pickPose<R: RandomSource>(rng: inout R) -> PoseSpec? {
        let weighted = poses.map { (pose: $0, weight: max(0, $0.weight ?? 1)) }.filter { $0.weight > 0 }
        let total = weighted.reduce(0) { $0 + $1.weight }
        guard total > 0 else { return nil }
        var r = rng.next(in: 0...total)
        for entry in weighted {
            if r < entry.weight { return entry.pose }
            r -= entry.weight
        }
        return weighted.last?.pose
    }
}
