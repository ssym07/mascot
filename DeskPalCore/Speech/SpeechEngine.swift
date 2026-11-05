import Foundation

/// 吹き出しを出すきっかけ
public enum SpeechEvent: Equatable, Sendable {
    /// 登場したとき・キャラを切り替えたとき
    case hello
    /// 待機に入ったとき（独り言）
    case idle
    /// ポーズを取り始めたとき
    case pose(String)
    /// 掴んで動かし始めたとき
    case grab
    /// 動かさずにクリックしたとき
    case poke
    /// 勢いよく投げたとき
    case toss

    /// speech.json の lines のキー
    public var key: String {
        switch self {
        case .hello: return "hello"
        case .idle: return "idle"
        case .pose(let name): return AnimationKey.pose(name)
        case .grab: return "grab"
        case .poke: return "poke"
        case .toss: return "toss"
        }
    }

    /// ユーザーの操作への反応か。反応はクールダウンを無視する
    var isReaction: Bool {
        switch self {
        case .hello, .grab, .poke, .toss: return true
        case .idle, .pose: return false
        }
    }
}

/// 時間帯。独り言のときに、この時間帯の台詞が混ざる
public enum TimeOfDay: String, CaseIterable, Sendable {
    case morning, noon, evening, night

    public init?(hour: Int) {
        switch hour {
        case 5..<10: self = .morning
        case 11..<14: self = .noon
        case 17..<20: self = .evening
        case 22..<24, 0..<5: self = .night
        default: return nil
        }
    }
}

public struct SpeechParams: Equatable, Sendable {
    public var chatterProbability: Double = 0.3
    public var poseProbability: Double = 0.5
    public var grabProbability: Double = 0.7
    /// 独り言のときに時間帯の台詞を選ぶ確率（その時間帯の台詞があるときだけ）
    public var timeOfDayProbability: Double = 0.4
    public var cooldown: TimeInterval = 20

    public init() {}

    public func applying(_ lines: SpeechLines) -> SpeechParams {
        var p = self
        if let v = lines.chatterProbability { p.chatterProbability = v }
        if let v = lines.cooldown { p.cooldown = v }
        return p
    }
}

/// どの台詞をいつ言うかを決める。表示は PetController / SpeechBubble が行う
public struct SpeechEngine {
    public var lines: SpeechLines
    public var params: SpeechParams
    /// 最後に何か言ってからの秒数
    public private(set) var sinceLastLine: TimeInterval
    private var lastLine: String?

    public init(lines: SpeechLines, params: SpeechParams = SpeechParams()) {
        self.lines = lines
        self.params = params.applying(lines)
        sinceLastLine = .infinity
    }

    public mutating func advance(dt: TimeInterval) {
        sinceLastLine += dt
    }

    /// event のときに言う台詞。言わないときは nil
    public mutating func line<R: RandomSource>(for event: SpeechEvent, hour: Int, rng: inout R) -> String? {
        if !event.isReaction, sinceLastLine < params.cooldown { return nil }
        guard rng.chance(probability(of: event)) else { return nil }

        var pool = lines.lines[event.key] ?? []
        if event == .idle, let time = TimeOfDay(hour: hour),
           let timeLines = lines.lines[time.rawValue], !timeLines.isEmpty,
           pool.isEmpty || rng.chance(params.timeOfDayProbability) {
            pool = timeLines
        }
        // 同じ台詞が続かないようにする
        if pool.count > 1, let lastLine { pool.removeAll { $0 == lastLine } }
        guard !pool.isEmpty else { return nil }

        let index = min(Int(rng.next(in: 0...Double(pool.count))), pool.count - 1)
        let line = pool[index]
        lastLine = line
        sinceLastLine = 0
        return line
    }

    private func probability(of event: SpeechEvent) -> Double {
        switch event {
        case .hello, .poke, .toss: return 1
        case .grab: return params.grabProbability
        case .idle: return params.chatterProbability
        case .pose: return params.poseProbability
        }
    }

    /// 吹き出しを出しておく秒数。長い台詞ほど長く出す
    public static func displayDuration(for text: String) -> TimeInterval {
        min(6, max(2.2, 1.5 + Double(text.count) * 0.13))
    }
}
