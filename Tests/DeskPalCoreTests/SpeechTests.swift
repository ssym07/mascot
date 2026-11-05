import Foundation
import XCTest
@testable import DeskPalCore

/// 常に同じ値を返す乱数（確率の判定を必ず通す／必ず落とすため）
private struct FixedRandom: RandomSource {
    var unit: Double
    mutating func next(in range: ClosedRange<Double>) -> Double {
        range.lowerBound + (range.upperBound - range.lowerBound) * unit
    }
}

final class SpeechTests: XCTestCase {
    private let noon = 12, afternoon = 15

    func testDecodesWithOptionalKeys() throws {
        let lines = try JSONDecoder().decode(SpeechLines.self, from: Data(#"{ "lines": { "idle": ["a"] } }"#.utf8))
        XCTAssertEqual(lines.lines["idle"], ["a"])
        XCTAssertNil(lines.chatterProbability)
        XCTAssertTrue(try JSONDecoder().decode(SpeechLines.self, from: Data("{}".utf8)).isEmpty)
    }

    func testReactionsIgnoreCooldownButChatterWaits() {
        var engine = SpeechEngine(lines: SpeechLines(lines: ["idle": ["ひま"], "poke": ["なに？"]], cooldown: 10))
        var rng = FixedRandom(unit: 0)
        XCTAssertEqual(engine.line(for: .idle, hour: afternoon, rng: &rng), "ひま")
        XCTAssertNil(engine.line(for: .idle, hour: afternoon, rng: &rng), "クールダウン中")
        XCTAssertEqual(engine.line(for: .poke, hour: afternoon, rng: &rng), "なに？")
        engine.advance(dt: 10)
        XCTAssertEqual(engine.line(for: .idle, hour: afternoon, rng: &rng), "ひま")
    }

    func testChatterProbabilityZeroNeverSpeaks() {
        var engine = SpeechEngine(lines: SpeechLines(lines: ["idle": ["ひま"]], chatterProbability: 0))
        var rng = FixedRandom(unit: 0)
        XCTAssertNil(engine.line(for: .idle, hour: afternoon, rng: &rng))
    }

    func testDoesNotRepeatTheSameLine() {
        var engine = SpeechEngine(lines: SpeechLines(lines: ["poke": ["a", "b"]]))
        var rng = FixedRandom(unit: 0)
        XCTAssertEqual(engine.line(for: .poke, hour: afternoon, rng: &rng), "a")
        XCTAssertEqual(engine.line(for: .poke, hour: afternoon, rng: &rng), "b")
        XCTAssertEqual(engine.line(for: .poke, hour: afternoon, rng: &rng), "a")
    }

    func testIdleUsesTimeOfDayLines() {
        var engine = SpeechEngine(lines: SpeechLines(lines: ["idle": ["ひま"], "noon": ["おひる！"]], cooldown: 0))
        var rng = FixedRandom(unit: 0)
        XCTAssertEqual(engine.line(for: .idle, hour: noon, rng: &rng), "おひる！")
        XCTAssertEqual(engine.line(for: .idle, hour: afternoon, rng: &rng), "ひま")
    }

    func testMissingKeyIsSilent() {
        var engine = SpeechEngine(lines: SpeechLines(lines: ["idle": ["ひま"]]))
        var rng = FixedRandom(unit: 0)
        XCTAssertNil(engine.line(for: .pose("sit"), hour: afternoon, rng: &rng))
        XCTAssertNil(engine.line(for: .toss, hour: afternoon, rng: &rng))
    }

    func testTimeOfDayBuckets() {
        XCTAssertEqual(TimeOfDay(hour: 7), .morning)
        XCTAssertEqual(TimeOfDay(hour: 12), .noon)
        XCTAssertEqual(TimeOfDay(hour: 18), .evening)
        XCTAssertEqual(TimeOfDay(hour: 2), .night)
        XCTAssertNil(TimeOfDay(hour: 15))
    }

    func testBrokenSpeechFileIsReportedButNotFatal() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        XCTAssertNil(SpeechLines.load(packageURL: dir).error, "ファイルがなければエラーにしない")
        try Data("{ \"lines\": ".utf8).write(to: dir.appendingPathComponent("speech.json"))
        let result = SpeechLines.load(packageURL: dir)
        XCTAssertTrue(result.lines.isEmpty)
        XCTAssertNotNil(result.error)
    }

    /// 同梱キャラの speech.json が読めて、ポーズの台詞のキーが実在するポーズを指しているか（打ち間違いの検出）
    func testBundledSpeechFilesMatchPoses() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let directory = root.appendingPathComponent("DeskPal/Resources/Characters")
        let knownKeys = Set(["hello", "idle", "grab", "poke", "toss"] + TimeOfDay.allCases.map(\.rawValue))
        for packageURL in CharacterRepository.packageURLs(in: directory) {
            guard FileManager.default.fileExists(atPath: packageURL.appendingPathComponent("speech.json").path) else { continue }
            let name = packageURL.lastPathComponent
            let speech = SpeechLines.load(packageURL: packageURL)
            XCTAssertNil(speech.error, name)
            XCTAssertFalse(speech.lines.isEmpty, name)
            let manifest = try CharacterRepository.validate(packageURL: packageURL)
            let poseKeys = Set((manifest.poses ?? []).map { AnimationKey.pose($0.name) })
            for key in speech.lines.lines.keys {
                XCTAssertTrue(knownKeys.contains(key) || poseKeys.contains(key), "\(name): 未知のキー \(key)")
            }
        }
    }
}
