import Foundation

/// `character.json` の Codable 型（DESIGN.md 3.3 / 3.4）
public struct CharacterManifest: Codable, Equatable, Sendable {
    public static let supportedFormatVersions: ClosedRange<Int> = 1...1
    public static let requiredAnimations = [AnimationKey.idle, AnimationKey.walk, AnimationKey.drag, AnimationKey.fall]

    public var formatVersion: Int
    public var id: String
    public var name: String
    public var version: String?
    public var author: String?
    public var spriteSize: Size
    public var displayScale: Double?
    public var anchor: Point
    public var facing: Facing?
    public var hitInset: Insets?
    /// ドット絵のキャラなら true（拡大時に補間しない）
    public var pixelArt: Bool?
    public var animations: [String: AnimationSpec]   // "idle", "walk", ...
    public var poses: [PoseSpec]?
    public var behavior: BehaviorOverrides?

    /// アニメーションとポーズを、SpriteAtlas のキー（"idle", "pose.wave", ...）で並べたもの
    public var allAnimations: [(key: String, spec: AnimationSpec)] {
        let base = animations.sorted { $0.key < $1.key }.map { (key: $0.key, spec: $0.value) }
        let poseEntries = (poses ?? []).map { (key: AnimationKey.pose($0.name), spec: $0.animationSpec) }
        return base + poseEntries
    }
}

public struct AnimationSpec: Codable, Equatable, Sendable {
    public var path: String
    public var fps: Double
    public var loop: Bool

    public init(path: String, fps: Double, loop: Bool) {
        self.path = path
        self.fps = fps
        self.loop = loop
    }
}

public struct PoseSpec: Codable, Equatable, Sendable {
    public var name: String
    public var path: String
    public var fps: Double
    public var loop: Bool
    public var weight: Double?
    /// JSONの配列 [min, max]。ClosedRange の標準の Codable 実装がこの形式なのでそのままデコードできる
    public var duration: ClosedRange<Double>?

    public init(name: String, path: String, fps: Double, loop: Bool,
                weight: Double? = nil, duration: ClosedRange<Double>? = nil) {
        self.name = name
        self.path = path
        self.fps = fps
        self.loop = loop
        self.weight = weight
        self.duration = duration
    }

    public var animationSpec: AnimationSpec { AnimationSpec(path: path, fps: fps, loop: loop) }
}

/// アプリ側の既定値をキャラごとに上書きする値。単位は pt/s と秒
public struct BehaviorOverrides: Codable, Equatable, Sendable {
    public var walkSpeed: Double?
    public var idleDuration: ClosedRange<Double>?
    public var walkDistance: ClosedRange<Double>?
    public var poseProbability: Double?
    public var runSpeed: Double?
    public var runDistance: ClosedRange<Double>?
    public var runProbability: Double?
}

public enum AnimationKey {
    public static let idle = "idle"
    public static let walk = "walk"
    public static let drag = "drag"
    public static let fall = "fall"
    public static let land = "land"
    public static let run = "run"
    public static let teleportIn = "teleportIn"
    public static func pose(_ name: String) -> String { "pose.\(name)" }
}
