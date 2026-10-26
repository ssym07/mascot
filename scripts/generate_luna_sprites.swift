// ルナ（白猫）の2枚の4×4アトラスから透過PNGを切り出し、足元を揃えてパッケージ化する。
// ./scripts/generate_sprites.sh luna [preview.png]
// 原画・生成プロンプト: assets/luna/
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let fm = FileManager.default
let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : fm.currentDirectoryPath)
let source = root.appendingPathComponent("assets/luna/atlas.png")
let package = root.appendingPathComponent("DeskPal/Resources/Characters/luna.deskpal")
let width = 320, height = 288
let ground = 12
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

func context(_ w: Int, _ h: Int) -> CGContext {
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                        bytesPerRow: w * 4, space: colorSpace,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    return ctx
}

func write(_ image: CGImage, to url: URL) throws {
    try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
}

// CoreGraphicsの描画用座標（左下原点）で、実体のあるピクセルを囲む。
// 半透明の毛先は元画像のまま保持し、位置合わせだけに閾値を使う。
func bounds(_ image: CGImage) -> CGRect {
    let ctx = context(image.width, image.height)
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let bytes = ctx.data!.assumingMemoryBound(to: UInt8.self)
    var left = image.width, right = -1, bottom = image.height, top = -1
    for y in 0..<image.height {
        for x in 0..<image.width where bytes[(y * image.width + x) * 4 + 3] > 160 {
            left = min(left, x); right = max(right, x)
            bottom = min(bottom, y); top = max(top, y)
        }
    }
    precondition(right >= left, "アトラスに空のコマがあります")
    // メモリのrow 0は画像の上端。描画座標へ変換する。
    return CGRect(x: left, y: image.height - 1 - top, width: right - left + 1, height: top - bottom + 1)
}

var frames: [CGImage] = []
for name in ["atlas.png", "emotes.png"] {
    let url = root.appendingPathComponent("assets/luna/\(name)")
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let atlas = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        fatalError("原画を読み込めません: \(url.path)")
    }
    for i in 0..<16 {
        let x = i % 4 * atlas.width / 4, y = i / 4 * atlas.height / 4
        let x1 = (i % 4 + 1) * atlas.width / 4, y1 = (i / 4 + 1) * atlas.height / 4
        let cell = atlas.cropping(to: CGRect(x: x, y: y, width: x1 - x, height: y1 - y))!
        let box = bounds(cell)
        // 同じ倍率で体格を保つ。鼻先を揃え、尻尾を振っても胴体が左右に揺れないようにする。
        let scale: CGFloat = 0.95 * 1254 / CGFloat(atlas.width)
        let dx = 278 - box.maxX * scale
        let lift: CGFloat = name == "atlas.png" && [8, 10, 11].contains(i) ? 8 : 0
        let dy = CGFloat(ground) + lift - box.minY * scale
        let visible = CGRect(x: dx + box.minX * scale, y: dy + box.minY * scale,
                             width: box.width * scale, height: box.height * scale)
        precondition(visible.minX > 3 && visible.maxX < CGFloat(width - 3) && visible.maxY < CGFloat(height - 3),
                     "\(name) のコマ \(i) がキャンバスからはみ出します")
        let ctx = context(width, height)
        ctx.draw(cell, in: CGRect(x: dx, y: dy, width: CGFloat(cell.width) * scale, height: CGFloat(cell.height) * scale))
        frames.append(ctx.makeImage()!)
    }
}

