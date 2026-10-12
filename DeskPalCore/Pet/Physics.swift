import CoreGraphics
import Foundation

public struct PhysicsParams: Equatable, Sendable {
    public var gravity: CGFloat = 1800             // pt/s²
    public var maxFallSpeed: CGFloat = 2400        // pt/s
    public var throwVelocityScale: CGFloat = 1.0   // 放した瞬間の速度にかける倍率
    public var bounceDamping: CGFloat = 0.0        // 床で跳ね返るときの係数（MVPでは跳ねない）
    public var airFriction: CGFloat = 0.98         // 1秒あたりに水平方向の速度に残す割合
    public var stepJumpClearance: CGFloat = 24     // 段差を跳んで上るとき、上の床よりどれだけ高く跳ぶか
    public var stepJumpSpeed: CGFloat = 160        // 段差を跳んで上るときの横の速さ（pt/s）

    public init() {}
}

/// 足場。各ディスプレイの下端（v0.3でウィンドウの上を歩くときに増やす）
public struct Platform: Equatable, Sendable {
    public var minX: CGFloat
    public var maxX: CGFloat
    public var y: CGFloat
    public init(minX: CGFloat, maxX: CGFloat, y: CGFloat) { self.minX = minX; self.maxX = maxX; self.y = y }
}

/// 足元の位置が動ける範囲（pt、スクリーン座標）
public struct WorldBounds: Equatable, Sendable {
    public var platforms: [Platform]
    public var minX: CGFloat
    public var maxX: CGFloat
    /// 足元の y の上限（天井 − キャラの高さ）
    public var maxFootY: CGFloat

    public init(platforms: [Platform], minX: CGFloat, maxX: CGFloat, maxFootY: CGFloat) {
        self.platforms = platforms
        self.minX = minX
        self.maxX = maxX
        self.maxFootY = maxFootY
    }

    public var lowestFloorY: CGFloat { platforms.map(\.y).min() ?? 0 }

    /// x の真下にある足場のうち一番高いものの y。足場がなければ nil
    public func floorY(atX x: CGFloat) -> CGFloat? {
        platforms.filter { x >= $0.minX && x <= $0.maxX }.map(\.y).max()
    }

    /// 足元の x の範囲（キャラの幅の半分だけ内側）
    public func footXRange(halfWidth: CGFloat) -> ClosedRange<CGFloat> {
        let lo = minX + halfWidth
        let hi = maxX - halfWidth
        return lo <= hi ? lo...hi : (minX + maxX) / 2...(minX + maxX) / 2
    }
}

/// 重力・床と壁との衝突（DESIGN.md 7章）。AppKitに依存しない
public struct Physics {
    /// これより大きい dt は切り詰める（スリープ復帰時のすり抜けや瞬間移動を防ぐ）
    public static let maxDeltaTime: TimeInterval = 0.1

    public var params: PhysicsParams

    public init(params: PhysicsParams = PhysicsParams()) { self.params = params }

    public static func clampDeltaTime(_ dt: TimeInterval) -> TimeInterval {
        min(max(dt, 0), maxDeltaTime)
    }

    public struct FallResult: Equatable {
        public var foot: CGPoint
        public var velocity: CGVector
        public var landed: Bool
    }

