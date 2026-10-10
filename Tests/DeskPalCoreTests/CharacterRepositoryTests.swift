import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import DeskPalCore

/// テスト用のパッケージは一時ディレクトリに組み立てる（バイナリのフィクスチャをリポジトリに置かないため）
final class CharacterRepositoryTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testValidPackageIsListed() throws {
        let bundled = dir("bundled")
        try makePackage(in: bundled, name: "neko", id: "a.neko")
        let result = CharacterRepository(bundledDirectory: bundled, userDirectory: dir("user")).scan()
        XCTAssertEqual(result.characters.map(\.id), ["a.neko"])
        XCTAssertTrue(result.failures.isEmpty)
        XCTAssertNotNil(result.characters.first?.thumbnail, "thumbnail.png がなければ idle_00 を使う")
    }

    func testMissingRequiredAnimationIsExcluded() throws {
        let user = dir("user")
        try makePackage(in: user, name: "bad", id: "a.bad", skip: ["fall"])
        let result = CharacterRepository(bundledDirectory: nil, userDirectory: user).scan()
        XCTAssertTrue(result.characters.isEmpty)
        guard case .missingAnimation("fall") = result.failures.first?.error else {
            return XCTFail("\(result.failures)")
        }
    }

    func testFrameSizeMismatchIsExcluded() throws {
        let user = dir("user")
        try makePackage(in: user, name: "bad", id: "a.bad", frameSize: 16, declaredSize: 32)
        let result = CharacterRepository(bundledDirectory: nil, userDirectory: user).scan()
        XCTAssertTrue(result.characters.isEmpty)
        guard case .frameSizeMismatch = result.failures.first?.error else { return XCTFail("\(result.failures)") }
    }

    func testAnchorOutOfBoundsIsExcluded() throws {
        let user = dir("user")
        try makePackage(in: user, name: "bad", id: "a.bad", anchorX: 100)
        let result = CharacterRepository(bundledDirectory: nil, userDirectory: user).scan()
        guard case .anchorOutOfBounds = result.failures.first?.error else { return XCTFail("\(result.failures)") }
    }

    func testZeroFPSIsExcluded() throws {
        let user = dir("user")
        try makePackage(in: user, name: "bad", id: "a.bad", fps: 0)
        let result = CharacterRepository(bundledDirectory: nil, userDirectory: user).scan()
        guard case .invalidFPS = result.failures.first?.error else { return XCTFail("\(result.failures)") }
    }

    func testUnsupportedFormatVersionIsExcluded() throws {
        let user = dir("user")
        try makePackage(in: user, name: "bad", id: "a.bad", formatVersion: 99)
        let result = CharacterRepository(bundledDirectory: nil, userDirectory: user).scan()
        guard case .unsupportedFormatVersion(99) = result.failures.first?.error else { return XCTFail("\(result.failures)") }
    }

    func testUserPackageOverridesBundledWithSameID() throws {
        let bundled = dir("bundled"), user = dir("user")
        try makePackage(in: bundled, name: "neko", id: "a.neko", displayName: "同梱")
        try makePackage(in: bundled, name: "inu", id: "a.inu")
        try makePackage(in: user, name: "neko", id: "a.neko", displayName: "ユーザー")
        let result = CharacterRepository(bundledDirectory: bundled, userDirectory: user).scan()
        XCTAssertEqual(result.characters.map(\.id), ["a.inu", "a.neko"])
        XCTAssertEqual(result.characters.last?.name, "ユーザー")
        XCTAssertEqual(result.characters.last?.source, .user)
        XCTAssertEqual(CharacterRepository.defaultCharacterID(in: result.characters), "a.inu")
    }

    func testLoadDecodesAllFramesInNaturalOrder() throws {
        let user = dir("user")
        try makePackage(in: user, name: "neko", id: "a.neko", walkFrames: 12)
        let repository = CharacterRepository(bundledDirectory: nil, userDirectory: user)
        let summary = try XCTUnwrap(repository.scan().characters.first)
        let loaded = try repository.load(summary)
        XCTAssertEqual(loaded.atlas.frames(for: "walk").count, 12)
        XCTAssertEqual(loaded.atlas.frames(for: "pose.wave").count, 1)
        let names = try CharacterRepository.frameURLs(packageURL: summary.packageURL, path: "sprites/walk")
            .map(\.lastPathComponent)
        // walk_10 は walk_9 の後（文字列順なら walk_1 の後になってしまう）
        XCTAssertEqual(names, (0..<12).map { "walk_\($0).png" })
    }

    // MARK: - helpers

    private func dir(_ name: String) -> URL {
        let url = root.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makePackage(in directory: URL, name: String, id: String, displayName: String? = nil,
                             skip: Set<String> = [], frameSize: Int = 16, declaredSize: Int = 16,
                             anchorX: Double = 8, fps: Double = 8, formatVersion: Int = 1,
                             walkFrames: Int = 2) throws {
        let package = directory.appendingPathComponent("\(name).deskpal", isDirectory: true)
        var animations: [String: Any] = [:]
        for key in ["idle", "walk", "drag", "fall"] where !skip.contains(key) {
            let count = key == "walk" ? walkFrames : 1
            for i in 0..<count {
                try writePNG(package.appendingPathComponent("sprites/\(key)/\(key)_\(i).png"), size: frameSize)
            }
            animations[key] = ["path": "sprites/\(key)", "fps": fps, "loop": true]
        }
        try writePNG(package.appendingPathComponent("sprites/pose/wave/wave_0.png"), size: frameSize)
        let manifest: [String: Any] = [
            "formatVersion": formatVersion, "id": id, "name": displayName ?? name,
            "spriteSize": ["width": declaredSize, "height": declaredSize],
            "anchor": ["x": anchorX, "y": 0],
            "animations": animations,
            "poses": [["name": "wave", "path": "sprites/pose/wave", "fps": 8, "loop": false]],
        ]
        let data = try JSONSerialization.data(withJSONObject: manifest)
        try data.write(to: package.appendingPathComponent("character.json"))
    }

    private func writePNG(_ url: URL, size: Int) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let context = try XCTUnwrap(CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 1, green: 0.5, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: size / 2, height: size / 2))
        let image = try XCTUnwrap(context.makeImage())
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
    }
}
