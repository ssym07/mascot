import CoreGraphics

/// 1枚のディスプレイ。frame は画面全体、visibleFrame はDockとメニューバーを除いた領域（pt、スクリーン座標）
public struct ScreenArea: Equatable, Sendable {
    public var frame: CGRect
    public var visibleFrame: CGRect
    public var backingScale: CGFloat

    public init(frame: CGRect, visibleFrame: CGRect, backingScale: CGFloat) {
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.backingScale = backingScale
    }
}

/// 複数のディスプレイから、キャラが動ける範囲を組み立てる（DESIGN.md 5章）。
/// 今いる画面と、そこから歩いて入れる左右の隣の画面までを1つの WorldBounds にする
public enum ScreenLayout {
    /// 隣り合っているとみなす画面の端どうしのずれ
    static let edgeTolerance: CGFloat = 2
    /// 跳んで上れる段差の高さ。床がこれより高い隣の画面には歩いては行けない
    public static let maxStepUp: CGFloat = 240

    /// 足元の位置がある画面。今いる画面にまだいればそれを優先する。どの画面にもなければ nil
    public static func screenIndex(containing foot: CGPoint, in screens: [ScreenArea], current: Int?) -> Int? {
        func contains(_ s: ScreenArea) -> Bool {
            foot.x >= s.frame.minX && foot.x < s.frame.maxX
                && foot.y >= s.frame.minY - edgeTolerance && foot.y <= s.frame.maxY
        }
        if let current, screens.indices.contains(current), contains(screens[current]) { return current }
        return screens.firstIndex(where: contains)
    }

    public static func bounds(current: Int, in screens: [ScreenArea], characterHeight: CGFloat) -> WorldBounds {
        let s = screens[current]
        let left = neighbor(of: s, towards: .left, in: screens, characterHeight: characterHeight)
        let right = neighbor(of: s, towards: .right, in: screens, characterHeight: characterHeight)

        // 隣の画面とつながっている側は、Dockが横にあっても画面の端まで床を伸ばす
        var platforms = [Platform(minX: left == nil ? s.visibleFrame.minX : s.frame.minX,
                                  maxX: right == nil ? s.visibleFrame.maxX : s.frame.maxX,
                                  y: s.visibleFrame.minY)]
        if let left {
            platforms.append(Platform(minX: left.visibleFrame.minX, maxX: left.frame.maxX, y: left.visibleFrame.minY))
        }
        if let right {
            platforms.append(Platform(minX: right.frame.minX, maxX: right.visibleFrame.maxX, y: right.visibleFrame.minY))
        }
        return WorldBounds(platforms: platforms,
                           minX: left?.visibleFrame.minX ?? s.visibleFrame.minX,
                           maxX: right?.visibleFrame.maxX ?? s.visibleFrame.maxX,
                           maxFootY: s.visibleFrame.maxY - characterHeight)
    }

    /// 左右の隣の画面のうち、床が今の床から maxStepUp 以内で、キャラが立てる高さがあるもの。
    /// 候補が複数あれば（縦に積んだ画面など）床が一番高いもの
    static func neighbor(of s: ScreenArea, towards direction: Direction, in screens: [ScreenArea],
                         characterHeight: CGFloat) -> ScreenArea? {
        let floor = s.visibleFrame.minY
        return screens
            .filter { n in
                let gap = direction == .right ? n.frame.minX - s.frame.maxX : s.frame.minX - n.frame.maxX
                return n != s
                    && abs(gap) <= edgeTolerance
                    && n.visibleFrame.minY <= floor + maxStepUp
                    && n.visibleFrame.maxY >= max(floor, n.visibleFrame.minY) + characterHeight
            }
            .max { $0.visibleFrame.minY < $1.visibleFrame.minY }
    }
}
