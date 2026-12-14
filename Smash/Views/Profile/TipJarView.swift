import SwiftUI

/// Brand coffee yellow: full strength on dark, a deeper amber on light so it
/// stays legible against white.
nonisolated enum TipStyle {
    static func coffee(isDark: Bool) -> Color {
        isDark
            ? Color(red: 1.0, green: 0.867, blue: 0.0)
            : Color(red: 0.82, green: 0.58, blue: 0.0)
    }
}

/// A small sheet with three one-time tips. Purchases run through Apple's
/// in-app purchase sheet — never an external checkout, as the guidelines
/// require for tipping.
struct TipJarView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(TipJar.self) private var jar
    /// Open tall so all three tiers and the small print are visible at once;
    /// the grabber still lets the player pull it down to medium.
    @State private var detent: PresentationDetent = .large
    @State private var amountText = ""
    @FocusState private var amountFocused: Bool
    @ScaledMetric(relativeTo: .title) private var heroIconSize: CGFloat = 30
    @ScaledMetric(relativeTo: .title) private var unavailableIconSize: CGFloat = 28

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    header

                    if let message = jar.message {
                        banner(message)
                    }

                    if !jar.offers.isEmpty {
                        customAmountCard
                    }
                    offers
                    footer
                }
                .padding(20)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Support Smash")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .task {
            await jar.loadProducts()
            #if DEBUG
            // Screenshot aid: `-tipsAmount` prefills a sample amount so the
            // plan and buy button render without typing in the simulator.
            if CommandLine.arguments.contains("-tipsAmount") {
                amountText = "5"
            }
            #endif
        }
    }

    // MARK: - Pieces

    private var header: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(TipStyle.coffee(isDark: isDark).opacity(0.16))
                    .frame(width: 72, height: 72)
                Image(systemName: "cup.and.heat.waves.fill")
                    .font(.system(size: heroIconSize, weight: .semibold))
                    .foregroundStyle(TipStyle.coffee(isDark: isDark))
            }
            .accessibilityHidden(true)

            Text("Buy the developer a coffee")
                .font(.title2.bold())

            Text("Smash is free, open source and ad-free. If it's earned a coffee, you can leave one here.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private func banner(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: jar.messageIsPositive
                  ? "checkmark.seal.fill"
                  : "exclamationmark.circle.fill")
                .foregroundStyle(jar.messageIsPositive ? SmashColor.winText : SmashColor.warningText)
            Text(text)
                .font(.footnote)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(
            Color(.secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .accessibilityElement(children: .combine)
    }

    /// The amount the player typed, in the store's currency.
    private var enteredAmount: Decimal {
        TipJar.amount(from: amountText)
    }

    private var currentPlan: TipPlan? {
        jar.plan(for: enteredAmount)
    }

    /// First card: type any amount, see the exact charge before buying.
    private var customAmountCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Custom amount")
                .font(.subheadline.weight(.semibold))

            HStack(spacing: 6) {
                Text(jar.currencySymbol)
                    .font(.title3.monospacedDigit())
                    .foregroundStyle(.secondary)
                TextField("0.00", text: $amountText)
                    .keyboardType(.decimalPad)
                    .font(.title3.monospacedDigit())
                    .focused($amountFocused)
                    .accessibilityLabel("Custom tip amount")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                Color(.tertiarySystemFill),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )

            if let plan = currentPlan {
                HStack(spacing: 8) {
                    Text("\(plan.count) × \(plan.tier.title)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Text(plan.totalText)
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                }

                if enteredAmount > plan.total {
                    Text(plan.count == TipJar.maxQuantity
                         ? "Apple caps one tip at \(TipJar.maxQuantity) × \(plan.tier.title) — \(plan.totalText). Repeat for a bigger tip."
                         : "Apple charges fixed prices, so the closest tip is \(plan.totalText).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Button {
                    amountFocused = false
                    Task {
                        let bought = await jar.purchase(plan.tier, quantity: plan.count)
                        if bought { amountText = "" }
                    }
                } label: {
                    HStack(spacing: 8) {
                        if jar.purchasingTier == plan.tier {
                            ProgressView().tint(.black)
                        } else {
                            Image(systemName: "heart.fill")
                        }
                        Text("Leave \(plan.totalText) tip")
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .foregroundStyle(.black)
                    .background(TipStyle.coffee(isDark: isDark), in: Capsule())
                }
                .buttonStyle(PressableStyle())
                .disabled(jar.purchasingTier != nil)
                .accessibilityHint("Buys a one-time tip through the App Store")
            } else if enteredAmount > 0 {
                Text("Minimum tip is \(cheapestPrice).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Enter any amount and we'll match it to the closest total Apple can charge.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(
            Color(.secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
    }

    private var cheapestPrice: String {
        jar.offers.min { $0.unitPrice < $1.unitPrice }?.price ?? ""
    }

    @ViewBuilder
    private var offers: some View {
        if jar.isLoading && jar.offers.isEmpty {
            ProgressView("Loading tips…")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
        } else if jar.isUnavailable {
            unavailableState
        } else {
            VStack(spacing: 10) {
                ForEach(jar.offers) { offer in
                    offerRow(offer)
                }
            }
        }
    }

    private func offerRow(_ offer: TipOffer) -> some View {
        Button {
            Task { await jar.purchase(offer.tier) }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: offer.tier.symbol)
                    .font(.title3)
                    .foregroundStyle(TipStyle.coffee(isDark: isDark))
                    .frame(width: 30)

                VStack(alignment: .leading, spacing: 2) {
                    Text(offer.tier.title)
                        .font(.headline)
                    Text(offer.tier.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                if jar.purchasingTier == offer.tier {
                    ProgressView()
                } else {
                    Text(offer.price)
                        .font(.headline.monospacedDigit())
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .background(
                Color(.secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .disabled(jar.purchasingTier != nil)
        .accessibilityLabel("\(offer.tier.title), \(offer.price)")
        .accessibilityHint("Buys a one-time tip through the App Store")
    }

    private var unavailableState: some View {
        VStack(spacing: 10) {
            Image(systemName: "cup.and.saucer")
                .font(.system(size: unavailableIconSize))
                .foregroundStyle(.secondary)
            Text("Tips aren't available right now")
                .font(.headline)
            Text("Check your connection and try again. The rest of Smash isn't affected.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Try again") {
                Task { await jar.loadProducts() }
            }
            .buttonStyle(.bordered)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    private var footer: some View {
        Text("One-time purchase through your Apple Account. Tips don't unlock features and there's no subscription — Smash stays free and open source either way.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
    }
}
