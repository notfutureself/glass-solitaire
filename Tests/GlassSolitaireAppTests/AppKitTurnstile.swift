import Foundation
import Testing

/// Window and image tests share AppKit. An `await` on the main actor lets the next test in,
/// so each of them takes this turnstile before it touches a window or a renderer.
@MainActor
enum AppKitTurnstile {
    private static var held = false
    private static var waiters: [CheckedContinuation<Void, Never>] = []

    static func enter() async {
        if !held {
            held = true
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    static func leave() {
        if let next = waiters.first {
            waiters.removeFirst()
            // Resume on a later turn so the next test does not run inside this one's cleanup.
            DispatchQueue.main.async {
                next.resume()
            }
        } else {
            held = false
        }
    }
}
