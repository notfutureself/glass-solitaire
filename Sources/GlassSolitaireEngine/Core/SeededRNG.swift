import Foundation

/// Deterministic pseudo-random generator for numbered deals.
///
/// The generator is xorshift64* (Marsaglia). A deal number maps straight to the seed,
/// so deal N is the same sequence on every machine and every launch. This is the
/// Glass Solitaire's own deterministic numbering; it is independent of other solitaire apps.
public struct SeededRNG: Sendable, Equatable {
    private var state: UInt64

    public init(seed: UInt64) {
        // A zero state would stick at zero. Mix it once so deal 0 is still well defined.
        if seed == 0 {
            state = 0x9E37_79B9_7F4A_7C15
        } else {
            state = seed
        }
    }

    public mutating func next() -> UInt64 {
        var x = state
        x ^= x >> 12
        x ^= x << 25
        x ^= x >> 27
        state = x
        return x &* 0x2545_F491_4F6C_DD1D
    }

    /// Uniform integer in `0..<upper`. `upper` must be positive.
    public mutating func nextInt(upper: Int) -> Int {
        precondition(upper > 0, "upper bound must be positive")
        return Int(next() % UInt64(upper))
    }

    public mutating func shuffle<T>(_ items: inout [T]) {
        guard items.count > 1 else { return }
        for index in stride(from: items.count - 1, through: 1, by: -1) {
            let swap = nextInt(upper: index + 1)
            if swap != index {
                items.swapAt(index, swap)
            }
        }
    }
}
