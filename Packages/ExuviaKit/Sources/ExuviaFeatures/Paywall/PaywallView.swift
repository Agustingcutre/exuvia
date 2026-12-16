import SwiftUI
import StoreKit
import ExuviaCore
import ExuviaDesign

/// EXUVIA PLUS. Calm, honest and easy to leave:
/// - the close button is always visible and the same size as everything else;
/// - prices come from the App Store (`displayPrice`), never hard-coded;
/// - what stays free is stated as clearly as what is paid;
/// - no countdowns, no fake discounts, no pre-selected trick plans.
struct PaywallView: View {
    let source: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var selectedId: String = StoreService.annualId

    var body: some View {
        let store = model.storeService
        ExScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                HStack {
                    Spacer()
                    IconButton("xmark", label: L("common.close")) { dismiss() }
                }
                VStack(alignment: .leading, spacing: Space.s) {
                    ExuviaMark().frame(width: 44, height: 44)
                    Eyebrow("EXUVIA PLUS", color: Palette.accent)
                    Text(L("paywall.title")).textStyle(.hero).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
                    Text(L("paywall.subtitle")).textStyle(.body).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(L("paywall.includes"))
                    feature(L("paywall.feature.library"))
                    feature(L("paywall.feature.programs"))
                    feature(L("paywall.feature.generator"))
                    feature(L("paywall.feature.reports"))
                }

                VStack(alignment: .leading, spacing: Space.s) {
                    Eyebrow(L("paywall.free"))
                    Text(L("paywall.free.body")).textStyle(.callout).foregroundStyle(Palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }

                products(store)

                Text(L("paywall.legal")).textStyle(.caption).foregroundStyle(Palette.inkTertiary).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: Space.l) {
                    Link(L("paywall.terms"), destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                    Link(L("paywall.privacy"), destination: URL(string: "https://exuvia.app/privacy")!)
                }
                .font(.footnote)
                .foregroundStyle(Palette.inkSecondary)
            }
            .padding(Space.margin)
            .padding(.bottom, Space.xxl)
        }
        .exScreenBackground()
        .onAppear {
            model.track(.paywallViewed(source: source))
            if let store, store.products.isEmpty { Task { await store.loadProducts() } }
        }
        .onChange(of: model.isPlus) { _, plus in if plus { dismiss() } }
    }

    private func feature(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            Circle().fill(Palette.accent).frame(width: 5, height: 5).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
            Text(text).textStyle(.body).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func products(_ store: StoreService?) -> some View {
        if let store {
            VStack(spacing: Space.s) {
                if store.products.isEmpty {
                    if store.state == .loading {
                        LoadingSeed().frame(maxWidth: .infinity).padding()
                    } else {
                        NoticeBanner(systemImage: "info.circle", text: L("paywall.unavailable"))
                    }
                } else {
                    ForEach(store.products, id: \.id) { product in
                        planRow(product, selected: selectedId == product.id)
                    }
                    Button {
                        guard let product = store.products.first(where: { $0.id == selectedId }) ?? store.products.first else { return }
                        Task { await store.purchase(product) }
                    } label: {
                        if store.state == .purchasing { ProgressView().tint(Palette.onAccent) } else { Text(L("paywall.continue")) }
                    }
                    .buttonStyle(.exPrimary)
                    .disabled(store.state == .purchasing)
                }
                statusText(store.state)
                Button(L("paywall.restore")) { Task { await store.restore() } }.buttonStyle(.exQuiet)
            }
        } else {
            NoticeBanner(systemImage: "info.circle", text: L("paywall.unavailable"))
        }
    }

    private func planRow(_ product: Product, selected: Bool) -> some View {
        let annual = product.id == StoreService.annualId
        return Button { selectedId = product.id } label: {
            HStack(spacing: Space.m) {
                Circle()
                    .strokeBorder(selected ? Palette.accent : Palette.hairlineStrong, lineWidth: selected ? 6 : 1.5)
                    .frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(annual ? L("paywall.annual") : L("paywall.monthly")).textStyle(.headline).foregroundStyle(Palette.ink)
                    if let intro = product.subscription?.introductoryOffer, intro.paymentMode == .freeTrial {
                        Text(L("paywall.trial", intro.period.value)).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
                    }
                }
                Spacer()
                Text(product.displayPrice + (annual ? L("paywall.perYear") : L("paywall.perMonth")))
                    .textStyle(.callout).monospacedDigit().foregroundStyle(Palette.ink)
            }
            .padding(Space.m)
            .background(RoundedRectangle(cornerRadius: Radius.m, style: .continuous).fill(Palette.surface))
            .overlay(RoundedRectangle(cornerRadius: Radius.m, style: .continuous).strokeBorder(selected ? Palette.accent : Palette.hairline, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder private func statusText(_ state: PurchaseState) -> some View {
        switch state {
        case .pending: Text(L("paywall.pending")).textStyle(.caption).foregroundStyle(Palette.inkSecondary)
        case .failed: Text(L("paywall.failed")).textStyle(.caption).foregroundStyle(Palette.warning)
        case .restored: Text(L("paywall.restored")).textStyle(.caption).foregroundStyle(Palette.accent)
        default: EmptyView()
        }
    }
}
