import CoreGraphics

public struct Size: Codable, Equatable, Sendable {
    public var width: Double
    public var height: Double
    public init(width: Double, height: Double) { self.width = width; self.height = height }
}

public struct Point: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
}

public struct Insets: Codable, Equatable, Sendable {
    public var top: Double
    public var left: Double
    public var bottom: Double
    public var right: Double
    public init(top: Double, left: Double, bottom: Double, right: Double) {
        self.top = top; self.left = left; self.bottom = bottom; self.right = right
    }
    public static let zero = Insets(top: 0, left: 0, bottom: 0, right: 0)
}

public enum Direction: String, Codable, Sendable {
    case left, right
    public var sign: CGFloat { self == .right ? 1 : -1 }
    public var flipped: Direction { self == .right ? .left : .right }
}

/// 素材が向いている方向。歩く方向と同じ値を使う
public typealias Facing = Direction

/// 足元の位置を基準にした、ピクセルとポイントの変換（DESIGN.md 5章）
public struct SpriteGeometry: Equatable, Sendable {
    public var spriteSize: Size      // px
    public var anchor: Point         // px（画像の左下が原点）
    public var displayScale: Double
    public var backingScale: Double
    public var assetFacing: Facing
    public var hitInset: Insets      // px

    public init(manifest: CharacterManifest, backingScale: Double) {
        self.spriteSize = manifest.spriteSize
        self.anchor = manifest.anchor
        self.displayScale = manifest.displayScale ?? 1.0
        self.backingScale = backingScale
        self.assetFacing = manifest.facing ?? .right
        self.hitInset = manifest.hitInset ?? .zero
    }

    /// 1px が何pt になるか
    public var pointsPerPixel: CGFloat { CGFloat(displayScale / backingScale) }

    public var windowSize: CGSize {
        CGSize(width: spriteSize.width * pointsPerPixel, height: spriteSize.height * pointsPerPixel)
    }

    public var halfWidth: CGFloat { windowSize.width / 2 }

    public func isMirrored(facing: Facing) -> Bool { facing != assetFacing }

    /// ウィンドウの原点 = 足元 − アンカー（pt換算）。左右反転しているときはアンカーのx座標も反転させる
    public func windowOrigin(foot: CGPoint, facing: Facing) -> CGPoint {
        let s = pointsPerPixel
        let anchorX = isMirrored(facing: facing) ? spriteSize.width - anchor.x : anchor.x
        return CGPoint(x: foot.x - anchorX * s, y: foot.y - anchor.y * s)
    }

    /// 当たり判定の矩形（ビュー座標、左下が原点、pt）
    public func hitRect(facing: Facing) -> CGRect {
        let s = pointsPerPixel
        let left = isMirrored(facing: facing) ? hitInset.right : hitInset.left
        let right = isMirrored(facing: facing) ? hitInset.left : hitInset.right
        return CGRect(x: left * s,
                      y: hitInset.bottom * s,
                      width: max(0, (spriteSize.width - left - right) * s),
                      height: max(0, (spriteSize.height - hitInset.top - hitInset.bottom) * s))
    }
}
