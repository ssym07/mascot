// イラストの4×4アトラスから透過PNGを切り出し、足元を揃えてパッケージ化する。
// ./scripts/generate_sprites.sh kitsune [preview.png]
// 原画・生成プロンプト: assets/kitsune/
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let fm = FileManager.default
let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : fm.currentDirectoryPath)
let source = root.appendingPathComponent("assets/kitsune/atlas.png")
let package = root.appendingPathComponent("DeskPal/Resources/Characters/kitsune.deskpal")
let width = 384, height = 288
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

guard let imageSource = CGImageSourceCreateWithURL(source as CFURL, nil),
      let atlas = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else {
    fatalError("原画を読み込めません: \(source.path)")
}
// 1254pxのように4で割り切れない原画でも境界を共有し、取りこぼさない。
var frames: [CGImage] = []
for index in 0..<16 {
    let col = index % 4, row = index / 4
    let x0 = col * atlas.width / 4, x1 = (col + 1) * atlas.width / 4
    let y0 = row * atlas.height / 4, y1 = (row + 1) * atlas.height / 4
    let cell = atlas.cropping(to: CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0))!
    let box = bounds(cell)
    let ctx = context(width, height)
    // 全コマ共通倍率。ポーズごとの自動拡大は体格の揺れになるので行わない。
    let scale: CGFloat = 1.1
    let dx = CGFloat(width) / 2 - box.midX * scale
    // 走行の空中コマだけ少し浮かせる。接地コマ・座りは必ずgroundに合わせる。
    let lift: CGFloat = index == 10 ? 12 : 0
    let dy = CGFloat(ground) + lift - box.minY * scale
    let target = CGRect(x: dx, y: dy, width: CGFloat(cell.width) * scale, height: CGFloat(cell.height) * scale)
    let visible = CGRect(x: dx + box.minX * scale, y: dy + box.minY * scale,
                         width: box.width * scale, height: box.height * scale)
    precondition(visible.minX >= 4 && visible.maxX <= CGFloat(width - 4) && visible.maxY <= CGFloat(height - 4),
                 "コマ \(index) がキャンバスからはみ出します")
    ctx.draw(cell, in: target)
    frames.append(ctx.makeImage()!)
}

func loadImage(_ name: String) -> CGImage {
    let url = root.appendingPathComponent("assets/kitsune/\(name)")
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        fatalError("素材を読み込めません: \(url.path)")
    }
    return image
}

let yawnAtlas = loadImage("yawn-atlas.png")
var yawnCells: [CGImage] = []
for i in 0..<4 {
    let x = (i % 2) * yawnAtlas.width / 2, y = (i / 2) * yawnAtlas.height / 2
    let x1 = (i % 2 + 1) * yawnAtlas.width / 2, y1 = (i / 2 + 1) * yawnAtlas.height / 2
    yawnCells.append(yawnAtlas.cropping(to: CGRect(x: x, y: y, width: x1 - x, height: y1 - y))!)
}
// あくび原画全体で倍率を共通化し、待機姿の横幅に合わせる。
let yawnScale = bounds(frames[0]).width / bounds(yawnCells[0]).width
for cell in yawnCells {
    let box = bounds(cell)
    let ctx = context(width, height)
    ctx.draw(cell, in: CGRect(x: CGFloat(width) / 2 - box.midX * yawnScale,
                             y: CGFloat(ground) - box.minY * yawnScale,
                             width: CGFloat(cell.width) * yawnScale, height: CGFloat(cell.height) * yawnScale))
    frames.append(ctx.makeImage()!)
}

