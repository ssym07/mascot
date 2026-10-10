import CoreGraphics
import Foundation

/// カーソルが近づいたらキャラを半透明にする（後ろのウィンドウの文字を読めるようにするため）。
/// 掴んでいる間は不透明に戻す。半透明でもマウスのイベントは受け取るので、そのまま掴める
public struct HoverFade: Equatable, Sendable {
    /// 近づいたときの不透明度
    public var fadedAlpha: CGFloat = 0.3
    /// 当たり判定の矩形からこれだけ離れていても「近い」とみなす（pt）
    public var margin: CGFloat = 16
    /// 不透明 ↔ 半透明 の切り替えにかける秒数
    public var duration: TimeInterval = 0.15

    public private(set) var alpha: CGFloat = 1

    public init() {}

    public func targetAlpha(cursor: CGPoint, hitRect: CGRect, isDragging: Bool) -> CGFloat {
        if isDragging { return 1 }
        return hitRect.insetBy(dx: -margin, dy: -margin).contains(cursor) ? fadedAlpha : 1
    }

    /// dt 秒だけ目標の不透明度に近づけ、新しい不透明度を返す
    public mutating func update(cursor: CGPoint, hitRect: CGRect, isDragging: Bool, dt: TimeInterval) -> CGFloat {
        let target = targetAlpha(cursor: cursor, hitRect: hitRect, isDragging: isDragging)
        let step = duration > 0 ? CGFloat(dt / duration) * (1 - fadedAlpha) : 1
        alpha = alpha < target ? min(target, alpha + step) : max(target, alpha - step)
        return alpha
    }
}