func repeatSequence(_ values: [Int], count: Int) -> [Int] { (0..<count).flatMap { _ in values } }
// キー画像は0〜15が通常動作、16〜31がエモート。寝入り・起床も含めて一度だけ再生する。
let animations: [(key: String, directory: String, indices: [Int], fps: Int, loop: Bool, weight: Int)] = [
    ("idle", "idle", [0,0,0,0,1,1,2,3,0,0,0,0], 6, true, 0),
    ("walk", "walk", [4,5,6,7], 8, true, 0),
    ("run", "run", [8,9,10,11], 12, true, 0),
    ("drag", "drag", [13], 6, true, 0),
    ("fall", "fall", [14], 6, true, 0),
    ("land", "land", [15,15,0], 12, false, 0),
    ("sit", "pose/sit", [12,12,12,12,12,12,12,12,0], 4, false, 3),
    ("sleep", "pose/sleep", [12,16,17] + repeatSequence([18,18,19,19], count: 8) + [17,16,12,0], 4, false, 2),
    ("groom", "pose/groom", [12,20] + repeatSequence([21,21,22,22,23,23,20], count: 3) + [12,0], 6, false, 3),
    ("stretch", "pose/stretch", [0,24,25,25,26,26,26,26,25,24,27,0], 6, false, 2),
    ("yawn", "pose/yawn", [12,28,29,29,30,30,31,12,0], 4, false, 2)
]
let staging = root.appendingPathComponent("build/luna-staging-\(UUID().uuidString)")
try fm.createDirectory(at: staging, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: staging) }
var specs: [String: Any] = [:]
var poses: [[String: Any]] = []
for animation in animations {
    for (i, index) in animation.indices.enumerated() {
        try write(frames[index], to: staging.appendingPathComponent("sprites/\(animation.directory)/\(animation.key)_\(String(format: "%03d", i)).png"))
    }
    var spec: [String: Any] = ["path": "sprites/\(animation.directory)", "fps": animation.fps, "loop": animation.loop]
    if animation.directory.hasPrefix("pose/") {
        spec["name"] = animation.key; spec["weight"] = animation.weight; poses.append(spec)
    } else { specs[animation.key] = spec }
}
let hit = frames.map(bounds).reduce(CGRect.null) { $0.union($1) }
let manifest: [String: Any] = [
    "formatVersion": 1, "id": "jp.sasayama.luna", "name": "ルナ", "version": "0.1.0", "author": "ささやま",
    "spriteSize": ["width": width, "height": height], "displayScale": 1.4,
    "anchor": ["x": width / 2, "y": ground], "facing": "right", "pixelArt": false,
    "hitInset": ["top": max(0, Int(CGFloat(height) - hit.maxY)), "left": max(0, Int(hit.minX)),
                 "bottom": 0, "right": max(0, Int(CGFloat(width) - hit.maxX))],
    "animations": specs, "poses": poses,
    "behavior": ["walkSpeed": 45, "idleDuration": [2,4], "poseProbability": 0.4,
                 "runSpeed": 190, "runDistance": [300,700], "runProbability": 0.3]
]
try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    .write(to: staging.appendingPathComponent("character.json"))
let thumb = context(128,128)
thumb.draw(frames[0], in: CGRect(x: 0, y: 6.4, width: 128, height: 115.2))
try write(thumb.makeImage()!, to: staging.appendingPathComponent("thumbnail.png"))
try fm.createDirectory(at: package, withIntermediateDirectories: true)
for name in ["sprites", "character.json", "thumbnail.png"] {
    let target = package.appendingPathComponent(name)
    if fm.fileExists(atPath: target.path) { try fm.removeItem(at: target) }
    try fm.moveItem(at: staging.appendingPathComponent(name), to: target)
}
if CommandLine.arguments.count > 2 {
    let sheet = context(width * 4, height * 8)
    for i in 0..<32 {
        let rect = CGRect(x: i % 4 * width, y: (7 - i / 4) * height, width: width, height: height)
        sheet.setFillColor(CGColor(gray: i % 2 == 0 ? 0.78 : 0.9, alpha: 1)); sheet.fill(rect)
        sheet.draw(frames[i], in: rect)
    }
    try write(sheet.makeImage()!, to: URL(fileURLWithPath: CommandLine.arguments[2]))
}
print("wrote \(package.path) (\(animations.reduce(0) { $0 + $1.indices.count }) frames)")
