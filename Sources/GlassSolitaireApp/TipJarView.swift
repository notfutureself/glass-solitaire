import SwiftUI

/// Privacy Policy link shown in About, in every build.
struct PrivacyPolicyLink: View {
    @Bindable var model: AppModel

    var body: some View {
        Link(model.text("about.privacy"), destination: TipJarProducts.privacyPolicyURL)
            .accessibilityIdentifier("about.privacy")
    }
}

#if APP_STORE
import StoreKit

/// "Support Development" section of About in the Mac App Store build: three optional tips.
struct TipJarSection: View {
    @Bindable var model: AppModel
    @State private var store = TipJarStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(model.text("tip.title"))
                .font(.headline)
            Text(model.text("tip.body"))
                .fixedSize(horizontal: false, vertical: true)
            switch store.loadState {
            case .idle, .loading:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(model.text("tip.loading"))
                        .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                }
            case .unavailable:
                HStack(spacing: 8) {
                    Text(model.text("tip.unavailable"))
                        .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                        .fixedSize(horizontal: false, vertical: true)
                    Button(model.text("tip.retry")) {
                        Task { await store.load() }
                    }
                }
            case .loaded:
                VStack(spacing: 6) {
                    ForEach(store.products, id: \.id) { product in
                        ProductView(product)
                            .productViewStyle(.compact)
                            .disabled(store.tipState == .purchasing)
                    }
                }
                .onInAppPurchaseCompletion { _, result in
                    await store.handle(completion: result)
                }
            }
            statusText
        }
        .task {
            if store.loadState == .idle || store.loadState == .unavailable {
                await store.load()
            }
        }
        .accessibilityIdentifier("about.tipjar")
    }

    @ViewBuilder private var statusText: some View {
        switch store.tipState {
        case .thanked:
            Label(model.text("tip.thanks"), systemImage: "heart.fill")
                .foregroundStyle(Color(nsColor: .labelColor))
        case .pending:
            Text(model.text("tip.pending"))
                .foregroundStyle(Color(nsColor: .secondaryLabelColor))
        case .failed:
            Text(model.text("tip.failed"))
                .foregroundStyle(Color(nsColor: .secondaryLabelColor))
        case .none, .purchasing:
            EmptyView()
        }
    }
}
#endif
