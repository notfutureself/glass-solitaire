import QuartzCore
import SwiftUI
import GlassSolitaireEngine

/// Pro FPS HUD: a compact monospaced Liquid Glass pill in the bottom-trailing corner of the table.
///
/// Shown only while the preference is on. While shown, it refreshes its text 4 times a second
/// from the telemetry collected by the Metal renderer; it never asks for a frame, ignores
/// clicks and drags, and VoiceOver reads it as one static label with the current value.
struct FPSHUDOverlay: View {
    var model: AppModel
    @State private var reading: FPSHUDReading = .idle

    var body: some View {
        let language = model.catalogLanguage
        Text(FPSHUDFormatter.text(for: reading, language: language))
            .font(.system(.callout, design: .monospaced).weight(.medium))
            .monospacedDigit()
            .foregroundStyle(.primary)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .glassEffect(.regular, in: Capsule())
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.text("hud.fps.accessibility.label"))
            .accessibilityValue(FPSHUDFormatter.accessibilityValue(for: reading, language: language))
            .task {
                while !Task.isCancelled {
                    let next = FrameTelemetry.shared.reading(at: CACurrentMediaTime())
                    if next != reading { reading = next }
                    try? await Task.sleep(for: .milliseconds(Int(FrameTelemetry.refreshInterval * 1000)))
                }
            }
    }
}