let fire = loadImage("fox-fire.png")
func withFire(_ fox: CGImage, phase: CGFloat) -> CGImage {
    let ctx = context(width, height)
    ctx.draw(fox, in: CGRect(x: 0, y: 0, width: width, height: height))
    // 左・背中の上・右。炎を当たり判定に含めず、顔や足元を避ける。
    let positions: [(CGFloat, CGFloat, CGFloat)] = [(29, 164, 57), (142, 245, 60), (352, 160, 48)]
    for (i, position) in positions.enumerated() {
        let p = phase + CGFloat(i) * 2.1
        let h = position.2 * (1 + 0.07 * sin(p * 2))
        let w = h * CGFloat(fire.width) / CGFloat(fire.height)
        ctx.saveGState()
        ctx.translateBy(x: position.0 + 3 * cos(p), y: position.1 + 5 * sin(p))
        ctx.rotate(by: 0.08 * sin(p))
        ctx.setAlpha(0.9 + 0.1 * sin(p))
        ctx.draw(fire, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
        ctx.restoreGState()
    }
    return ctx.makeImage()!
}

// 狐のキー画像のタイミングを維持し、炎を24fpsで動かす。
let animations: [(String, String, [Int], Int, Bool)] = [
    ("idle", "idle", [0, 0, 0, 1, 2, 3, 0, 0], 4, true),
    ("walk", "walk", [4, 5, 6, 7], 8, true),
    ("run", "run", [8, 9, 10, 11], 12, true),
    ("drag", "drag", [12], 6, true),
    ("fall", "fall", [13], 6, true),
    ("land", "land", [14, 14, 0], 12, false),
    ("sit", "pose/sit", [15, 15, 15, 15, 15, 15, 15, 15], 4, false),
    ("yawn", "pose/yawn", [0, 16, 17, 17, 18, 18, 19, 0], 4, false)
]
// 全画像の生成に成功してから既存のspritesを入れ替える。古いコマの混入を防ぐ。
let staging = root.appendingPathComponent("build/kitsune-staging-\(UUID().uuidString)")
try fm.createDirectory(at: staging, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: staging) }
var specs: [String: Any] = [:]
var outputCount = 0
for (key, directory, indices, fps, loop) in animations {
    let repeats = 24 / fps
    let count = indices.count == 1 ? 48 : indices.count * repeats
    for i in 0..<count {
        let index = indices[min(i / repeats, indices.count - 1)]
        let phase = CGFloat(i) / CGFloat(count) * 2 * .pi
        try write(withFire(frames[index], phase: phase), to: staging.appendingPathComponent("sprites/\(directory)/\(key)_\(String(format: "%03d", i)).png"))
    }
    outputCount += count
    if !directory.hasPrefix("pose/") { specs[key] = ["path": "sprites/\(directory)", "fps": 24, "loop": loop] }
}
let hit = frames.map(bounds).reduce(CGRect.null) { $0.union($1) }
let smoke = loadImage("smoke.png")
var vanish: [CGImage] = []
for i in 0..<36 {
    let t = CGFloat(i) / 32 // 末尾3コマは完全に透明
    let ctx = context(width, height)
    let foxAlpha = max(0, min(1, 1 - (t - 0.12) / 0.28))
    ctx.setAlpha(foxAlpha)
    ctx.draw(withFire(frames[0], phase: CGFloat(i) / 36 * 2 * .pi),
             in: CGRect(x: 0, y: 0, width: width, height: height))
    let smokeAlpha = max(0, min(1, min(t / 0.25, (1 - t) / 0.4)))
    let growth = min(1, max(0, t / 0.4))
    let w = 150 + 218 * growth
    let h = 110 + 160 * growth
    ctx.setAlpha(smokeAlpha)
    ctx.draw(smoke, in: CGRect(x: (CGFloat(width) - w) / 2, y: 8, width: w, height: h))
    vanish.append(ctx.makeImage()!)
}
for (key, directory, images) in [("teleport", "pose/teleport", vanish),
                                  ("teleportIn", "teleportIn", Array(vanish.reversed()))] {
    for (i, image) in images.enumerated() {
        try write(image, to: staging.appendingPathComponent("sprites/\(directory)/\(key)_\(String(format: "%03d", i)).png"))
    }
    outputCount += images.count
}
specs["teleportIn"] = ["path": "sprites/teleportIn", "fps": 24, "loop": false]
let manifest: [String: Any] = [
    "formatVersion": 1, "id": "jp.sasayama.kitsune", "name": "きつね", "version": "0.4.0", "author": "ささやま",
    "spriteSize": ["width": width, "height": height], "displayScale": 1.4,
    "anchor": ["x": width / 2, "y": ground], "facing": "right", "pixelArt": false,
    "hitInset": ["top": max(0, Int(CGFloat(height) - hit.maxY)), "left": max(0, Int(hit.minX)),
                 "bottom": 0, "right": max(0, Int(CGFloat(width) - hit.maxX))],
    "animations": specs,
    "poses": [["name": "sit", "path": "sprites/pose/sit", "fps": 24, "loop": false, "weight": 7],
              ["name": "yawn", "path": "sprites/pose/yawn", "fps": 24, "loop": false, "weight": 14],
              ["name": "teleport", "path": "sprites/pose/teleport", "fps": 24, "loop": false, "weight": 3]],
    "behavior": ["walkSpeed": 45, "idleDuration": [2, 5], "poseProbability": 0.4,
                 "runSpeed": 180, "runDistance": [300, 700], "runProbability": 0.25]
]
let json = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
try json.write(to: staging.appendingPathComponent("character.json"))
let thumb = context(128, 128)
thumb.draw(withFire(frames[0], phase: 0), in: CGRect(x: 0, y: 16, width: 128, height: 96))
try write(thumb.makeImage()!, to: staging.appendingPathComponent("thumbnail.png"))
try fm.createDirectory(at: package, withIntermediateDirectories: true)
for name in ["sprites", "character.json", "thumbnail.png"] {
    let target = package.appendingPathComponent(name)
    if fm.fileExists(atPath: target.path) { try fm.removeItem(at: target) }
    try fm.moveItem(at: staging.appendingPathComponent(name), to: target)
}

if CommandLine.arguments.count > 2 {
    let sheet = context(width * 4, height * 5)
    for i in 0..<20 {
        let rect = CGRect(x: (i % 4) * width, y: (4 - i / 4) * height, width: width, height: height)
        let shade: CGFloat = i % 2 == 0 ? 0.88 : 0.72
        sheet.setFillColor(CGColor(gray: shade, alpha: 1)); sheet.fill(rect)
        sheet.draw(withFire(frames[i], phase: CGFloat(i) * .pi / 2), in: rect)
    }
    try write(sheet.makeImage()!, to: URL(fileURLWithPath: CommandLine.arguments[2]))
    let smokeSheet = context(width * 4, height * 2)
    let samples = [vanish[0], vanish[8], vanish[16], vanish[35], vanish[35], vanish[16], vanish[8], vanish[0]]
    for (i, image) in samples.enumerated() {
        let rect = CGRect(x: i % 4 * width, y: (1 - i / 4) * height, width: width, height: height)
        smokeSheet.setFillColor(CGColor(gray: 0.3, alpha: 1)); smokeSheet.fill(rect)
        smokeSheet.draw(image, in: rect)
    }
    try write(smokeSheet.makeImage()!, to: root.appendingPathComponent("build/kitsune-teleport-preview.png"))
}
print("wrote \(package.path) (\(outputCount) frames)")
