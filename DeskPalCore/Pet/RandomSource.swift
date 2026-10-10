/// 乱数を外から渡すためのプロトコル。テストではシード固定の乱数を使う
public protocol RandomSource {
    mutating func next(in range: ClosedRange<Double>) -> Double
}

extension RandomSource {
    /// 確率 p で true
    public mutating func chance(_ p: Double) -> Bool {
        next(in: 0...1) < p
    }
}

public struct SystemRandomSource: RandomSource {
    private var generator = SystemRandomNumberGenerator()
    public init() {}
    public mutating func next(in range: ClosedRange<Double>) -> Double {
        Double.random(in: range, using: &generator)
    }
}

/// SplitMix64。同じシードなら同じ列を返す
public struct SeededRandomSource: RandomSource {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next(in range: ClosedRange<Double>) -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        let unit = Double(z >> 11) * 0x1.0p-53   // [0, 1)
        return range.lowerBound + (range.upperBound - range.lowerBound) * unit
    }
}
