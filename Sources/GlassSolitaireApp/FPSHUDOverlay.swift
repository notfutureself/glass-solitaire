import QuartzCore
import SwiftUI
import GlassSolitaireEngine

/// Pro FPS HUD: a compact monospaced Liquid Glass pill in the bottom-trailing corner of the table.
///
/// Shown only while the preference is on. While shown, it refreshes its text 4 times a second
/// from the telemetry collected by the Metal renderer; it never asks for a frame, ignores
/// clicks and drags, and VoiceOver reads it as one static label with the current value.
/// Shared size so the FPS pill and the bottom-left status pill have the same height.
enum BottomPillChrome {
    static let height: CGFloat = 44
}

struct FPSHUDOverlay: View {
    var model: AppModel
    @State private var reading: FPSHUDReading = .idle

    var body: some View {
        let language = model.catalogLanguage
        Text(FPSHUDFormatter.text(for: reading, language: language))
            .font(.system(.callout, design: .rounded).weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(.primary)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 12)
            .frame(height: BottomPillChrome.height)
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

/// Bottom-left controls over the table: a round accent-blue Liquid Glass sidebar button,
/// then the Liquid Glass status capsule with the game name and the live moves, time, pass and score.
struct TableBottomLeadingControls: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            SidebarToggleButton(model: model)
            TableStatusPill(model: model)
        }
        // One marker behind both controls, so the table's pointer router leaves their clicks alone.
        .background { StatusPillHitMarker() }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }
}

/// Standalone round sidebar toggle, the same 44 pt height as the status pill and the FPS pill.
struct SidebarToggleButton: View {
    @Bindable var model: AppModel

    var body: some View {
        Button {
            model.toggleSidebar()
        } label: {
            Image(systemName: "sidebar.leading")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: BottomPillChrome.height, height: BottomPillChrome.height)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(.accentColor).interactive(), in: Circle())
        .help(model.sidebarToggleTitle())
        .accessibilityLabel(model.sidebarToggleTitle())
    }
}

/// Liquid Glass capsule at the bottom-left of the table: the game name,
/// and the live moves, time, pass and score that used to sit in the window toolbar.
struct TableStatusPill: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(model.gameTitle(model.game.metadata))
                .font(.system(.callout, design: .rounded).weight(.semibold))
                .foregroundStyle(.primary)
            Text(model.toolbarStatsSubtitle)
                .font(.system(.caption, design: .rounded))
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
        .padding(.leading, 16)
        .padding(.trailing, 14)
        .frame(height: BottomPillChrome.height)
        .glassEffect(.regular, in: Capsule())
    }
}
