import SwiftUI
import AppKit
import GlassSolitaireEngine

/// Sources that suggested the solver. The citations stay with the papers. The note around them is translated.
private struct SolverCredit: Identifiable {
    var id: String
    var urls: [URL]

    static let all: [SolverCredit] = [
        SolverCredit(id: "about.jair", urls: [URL(string: "https://www.jair.org/index.php/jair/article/view/17167")!]),
        SolverCredit(id: "about.dealbreaker", urls: [URL(string: "https://github.com/aceshighlabs/dealbreaker")!]),
        SolverCredit(id: "about.fcsolve", urls: [
            URL(string: "https://fc-solve.shlomifish.org/")!,
            URL(string: "https://www.shlomifish.org/open-source/projects/black-hole-solitaire-solver/")!
        ]),
        SolverCredit(id: "about.woods", urls: [URL(string: "https://fc-solve.shlomifish.org/don_woods.html")!]),
        SolverCredit(id: "about.complexity", urls: [URL(string: "https://dl.acm.org/doi/10.1016/j.tcs.2009.08.027")!])
    ]
}

/// PySolFC and the original PySol / PySolFC authors.
private enum OriginalProject {
    static let pySolFCRepository = URL(string: "https://github.com/shlomif/PySolFC")!
    static let homepage = URL(string: "https://pysolfc.sourceforge.io/")!

    static let authorsAsWritten = """
    Main Authors

    Markus Franz Xaver Johannes Oberhumer (https://www.oberhumer.com/) — Author of PySol
    T. Kirk — Author of Ultrasol
    Skomoroh (https://sourceforge.net/u/skomoroh/profile/) — Author of PySolFC
    Brian Lenihan (https://sourceforge.net/u/brianl/profile/) — macOS package maintainer
    Shlomi Fish (https://www.shlomifish.org/) — Continued PySolFC maintenance, port to Python 3, test suite. He places all his changes under the Expat license.
    lufebe16 (https://github.com/lufebe16) — Added the Kivy toolkit and all the Android app related code and build procedures.
    Roderik Ploszek (https://github.com/Programator2) — Fixes and enhancements
    Joe R. (https://github.com/joeraz) — Many new games and continued PySolFC maintenance and development.

    Games contributors

    Mark Andrews
    Galen Brooks <galen@nine.com>
    Andrew Csillag <drew@thecsillags.com>
    Michael Foord
    Matthew Hohlfeld <hohlfeld@cs.ucsd.edu>
    Nicola Larosa
    John Stoneham <obijohn99@aol.com>
    David Svoboda <svoboda@users.sourceforge.net>

    Translations

    PySolFC on Weblate (https://hosted.weblate.org/projects/pysolfc/)
    Holger Schäkel <Holger@Schaekel-row.de> (de)
    Jerzy Trzeciak <artusek@wp.pl> (pl)
    """
}

enum AboutTab: Hashable {
    case credits
    case privacy
    case algorithms
    case support
}

struct AboutSheet: View {
    @Bindable var model: AppModel

    /// The visible app name shown in the About header.
    private var appName: String { model.text("app.title") }