    public func fall(foot: CGPoint, velocity: CGVector, dt: TimeInterval,
                     bounds: WorldBounds, halfWidth: CGFloat) -> FallResult {
        let t = CGFloat(dt)
        var v = velocity
        v.dy = max(v.dy - params.gravity * t, -params.maxFallSpeed)
        v.dx *= pow(params.airFriction, t)

        var p = CGPoint(x: foot.x + v.dx * t, y: foot.y + v.dy * t)

        let xRange = bounds.footXRange(halfWidth: halfWidth)
        if p.x < xRange.lowerBound { p.x = xRange.lowerBound; v.dx = 0 }
        if p.x > xRange.upperBound { p.x = xRange.upperBound; v.dx = 0 }
        if p.y > bounds.maxFootY { p.y = bounds.maxFootY; v.dy = min(v.dy, 0) }
        // 段差の側面にぶつかったら横には進まない。跳んで上り切ったら進めるように速度は残す
        if let floorY = bounds.floorY(atX: p.x), p.y < floorY - 0.5, foot.y < floorY - 0.5 {
            p.x = foot.x
        }

        if v.dy <= 0, let floorY = landingY(fromY: foot.y, toY: p.y, x: p.x, bounds: bounds) {
            p.y = floorY
            let bounce = -v.dy * params.bounceDamping
            if bounce > 50 {
                v.dy = bounce
            } else {
                return FallResult(foot: p, velocity: .zero, landed: true)
            }
        }
        // 足場のない所に落ちても、一番低い床より下には行かない
        if p.y < bounds.lowestFloorY {
            p.y = bounds.lowestFloorY
            return FallResult(foot: p, velocity: .zero, landed: true)
        }
        return FallResult(foot: p, velocity: v, landed: false)
    }

    /// 歩行。壁に当たったら向きを反転する
    public func walk(footX: CGFloat, direction: Direction, speed: Double, dt: TimeInterval,
                     bounds: WorldBounds, halfWidth: CGFloat) -> (x: CGFloat, direction: Direction) {
        let xRange = bounds.footXRange(halfWidth: halfWidth)
        let x = footX + direction.sign * CGFloat(speed * dt)
        if x <= xRange.lowerBound { return (xRange.lowerBound, .right) }
        if x >= xRange.upperBound { return (xRange.upperBound, .left) }
        return (x, direction)
    }

    /// 歩いた先の足元の様子
    public enum Footing: Equatable {
        case ground
        /// 足場が途切れているか、下に段差がある（落ちる）
        case ledge
        /// 上に跳んで上れる段差がある
        case step(height: CGFloat)
        /// 上れない高さの段差（折り返す）
        case wall
    }

    public func footing(atX x: CGFloat, footY: CGFloat, bounds: WorldBounds) -> Footing {
        let epsilon: CGFloat = 0.5
        guard let floorY = bounds.floorY(atX: x), floorY >= footY - epsilon else { return .ledge }
        guard floorY > footY + epsilon else { return .ground }
        let height = floorY - footY
        return height <= ScreenLayout.maxStepUp ? .step(height: height) : .wall
    }

    /// 高さ height の段差を跳んで上るときの初速
    public func stepJumpVelocity(height: CGFloat, direction: Direction) -> CGVector {
        CGVector(dx: direction.sign * params.stepJumpSpeed,
                 dy: sqrt(2 * params.gravity * (height + params.stepJumpClearance)))
    }

    /// fromY から toY へ下に動く間に横切った足場のうち、一番高いものの y
    func landingY(fromY: CGFloat, toY: CGFloat, x: CGFloat, bounds: WorldBounds) -> CGFloat? {
        let epsilon: CGFloat = 0.5
        return bounds.platforms
            .filter { x >= $0.minX && x <= $0.maxX && fromY >= $0.y - epsilon && toY <= $0.y }
            .map(\.y)
            .max()
    }
}

/// ドラッグ中のマウス位置の履歴から、放した瞬間の速度を求める（直近100ms）
public struct VelocityTracker {
    public var window: TimeInterval
    private var samples: [(time: TimeInterval, point: CGPoint)] = []

    public init(window: TimeInterval = 0.1) { self.window = window }

    public mutating func reset() { samples.removeAll() }

    public mutating func add(_ point: CGPoint, at time: TimeInterval) {
        samples.append((time: time, point: point))
        samples.removeAll { time - $0.time > window }
    }

    /// now 時点の速度。直近 window 秒にサンプルが2つ以上なければゼロ（止めてから放した場合）
    public func velocity(at now: TimeInterval) -> CGVector {
        let recent = samples.filter { now - $0.time <= window }
        guard let first = recent.first, let last = recent.last, last.time > first.time else { return .zero }
        let dt = CGFloat(last.time - first.time)
        return CGVector(dx: (last.point.x - first.point.x) / dt, dy: (last.point.y - first.point.y) / dt)
    }
}
