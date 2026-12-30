import AppKit
import Foundation
import Observation
import SwiftUI
import GlassSolitaireEngine

/// One HTTP answer from the releases endpoint.
struct UpdateHTTPResponse: Sendable {
    var statusCode: Int
    var data: Data
}

typealias UpdateFetcher = @Sendable (URLRequest) async throws -> UpdateHTTPResponse

/// Checks GitHub Releases for a newer Glass Solitaire, for direct-download (`.dmg`) builds only.
///
/// - The automatic check runs once in the background after launch, only when the build is a
///   direct download and `automaticUpdateChecksEnabled` is on. Every failure (offline, timeout,
///   rate limit, HTTP error, unreadable JSON) is silent.
/// - **Check for Updates…** in the Glass Solitaire menu runs a manual check and reports the result.
/// - Mac App Store builds never check: see `AppDistribution.detect`.
@MainActor
@Observable
final class ReleaseUpdateChecker {
    /// The newer release to show in the non-modal notice. nil hides the notice.
    private(set) var notice: AvailableRelease?
    private(set) var isChecking = false
    /// Outcome of the latest finished check, for tests and diagnostics.
    private(set) var lastOutcome: UpdateCheckOutcome?

    @ObservationIgnored let distribution: AppDistribution
    @ObservationIgnored private let fetch: UpdateFetcher
    @ObservationIgnored private let currentVersion: String
    /// The version this build reports, used in the up-to-date alert.
    var installedVersion: String { currentVersion }
    @ObservationIgnored private weak var model: AppModel?

    var isSupported: Bool { distribution.allowsUpdateChecks }

    init(
        model: AppModel,
        distribution: AppDistribution = AppDistribution.detect(),
        currentVersion: String? = nil,
        fetch: @escaping UpdateFetcher = ReleaseUpdateChecker.liveFetch
    ) {
        self.model = model
        self.distribution = distribution
        self.currentVersion = currentVersion
            ?? (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
            ?? "0"
        self.fetch = fetch
    }

    static let liveFetch: UpdateFetcher = { request in
        #if APP_STORE
        // Mac App Store builds never reach GitHub: the store updates the app. The network
        // request is compiled out, so the Release-MAS binary carries no URLSession call.
        _ = request
        throw URLError(.unsupportedURL)
        #else
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 20
        configuration.waitsForConnectivity = false
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        return UpdateHTTPResponse(statusCode: status, data: data)
        #endif
    }

    static func makeRequest(version: String) -> URLRequest {
        var request = URLRequest(url: ReleaseUpdatePolicy.latestReleaseURL)
        request.httpMethod = "GET"
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue(ReleaseUpdatePolicy.userAgent(version: version), forHTTPHeaderField: "User-Agent")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return request
    }

    /// Background check at launch. Never shows an error.
    func checkAutomatically() async {
        guard isSupported, let model, model.profile.automaticUpdateChecksEnabled else {
            lastOutcome = .disabled
            return
        }
        guard !WhatsNewRelease.isRunningTests || fetchIsInjectedForTests else { return }
        let outcome = await run(manual: false)
        if case .updateAvailable(let release, let show) = outcome, show {
            notice = release
        }
    }

    /// Set by tests that inject a fetcher, so the automatic check can run inside the test host.
    @ObservationIgnored var fetchIsInjectedForTests = false

    /// **Check for Updates…**. Returns the outcome so the caller can tell the player.
    @discardableResult
    func checkManually() async -> UpdateCheckOutcome {
        let outcome = await run(manual: true)
        if case .updateAvailable(let release, _) = outcome {
            notice = release
        }
        return outcome
    }

    private func run(manual: Bool) async -> UpdateCheckOutcome {
        guard isSupported else {
            lastOutcome = .disabled
            return .disabled
        }
        guard let model else { return .failed }
        isChecking = true
        defer { isChecking = false }
        var status: Int?
        var data: Data?
        do {
            let response = try await fetch(Self.makeRequest(version: currentVersion))
            status = response.statusCode
            data = response.data
        } catch {
            status = nil
        }
        let outcome = ReleaseUpdatePolicy.evaluate(
            statusCode: status,
            data: data,
            currentVersion: currentVersion,
            skippedVersion: model.profile.skippedUpdateVersion,
            automaticChecksEnabled: model.profile.automaticUpdateChecksEnabled,
            manual: manual,
            distributionAllowsChecks: isSupported
        )
        lastOutcome = outcome
        return outcome
    }

    /// Opens the release page in the default browser and hides the notice.
    func downloadUpdate() {
        guard let notice else { return }
        NSWorkspace.shared.open(ReleaseUpdatePolicy.safePageURL(notice.pageURL))
        self.notice = nil
    }

    /// Remembers this version as skipped and hides the notice.
    func skipNoticedVersion() {
        guard let notice else { return }
        model?.setSkippedUpdateVersion(notice.version)
        self.notice = nil
    }

    /// Hides the notice until the next launch or manual check.
    func dismissNotice() {
        notice = nil
    }
}

/// Subtle, non-modal update notice at the top of the game window.
struct UpdateNoticeBanner: View {
    @Bindable var model: AppModel