    private var versionLine: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        return String(format: model.text("about.version"), short)
    }

    /// One independently scrolling About tab. An inactive tab stays alive, so it keeps its
    /// scroll position, but it is invisible, ignores clicks and stays out of keyboard focus.
    /// SwiftUI's `accessibilityHidden` on the `ScrollView` does not reach the AppKit scroll
    /// view, so `ScrollAccessibilityVisibility` marks that scroll view for VoiceOver.
    @ViewBuilder
    private func aboutTabScroll<Content: View>(
        visible: Bool,
        marker: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        ScrollView {
            content()
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(ScrollAccessibilityVisibility(hidden: !visible))
        }
        .background(FrameMarker(name: marker))
        .opacity(visible ? 1 : 0)
        .allowsHitTesting(visible)
        .accessibilityHidden(!visible)
        .disabled(!visible)
    }

    var body: some View {
        // No title bar on the sheet: the logo, the name, and the version are the header,
        // and OK sits at the bottom right.
        VStack(spacing: 0) {
                VStack(spacing: 6) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 96, height: 96)
                        .accessibilityHidden(true)
                    Text(appName)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(Color(nsColor: .labelColor))
                    Text(versionLine)
                        .font(.callout)
                        .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                }
                .padding(.top, 18)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity)
                Picker("", selection: $model.aboutTab) {
                    Text(model.text("about.tab.credits")).tag(AboutTab.credits)
                    Text(model.text("about.tab.privacy")).tag(AboutTab.privacy)
                    Text(model.text("about.tab.algorithms")).tag(AboutTab.algorithms)
                    #if GLASS_SOLITAIRE_TIP_JAR
                    Text(model.text("about.tab.support")).tag(AboutTab.support)
                    #endif
                }
                .pickerStyle(.segmented)
                .controlSize(.large)
                .labelsHidden()
                .onAppear { model.aboutTab = .credits }
                // Wide enough for Créditos | Privacidade | Algoritmos | Apoiar with no truncation.
                .frame(width: 460)
                .padding(.bottom, 8)
                .accessibilityIdentifier("about.tabs")
                Divider()
                // Each tab owns its own ScrollView, so switching tabs never carries the other
                // tab's scroll offset over. Both stay alive in a ZStack, so each tab also keeps
                // its own scroll position when the reader comes back to it.
                ZStack {
                    aboutTabScroll(visible: model.aboutTab == .credits, marker: "about.credits") {
                    // One content size everywhere. Sections are told apart by dividers:
                    // the original project first, then what this app added.
                    VStack(alignment: .leading, spacing: 14) {
                        Text(model.text("about.gpl"))
                            .fixedSize(horizontal: false, vertical: true)
                        Divider()
                        Text(model.text("about.original.heading"))
                            .font(.headline)
                        Text(model.text("about.original.intro"))
                            .fixedSize(horizontal: false, vertical: true)
                        Link("https://github.com/shlomif/PySolFC", destination: OriginalProject.pySolFCRepository)
                        Link("https://pysolfc.sourceforge.io/", destination: OriginalProject.homepage)
                        Text(OriginalProject.authorsAsWritten)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                        Divider()
                        Text(model.text("about.cards"))
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                        Divider()
                        Text(model.text("about.graphics"))
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                        Divider()
                        Text(model.text("about.sounds"))
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                        Divider()
                        Text(model.text("about.sqlite"))
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                        Divider()
                        Text(model.text("about.ai"))
                            .fixedSize(horizontal: false, vertical: true)
                        Divider()
                        Text(model.text("about.credits"))
                            .font(.headline)
                        Text(model.text("about.note"))
                            .fixedSize(horizontal: false, vertical: true)
                        ForEach(SolverCredit.all) { credit in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(model.text(credit.id))
                                    .fixedSize(horizontal: false, vertical: true)
                                ForEach(credit.urls, id: \.absoluteString) { url in
                                    Link(url.absoluteString, destination: url)
                                }
                            }
                        }
                    }
                    .font(.body)
                    .foregroundStyle(Color(nsColor: .labelColor))
                    }
                    aboutTabScroll(visible: model.aboutTab == .privacy, marker: "about.privacy") {
                    PrivacyAboutView(model: model)
                    }
                    aboutTabScroll(visible: model.aboutTab == .algorithms, marker: "about.algorithms") {
                    AlgorithmsAboutView(model: model)
                    }
                    #if GLASS_SOLITAIRE_TIP_JAR
                    aboutTabScroll(visible: model.aboutTab == .support, marker: "about.support") {
                    TipJarSection(model: model)
                        .padding(.top, 8)
                    }
                    #endif
                }
            Divider()
            HStack {
                Spacer()
                Button(model.text("stats.done")) { model.showAbout = false }
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("about.done")
                    .background(FrameMarker(name: "about.done"))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(width: 520, height: 600)
    }
}

