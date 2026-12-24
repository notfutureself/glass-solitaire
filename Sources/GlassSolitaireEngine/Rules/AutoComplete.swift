import Foundation

/// Repeatedly applies safe automatic moves.
///
/// A move is safe when its hint score is at least `HintEngine.safeFoundationScore`.
/// Games assign that score only to foundation builds that cannot strand a card
/// the tableau still needs (see `RulePrimitives.isSafeFoundationMove`). Spider suit
/// removal and other forced clears use the same threshold.
public enum AutoComplete {
    public static func collect(limit: Int = 400, next: () -> Move?) -> [Move] {
        var performed: [Move] = []
        performed.reserveCapacity(min(limit, 64))
        while performed.count < limit {
            guard let move = next() else { break }
            performed.append(move)
        }
        return performed
    }
}
