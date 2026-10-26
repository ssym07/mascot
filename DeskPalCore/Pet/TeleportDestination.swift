import CoreGraphics

/// 同じ画面内に画像全体が収まり、現在位置から離れた床上だけを候補にする。
public enum TeleportDestination {
    public static func pick<R: RandomSource>(from foot: CGPoint, visibleFrame: CGRect,
                                             geometry: SpriteGeometry, facing: Facing,
                                             rng: inout R) -> CGPoint? {
        let size = geometry.windowSize
        guard size.width < visibleFrame.width, size.height <= visibleFrame.height else { return nil }
        let offset = geometry.windowOrigin(foot: .zero, facing: facing)
        let low = visibleFrame.minX - offset.x
        let high = visibleFrame.maxX - size.width - offset.x
        let distance = min(CGFloat(120), (high - low) / 3)
        guard distance >= 1 else { return nil }
        let leftEnd = min(high, foot.x - distance)
        let rightStart = max(low, foot.x + distance)
        let leftLength = max(0, leftEnd - low)
        let rightLength = max(0, high - rightStart)
        let total = leftLength + rightLength
        guard total > 0 else { return nil }
        let sample = CGFloat(rng.next(in: 0...Double(total)))
        let x = sample < leftLength ? low + sample : rightStart + sample - leftLength
        // アンカーは足元。ウィンドウ下端の透明余白は床より下にあってよい。
        return CGPoint(x: min(high, max(low, x)), y: visibleFrame.minY)
    }
}
