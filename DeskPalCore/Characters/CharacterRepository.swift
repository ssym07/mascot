import CoreGraphics
import Foundation

public enum CharacterSource: Sendable {
    case bundled
    case user
}

/// メニューに表示するための軽い情報（起動時に全キャラ分だけ読む）
public struct CharacterSummary: Identifiable, Hashable, @unchecked Sendable {
    public let id: String
    public let name: String
    public let thumbnail: CGImage?
    public let source: CharacterSource
    public let packageURL: URL

    public static func == (lhs: CharacterSummary, rhs: CharacterSummary) -> Bool {
        lhs.id == rhs.id && lhs.name == rhs.name && lhs.source == rhs.source && lhs.packageURL == rhs.packageURL
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(packageURL)
    }
}

/// 実際に表示するための重い情報（選択されたキャラだけ読む）
public struct LoadedCharacter: Sendable {
    public let manifest: CharacterManifest
    public let atlas: SpriteAtlas
    /// speech.json の台詞（なければ空）
    public var speech = SpeechLines()
    /// speech.json を読めなかったときの理由
    public var speechError: String?
}

public enum CharacterLoadError: Error, CustomStringConvertible {
    case manifestMissing(URL)
    case manifestDecodeFailed(URL, underlying: Error)
    case unsupportedFormatVersion(Int)
    case missingAnimation(String)
    case invalidFPS(key: String)
    case noFrames(path: String)
    case frameUnreadable(URL)
    case frameSizeMismatch(path: String, expected: Size, actual: Size)
    case invalidSpriteSize
    case anchorOutOfBounds
    case duplicateID(String)

    public var description: String {
        switch self {
        case .manifestMissing(let url): return "character.json がありません: \(url.path)"
        case .manifestDecodeFailed(_, let error): return "character.json を読めません: \(error)"
        case .unsupportedFormatVersion(let v): return "対応していない formatVersion です: \(v)"
        case .missingAnimation(let key): return "必須のアニメーション \(key) がありません"
        case .invalidFPS(let key): return "\(key) の fps は0より大きくしてください"
        case .noFrames(let path): return "\(path) にフレーム（PNG）がありません"
        case .frameUnreadable(let url): return "画像を読めません: \(url.lastPathComponent)"
        case .frameSizeMismatch(let path, let e, let a):
            return "\(path) のフレームのサイズが spriteSize と違います（期待: \(Int(e.width))×\(Int(e.height))、実際: \(Int(a.width))×\(Int(a.height))）"
        case .invalidSpriteSize: return "spriteSize は0より大きくしてください"
        case .anchorOutOfBounds: return "anchor が spriteSize の範囲外です"
        case .duplicateID(let id): return "id \(id) が重複しています"
        }
    }
}

public struct ScanResult {
    public var characters: [CharacterSummary]
    public var failures: [(packageURL: URL, error: CharacterLoadError)]
}

/// キャラパッケージの探索・検証・読み込み（DESIGN.md 3.5）
public final class CharacterRepository: Sendable {
    public static let packageExtension = "deskpal"

    public let bundledDirectory: URL?
    public let userDirectory: URL

    public init(bundledDirectory: URL?, userDirectory: URL) {
        self.bundledDirectory = bundledDirectory
        self.userDirectory = userDirectory
    }