    var body: some View {
        if let checker = model.updateChecker, let release = checker.notice {
            HStack(spacing: 12) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.blue)
                    .accessibilityHidden(true)
                Text(StringCatalog.updateText("update.notice.title", model.catalogLanguage, version: release.version))
                    .font(.headline)
                    .lineLimit(2)
                Spacer(minLength: 12)
                Button(model.text("update.skip")) { checker.skipNoticedVersion() }
                Button(model.text("update.later")) { checker.dismissNotice() }
                Button(model.text("update.download")) { checker.downloadUpdate() }
                    .buttonStyle(.borderedProminent)
            }
            .controlSize(.regular)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(.separator, lineWidth: 0.5)
            )
            .shadow(color: .black.opacity(0.18), radius: 10, y: 3)
            .frame(maxWidth: 680)
            .padding(.top, 14)
            .padding(.horizontal, 16)
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("update.notice")
        }
    }
}


@MainActor
private func checkerVersion(_ model: AppModel) -> String {
    model.updateChecker?.installedVersion
        ?? (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        ?? WhatsNewRelease.currentID
}

/// Centered result of **Check for Updates…**, shown as a sheet instead of a left-aligned NSAlert.
struct UpdateCheckResultSheet: View {
    @Bindable var model: AppModel
    let outcome: UpdateCheckOutcome

    var body: some View {
        VStack(alignment: .center, spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 56, height: 56)
                .accessibilityHidden(true)
            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color(nsColor: .labelColor))
            Text(message)
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                .fixedSize(horizontal: false, vertical: true)
            buttons
                .padding(.top, 4)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 24)
        .frame(width: 300)
        .accessibilityIdentifier("update.result")
    }

    @ViewBuilder
    private var buttons: some View {
        if case .updateAvailable = outcome {
            HStack(spacing: 10) {
                Button(model.text("update.later")) { model.updateCheckResult = nil }
                    .keyboardShortcut(.cancelAction)
                Button(model.text("update.download")) {
                    if case .updateAvailable(let release, _) = outcome {
                        NSWorkspace.shared.open(ReleaseUpdatePolicy.safePageURL(release.pageURL))
                        model.updateChecker?.dismissNotice()
                    }
                    model.updateCheckResult = nil
                }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
            }
        } else {
            Button(model.text("stats.done")) { model.updateCheckResult = nil }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
                .background {
                    Button("") { model.updateCheckResult = nil }
                        .keyboardShortcut(.cancelAction)
                        .opacity(0)
                        .accessibilityHidden(true)
                }
        }
    }

    private var title: String {
        switch outcome {
        case .updateAvailable(let release, _):
            return StringCatalog.updateText("update.available.title", model.catalogLanguage, version: release.version)
        case .upToDate:
            return model.text("update.upToDate.title")
        case .failed, .disabled:
            return model.text("update.failed.title")
        }
    }

    private var message: String {
        switch outcome {
        case .updateAvailable:
            return model.text("update.available.message")
        case .upToDate:
            return StringCatalog.updateText(
                "update.upToDate.message",
                model.catalogLanguage,
                version: checkerVersion(model)
            )
        case .failed, .disabled:
            return model.text("update.failed.message")
        }
    }
}
