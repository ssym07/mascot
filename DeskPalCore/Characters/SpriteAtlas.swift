import CoreGraphics
import Foundation
import ImageIO

/// 全アニメーションのフレームを保持する。左右反転は描画側で行う。
/// 作成後は変更しないので、スレッドをまたいで渡してよい
public final class SpriteAtlas: @unchecked Sendable {
    public let frames: [String: [CGImage]]     // "idle", "walk", "pose.wave", ...
    public let specs: [String: AnimationSpec]

    public init(frames: [String: [CGImage]], specs: [String: AnimationSpec]) {
        self.frames = frames
        self.specs = specs
    }

    public func frames(for key: String) -> [CGImage] { frames[key] ?? [] }
}

enum ImageIOHelper {
    /// デコードせずにヘッダーからピクセルサイズを読む
    static func pixelSize(of url: URL) -> Size? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = props[kCGImagePropertyPixelWidth] as? Int,
              let height = props[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        return Size(width: Double(width), height: Double(height))
    }

    /// 表示中にデコードが走らないよう、読み込み時にデコードまで済ませる
    static func decode(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        return CGImageSourceCreateImageAtIndex(source, 0, options)
    }
}