    public static func defaultUserDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("DeskPal/Characters", isDirectory: true)
    }

    // MARK: - スキャン

    /// 起動時のスキャン。不正なパッケージは一覧から除外し、理由を failures に入れる。
    /// 並び順は「同梱 → ユーザー追加」で、それぞれパッケージ名順
    public func scan() -> ScanResult {
        var failures: [(packageURL: URL, error: CharacterLoadError)] = []
        var bundled: [CharacterSummary] = []
        var user: [CharacterSummary] = []

        for (directory, source) in [(bundledDirectory, CharacterSource.bundled), (userDirectory, .user)] {
            guard let directory else { continue }
            var seen = Set<String>()
            for packageURL in Self.packageURLs(in: directory) {
                do {
                    let manifest = try Self.validate(packageURL: packageURL)
                    guard seen.insert(manifest.id).inserted else {
                        throw CharacterLoadError.duplicateID(manifest.id)
                    }
                    let summary = CharacterSummary(id: manifest.id, name: manifest.name,
                                                   thumbnail: Self.thumbnail(packageURL: packageURL, manifest: manifest),
                                                   source: source, packageURL: packageURL)
                    if source == .bundled { bundled.append(summary) } else { user.append(summary) }
                } catch let error as CharacterLoadError {
                    failures.append((packageURL: packageURL, error: error))
                } catch {
                    failures.append((packageURL: packageURL, error: .manifestDecodeFailed(packageURL, underlying: error)))
                }
            }
        }

        // 同じ id ならユーザー側を優先し、同梱側を除外する
        let userIDs = Set(user.map(\.id))
        for summary in bundled where userIDs.contains(summary.id) {
            failures.append((packageURL: summary.packageURL, error: .duplicateID(summary.id)))
        }
        bundled.removeAll { userIDs.contains($0.id) }

        return ScanResult(characters: bundled + user, failures: failures)
    }

    /// 既定のキャラ：同梱キャラの先頭（パッケージ名順）。同梱がなければ一覧の先頭
    public static func defaultCharacterID(in characters: [CharacterSummary]) -> String? {
        (characters.first { $0.source == .bundled } ?? characters.first)?.id
    }

    // MARK: - ロード

    /// 選択時のロード。全フレームをデコードするので、メインスレッド以外で呼ぶ
    public func load(_ summary: CharacterSummary) throws -> LoadedCharacter {
        let manifest = try Self.validate(packageURL: summary.packageURL)
        var frames: [String: [CGImage]] = [:]
        var specs: [String: AnimationSpec] = [:]
        for (key, spec) in manifest.allAnimations {
            let images = try Self.frameURLs(packageURL: summary.packageURL, path: spec.path).map { url in
                guard let image = ImageIOHelper.decode(url) else { throw CharacterLoadError.frameUnreadable(url) }
                return image
            }
            frames[key] = images
            specs[key] = spec
        }
        let speech = SpeechLines.load(packageURL: summary.packageURL)
        return LoadedCharacter(manifest: manifest, atlas: SpriteAtlas(frames: frames, specs: specs),
                               speech: speech.lines, speechError: speech.error)
    }

    // MARK: - 検証

    /// マニフェストを読み、DESIGN.md 3.5 のルールで検証する。画像はヘッダーだけを読む
    public static func validate(packageURL: URL) throws -> CharacterManifest {
        let manifestURL = packageURL.appendingPathComponent("character.json")
        guard FileManager.default.fileExists(atPath: manifestURL.path) else {
            throw CharacterLoadError.manifestMissing(manifestURL)
        }
        let manifest: CharacterManifest
        do {
            manifest = try JSONDecoder().decode(CharacterManifest.self, from: Data(contentsOf: manifestURL))
        } catch {
            throw CharacterLoadError.manifestDecodeFailed(manifestURL, underlying: error)
        }

        guard CharacterManifest.supportedFormatVersions.contains(manifest.formatVersion) else {
            throw CharacterLoadError.unsupportedFormatVersion(manifest.formatVersion)
        }
        for key in CharacterManifest.requiredAnimations where manifest.animations[key] == nil {
            throw CharacterLoadError.missingAnimation(key)
        }
        guard manifest.spriteSize.width > 0, manifest.spriteSize.height > 0 else {
            throw CharacterLoadError.invalidSpriteSize
        }
        guard (0...manifest.spriteSize.width).contains(manifest.anchor.x),
              (0...manifest.spriteSize.height).contains(manifest.anchor.y) else {
            throw CharacterLoadError.anchorOutOfBounds
        }
        for (key, spec) in manifest.allAnimations {
            guard spec.fps > 0 else { throw CharacterLoadError.invalidFPS(key: key) }
            for url in try frameURLs(packageURL: packageURL, path: spec.path) {
                guard let size = ImageIOHelper.pixelSize(of: url) else {
                    throw CharacterLoadError.frameUnreadable(url)
                }
                guard size == manifest.spriteSize else {
                    throw CharacterLoadError.frameSizeMismatch(path: spec.path, expected: manifest.spriteSize, actual: size)
                }
            }
        }
        return manifest
    }

    // MARK: - ファイル

    static func packageURLs(in directory: URL) -> [URL] {
        let contents = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        return contents
            .filter { $0.pathExtension == packageExtension && isDirectory($0) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    /// path 内の PNG をファイル名順（idle_2 < idle_10 となる自然順）に返す。1枚もなければエラー
    static func frameURLs(packageURL: URL, path: String) throws -> [URL] {
        let directory = packageURL.appendingPathComponent(path, isDirectory: true)
        let contents = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        let pngs = contents
            .filter { $0.pathExtension.lowercased() == "png" }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        guard !pngs.isEmpty else { throw CharacterLoadError.noFrames(path: path) }
        return pngs
    }

    /// thumbnail.png がなければ idle の最初のフレームを使う（縮小は表示側で行う）
    static func thumbnail(packageURL: URL, manifest: CharacterManifest) -> CGImage? {
        if let image = ImageIOHelper.decode(packageURL.appendingPathComponent("thumbnail.png")) {
            return image
        }
        guard let idle = manifest.animations[AnimationKey.idle],
              let first = try? frameURLs(packageURL: packageURL, path: idle.path).first else { return nil }
        return ImageIOHelper.decode(first)
    }

    private static func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
    }
}
