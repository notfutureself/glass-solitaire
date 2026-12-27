import Foundation
import Testing
@testable import GlassSolitaireApp

@Suite struct V112ReviewFixAppTests {
    @Test func solvableSearchIndicatorStates() {
        #expect(SolvableSearchIndicatorState.resolve(running: false, finished: false, cancelled: false, foundDuringSearch: 0) == .idle)
        #expect(SolvableSearchIndicatorState.resolve(running: true, finished: false, cancelled: false, foundDuringSearch: 2) == .searching)
        #expect(SolvableSearchIndicatorState.resolve(running: false, finished: true, cancelled: false, foundDuringSearch: 3) == .finishedFound)
        #expect(SolvableSearchIndicatorState.resolve(running: false, finished: true, cancelled: false, foundDuringSearch: 0) == .finishedEmpty)
        #expect(SolvableSearchIndicatorState.resolve(running: false, finished: true, cancelled: true, foundDuringSearch: 0) == .cancelled)
        #expect(SolvableSearchIndicatorState.resolve(running: false, finished: true, cancelled: true, foundDuringSearch: 4) == .cancelled)
    }
}
