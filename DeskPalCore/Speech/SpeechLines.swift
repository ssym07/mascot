import Foundation

/// キャラパッケージの `speech.json`（任意）。character.json はスプライト生成スクリプトが書き直すので、台詞は別ファイルに置く。
///
/// ```json
/// {
///   "chatterProbability": 0.3,
///   "lines": {
///     "hello": ["やっほー！"],
///     "idle": ["ひまだなぁ"],
///     "pose.sit": ["よいしょ"],
///     "grab": ["わわっ"], "poke": ["なあに？"], "toss": ["きゃー！"],
///     "morning": ["おはよう！"], "noon": [...], "evening": [...], "night": [...]
///   }
/// }
/// ```
public struct SpeechLines: Codable, Equatable, Sendable {
    /// キー（SpeechEvent.key か TimeOfDay の rawValue）ごとの台詞
    public var lines: [String: [String]]
    /// 待機に入ったときに独り言を言う確率
    public var chatterProbability: Double?
    /// 独り言・ポーズの台詞を言ってから、次の独り言までの最短の秒数
    public var cooldown: Double?

    public init(lines: [String: [String]] = [:], chatterProbability: Double? = nil, cooldown: Double? = nil) {
        self.lines = lines
        self.chatterProbability = chatterProbability
        self.cooldown = cooldown
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        lines = try container.decodeIfPresent([String: [String]].self, forKey: .lines) ?? [:]
        chatterProbability = try container.decodeIfPresent(Double.self, forKey: .chatterProbability)
        cooldown = try container.decodeIfPresent(Double.self, forKey: .cooldown)
    }

    public var isEmpty: Bool { lines.values.allSatisfy(\.isEmpty) }

    /// パッケージの speech.json を読む。ファイルがなければ空。壊れていれば空とエラーの説明を返す（キャラ自体は表示する）
    public static func load(packageURL: URL) -> (lines: SpeechLines, error: String?) {
        let url = packageURL.appendingPathComponent("speech.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return (SpeechLines(), nil) }
        do {
            return (try JSONDecoder().decode(SpeechLines.self, from: Data(contentsOf: url)), nil)
        } catch {
            return (SpeechLines(), "speech.json を読めません: \(error)")
        }
    }
}