/// Marks the AppKit scroll view of an About tab as hidden from accessibility while the tab
/// is inactive. The tab stays in the hierarchy, so its scroll position is kept.
private struct ScrollAccessibilityVisibility: NSViewRepresentable {
    var hidden: Bool

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        view.setAccessibilityElement(false)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        let hidden = hidden
        // The scroll view exists only after this update lays out, so mark it on the next turn.
        DispatchQueue.main.async {
            Self.enclosingScrollView(of: view)?.setAccessibilityHidden(hidden)
        }
    }

    static func enclosingScrollView(of view: NSView) -> NSScrollView? {
        var current = view.superview
        while let candidate = current {
            if let scroll = candidate as? NSScrollView { return scroll }
            current = candidate.superview
        }
        return nil
    }
}

/// Privacy tab: a short local-only summary and a link to the full policy.
private struct PrivacyAboutView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Group {
                Text(model.text("about.privacy.local"))
                    .fixedSize(horizontal: false, vertical: true)
                Text(model.text("about.privacy.diagnostics"))
                    .fixedSize(horizontal: false, vertical: true)
                #if GLASS_SOLITAIRE_TIP_JAR
                Text(model.text("about.privacy.tips"))
                    .fixedSize(horizontal: false, vertical: true)
                #endif
            }
            .foregroundStyle(Color(nsColor: .labelColor))
            Link(destination: TipJarProducts.privacyPolicyURL) {
                Label(model.text("about.privacy.read"), systemImage: "arrow.up.right.square")
            }
            .foregroundStyle(.tint)
            .accessibilityIdentifier("about.privacy")
            .padding(.top, 4)
        }
        .font(.body)
        .textSelection(.enabled)
    }
}

/// The nerd tab: how the app's solver searches, and how the separate heuristic script searches.
private struct AlgorithmsAboutView: View {
    @Bindable var model: AppModel
    /// The Spider solver whose multi-phase guided search suggested the separate heuristic script.
    static let oxyFlowSpiderSolver = URL(string: "https://github.com/beoArcha/oXyFlow.Solitaire/pull/250")!

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            paragraph("about.algo.intro")
            heading("about.algo.solver.heading")
            paragraph("about.algo.solver.p1")
            paragraph("about.algo.solver.p2")
            paragraph("about.algo.solver.p3")
            paragraph("about.algo.solver.p4")
            paragraph("about.algo.solver.p5")
            heading("about.algo.heuristic.heading")
                .padding(.top, 6)
            paragraph("about.algo.heuristic.p1")
            paragraph("about.algo.heuristic.p2")
            paragraph("about.algo.heuristic.p3")
            bullet("about.algo.heuristic.beam")
            bullet("about.algo.heuristic.bestfirst")
            paragraph("about.algo.heuristic.p4")
            Divider()
                .padding(.top, 4)
            Text(model.text("about.algo.heuristic.credit"))
                .font(.body)
                .foregroundStyle(Color(nsColor: .labelColor))
                .fixedSize(horizontal: false, vertical: true)
            Link(Self.oxyFlowSpiderSolver.absoluteString, destination: Self.oxyFlowSpiderSolver)
                .font(.body)
            Divider()
                .padding(.top, 4)
            paragraph("about.algo.future")
        }
        .textSelection(.enabled)
    }

    private func heading(_ key: String) -> some View {
        Text(model.text(key))
            .font(.headline)
            .foregroundStyle(Color(nsColor: .labelColor))
    }

    private func paragraph(_ key: String) -> some View {
        Text(model.text(key))
            .font(.body)
            .foregroundStyle(Color(nsColor: .labelColor))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func bullet(_ key: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("•")
            Text(model.text(key))
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.body)
        .foregroundStyle(Color(nsColor: .labelColor))
        .padding(.leading, 8)
    }
}
