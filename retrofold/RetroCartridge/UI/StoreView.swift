//
// StoreView.swift
// RetroCartridge
//
// In-hierarchy store overlay: RetroFold Pro, the one non-consumable, with
// its App Store price, what it unlocks, Buy / Restore, and inline errors. When the App
// Store can't be reached it falls back to the catalog prices in
// `ProductIdentifiers` and offers a retry. Hosted by `FullScreenLayout`
// (never as a sheet); only StoreKit's own confirmation sheet is system UI.
//

import StoreKit
import SwiftUI

struct StoreView: View {
    @Environment(AppState.self) private var appState
    @Environment(StoreManager.self) private var storeManager
    @Environment(HapticManager.self) private var hapticManager
    @Environment(PostureManager.self) private var postureManager
    @Environment(\.menuTheme) private var menuTheme

    /// Feedback shown under Restore Purchases after it completes.
    @State private var restoreNote: String?

    var body: some View {
        OverlayPanel(
            title: "CARTRIDGE SHOP",
            subtitle: "CARTRIDGES, SKINS AND UPGRADES",
            onClose: close
        ) {
            VStack(spacing: 16) {
                if storeManager.productsUnavailable {
                    offlineBanner
                        .transition(.opacity)
                }

                if let message = storeManager.errorMessage {
                    errorBanner(message)
                        .transition(.opacity)
                }

                if !storeManager.purchasedProductIDs.contains(ProductIdentifiers.pro) {
                    trialBanner
                }

                ForEach(ProductIdentifiers.displayOrder, id: \.self) { productID in
                    productCard(productID)
                }

                restoreSection
                    .padding(.top, 4)
            }
            .animation(.easeInOut(duration: 0.2), value: storeManager.productsUnavailable)
            .animation(.easeInOut(duration: 0.2), value: storeManager.errorMessage)
        }
        .task {
            if storeManager.products.isEmpty {
                await storeManager.loadProducts()
            }
        }
    }

    private func close() {
        withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
            appState.isStoreVisible = false
            appState.storeHighlight = nil
        }
    }

    // MARK: - Demo

    /// Every Pro cartridge plays 15 minutes a day for free. Someone still inside a free trial started before this
    /// version keeps it until it ends.
    @ViewBuilder
    private var trialBanner: some View {
        if storeManager.isTrialActive {
            banner(
                icon: "hourglass",
                tint: menuTheme.accent,
                title: String(localized: "FREE TRIAL · \(storeManager.trialHoursLeft) H LEFT"),
                message: String(localized: "Everything is unlocked until the trial ends. Get RetroFold Pro to keep playing.")
            ) { EmptyView() }
        } else if let game = storeManager.demoEnded, !storeManager.isPlayable(game) {
            banner(
                icon: "hourglass.bottomhalf.filled",
                tint: RetroPalette.amber,
                title: String(localized: "DEMO OVER FOR TODAY"),
                message: String(localized: "Your 15 minutes of \(game.rawValue) are used up. Come back tomorrow for 15 more, or unlock everything for good.")
            ) { EmptyView() }
        } else {
            banner(
                icon: "gamecontroller.fill",
                tint: menuTheme.accent,
                title: String(localized: "TRY EVERY CARTRIDGE"),
                message: String(localized: "Each Pro cartridge plays free for 15 minutes a day. Tap one below to try it.")
            ) { EmptyView() }
        }
    }

    // MARK: - Banners

    private var offlineBanner: some View {
        banner(
            icon: "wifi.exclamationmark",
            tint: RetroPalette.amber,
            title: String(localized: "APP STORE UNAVAILABLE"),
            message: String(localized: "Showing standard prices. Check your connection and try again.")
        ) {
            Button {
                Task { await storeManager.loadProducts() }
            } label: {
                if storeManager.isLoading {
                    ProgressView()
                        .tint(RetroPalette.amber)
                        .frame(width: 76, height: 34)
                } else {
                    RetroCapsuleLabel(title: String(localized: "RETRY"), systemImage: "arrow.clockwise", tint: RetroPalette.amber)
                }
            }
            .buttonStyle(CartridgePressStyle())
            .disabled(storeManager.isLoading)
        }
    }

    private func errorBanner(_ message: String) -> some View {
        banner(
            icon: "exclamationmark.triangle.fill",
            tint: RetroPalette.alert,
            title: String(localized: "SOMETHING WENT WRONG"),
            message: message
        ) {
            Button {
                storeManager.errorMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(RetroPalette.alert)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(RetroPalette.alert.opacity(0.1)))
                    .contentShape(Circle())
            }
            .buttonStyle(CartridgePressStyle())
            .accessibilityLabel("Dismiss error")
        }
    }

    private func banner<Accessory: View>(
        icon: String,
        tint: Color,
        title: String,
        message: String,
        @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .retroFont(12, weight: .heavy)
                    .tracking(1.5)
                    .foregroundStyle(tint)
                Text(message)
                    .retroFont(12, weight: .medium)
                    .foregroundStyle(.white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            accessory()
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(tint.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(tint.opacity(0.3), lineWidth: 1))
    }

    // MARK: - Products

    private func productCard(_ productID: String) -> some View {
        let product = storeManager.product(for: productID)
        let tint = Color(hex: "#FFD54F")
        let isHighlighted = appState.storeHighlight == productID

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 16) {
                ProductCartridgeBadge(tint: tint, symbol: "crown.fill")
                .frame(width: 58)

                VStack(alignment: .leading, spacing: 6) {
                    Text((product?.displayName ?? ProductIdentifiers.fallbackDisplayName(for: productID)).uppercased())
                        .retroFont(16, weight: .black)
                        .tracking(1.5)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .fixedSize(horizontal: false, vertical: true)

                    if isHighlighted {
                        Label("UNLOCKS WHAT YOU TAPPED", systemImage: "arrow.down.circle.fill")
                            .retroFont(10, weight: .heavy)
                            .tracking(1)
                            .foregroundStyle(tint)
                            .labelStyle(.titleAndIcon)
                    }

                    Text(ProductIdentifiers.summary(for: productID))
                        .retroFont(12, weight: .medium)
                        .foregroundStyle(.white.opacity(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !postureManager.isCompactWidth {
                    Spacer(minLength: 8)

                    buyButton(productID: productID, product: product, tint: tint)
                }
            }

            // The outer display is too narrow for the button beside the name: it goes underneath.
            if postureManager.isCompactWidth {
                buyButton(productID: productID, product: product, tint: tint)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            unlocks(productID: productID, tint: tint)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [tint.opacity(0.1), Color.white.opacity(0.02)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(tint.opacity(isHighlighted ? 0.9 : 0.28), lineWidth: isHighlighted ? 2 : 1)
        )
        .shadow(color: isHighlighted ? tint.opacity(0.3) : .clear, radius: 14)
    }

    /// What a product unlocks, listed from the items' own gating.
    private func unlocks(productID: String, tint: Color) -> some View {
        let cartridges = ProductIdentifiers.cartridges(unlockedBy: productID)
        let skins = ProductIdentifiers.skins(unlockedBy: productID)
        let soundPacks = ProductIdentifiers.soundPacks(unlockedBy: productID)
        let screenModes = ProductIdentifiers.screenModes(unlockedBy: productID)

        return VStack(alignment: .leading, spacing: 12) {
            if !cartridges.isEmpty {
                section("CARTRIDGES", tint: tint) {
                    ForEach(cartridges) { game in
                        demoCartridge(game)
                    }
                }
            }

            if !skins.isEmpty {
                section("SKINS", tint: tint) {
                    ForEach(skins) { skin in
                        VStack(spacing: 6) {
                            ConsoleSkinPreview(theme: SkinManager.theme(for: skin))
                                .frame(height: 64)
                            itemName(skin.rawValue)
                        }
                        .frame(width: 84)
                    }
                }
            }

            if !soundPacks.isEmpty {
                section("SOUND PACKS", tint: tint) {
                    ForEach(soundPacks) { pack in
                        RetroCapsuleLabel(title: pack.title.uppercased(), systemImage: "speaker.wave.2.fill", tint: tint)
                    }
                }
            }

            if !screenModes.isEmpty {
                section("SCREEN MODES", tint: tint) {
                    ForEach(screenModes) { mode in
                        RetroCapsuleLabel(title: mode.uppercasedTitle, systemImage: "tv", tint: tint)
                    }
                    if ProductIdentifiers.unlocksScreenTuning(productID) {
                        RetroCapsuleLabel(title: String(localized: "TUNING"), systemImage: "slider.horizontal.3", tint: tint)
                    }
                }
            }

            perk("ONE-TIME PURCHASE")

            unlockAllButton(productID: productID)
        }
    }

    /// A Pro cartridge in the store: tap to play today's 3-minute demo.
    private func demoCartridge(_ game: GameType) -> some View {
        let owned = storeManager.isUnlocked(game)
        let left = storeManager.demoSecondsLeft(game)
        return Button {
            guard owned || left > 0 else { return }
            hapticManager.playHaptic(.cartridgeInsert)
            storeManager.demoEnded = nil
            withAnimation(LibraryOverlays.animation) {
                appState.isStoreVisible = false
                appState.storeHighlight = nil
            }
            // Folded: the cartridge is picked, and unfolding plays it.
            if postureManager.isCompactWidth { appState.selectedGameType = game } else { appState.startGame(type: game) }
        } label: {
            VStack(spacing: 6) {
                CartridgeView(game: game)
                    .frame(width: 52)
                itemName(game.rawValue)
                if !owned {
                    Text(left > 0 ? String(localized: "TRY \(max(1, left / 60)) MIN") : String(localized: "TOMORROW"))
                        .retroFont(9, weight: .heavy)
                        .foregroundStyle(left > 0 ? menuTheme.accent : .white.opacity(0.4))
                }
            }
            .frame(width: 84)
        }
        .buttonStyle(CartridgePressStyle())
        .disabled(!owned && left == 0)
        .accessibilityLabel(owned ? game.rawValue : String(localized: "\(game.rawValue), play a demo"))
    }

    /// The big button under everything Pro unlocks.
    @ViewBuilder
    private func unlockAllButton(productID: String) -> some View {
        if !storeManager.purchasedProductIDs.contains(productID),
           let product = storeManager.product(for: productID) {
            Button {
                hapticManager.playHaptic(.buttonPress)
                Task { await storeManager.purchase(product) }
            } label: {
                HStack(spacing: 8) {
                    if storeManager.purchasingProductID == productID {
                        ProgressView().tint(.black)
                    } else {
                        Image(systemName: "lock.open.fill")
                        Text("UNLOCK EVERYTHING · \(product.displayPrice)")
                            .tracking(1.5)
                    }
                }
                .retroFont(14, weight: .black)
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Capsule().fill(menuTheme.accent))
            }
            .buttonStyle(CartridgePressStyle())
            .disabled(storeManager.purchasingProductID != nil)
            .padding(.top, 4)
        }
    }

    /// A titled row of unlocked items that scrolls when it doesn't fit.
    private func section<Items: View>(_ title: LocalizedStringKey, tint: Color, @ViewBuilder items: () -> Items) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .retroFont(10, weight: .heavy)
                .tracking(2.5)
                .foregroundStyle(tint.opacity(0.85))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    items()
                }
            }
        }
    }

    private func itemName(_ name: String) -> some View {
        Text(name.uppercased())
            .retroFont(9, weight: .bold)
            .foregroundStyle(.white.opacity(0.6))
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func perk(_ text: LocalizedStringKey) -> some View {
        Label(text, systemImage: "plus")
            .retroFont(10, weight: .bold)
            .foregroundStyle(.white.opacity(0.7))
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func buyButton(productID: String, product: Product?, tint: Color) -> some View {
        let isOwned = storeManager.isPurchased(productID)
        let isPurchasing = storeManager.purchasingProductID == productID
        let price = product?.displayPrice ?? ProductIdentifiers.fallbackDisplayPrice(for: productID)

        if isOwned {
            RetroCapsuleLabel(title: String(localized: "OWNED"), systemImage: "checkmark", tint: menuTheme.accent)
                .accessibilityLabel("Purchased")
        } else if isPurchasing {
            ProgressView()
                .tint(.black)
                .frame(width: 96, height: 36)
                .background(Capsule().fill(menuTheme.accent))
                .accessibilityLabel("Purchasing")
        } else if let product {
            Button {
                hapticManager.playHaptic(.buttonPress)
                Task { await storeManager.purchase(product) }
            } label: {
                RetroCapsuleLabel(title: String(localized: "BUY \(price)"), tint: menuTheme.accent, filled: true)
                    .frame(minWidth: 96)
            }
            .buttonStyle(CartridgePressStyle())
            .disabled(storeManager.purchasingProductID != nil)
            .opacity(storeManager.purchasingProductID != nil ? 0.5 : 1)
            .accessibilityLabel("Buy \(product.displayName) for \(price)")
        } else if !storeManager.hasAttemptedProductLoad || storeManager.isLoading {
            // Still asking the App Store: show the catalog price with a spinner.
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                    .tint(.white)
                Text(price)
                    .retroFont(12, weight: .heavy)
                    .foregroundStyle(.white.opacity(0.5))
            }
            .frame(minWidth: 96, minHeight: 36)
        } else {
            // App Store unreachable: show the catalog price, not purchasable.
            RetroCapsuleLabel(title: price, tint: .white.opacity(0.4))
                .frame(minWidth: 96)
                .accessibilityLabel("\(price), unavailable")
        }
    }

    // MARK: - Restore

    private var restoreSection: some View {
        VStack(spacing: 10) {
            Button {
                Task { await restore() }
            } label: {
                HStack(spacing: 8) {
                    if storeManager.isRestoring {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 12, weight: .heavy))
                    }
                    Text("RESTORE PURCHASES")
                        .retroFont(12, weight: .heavy)
                        .tracking(2)
                }
                .foregroundStyle(.white.opacity(0.8))
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(Capsule().fill(Color.white.opacity(0.06)))
                .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
            }
            .buttonStyle(CartridgePressStyle())
            .disabled(storeManager.isRestoring)

            Text(restoreNote ?? String(localized: "One-time purchase, billed through the App Store."))
                .retroFont(10, weight: .medium)
                .tracking(0.5)
                .foregroundStyle(restoreNote == nil ? .white.opacity(0.35) : menuTheme.accent.opacity(0.9))
                .multilineTextAlignment(.center)
                .contentTransition(.opacity)
        }
        .frame(maxWidth: .infinity)
    }

    private func restore() async {
        restoreNote = nil
        await storeManager.restorePurchases()
        guard storeManager.errorMessage == nil else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            restoreNote = storeManager.purchasedProductIDs.isEmpty
                ? String(localized: "NO PREVIOUS PURCHASES FOUND")
                : String(localized: "PURCHASES RESTORED")
        }
    }
}

/// A small cartridge silhouette tinted for a product.
private struct ProductCartridgeBadge: View {
    let tint: Color
    let symbol: String

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width

            ZStack {
                CartridgeShape(notch: w * 0.16)
                    .fill(LinearGradient(colors: [Color(white: 0.34), Color(white: 0.22)], startPoint: .top, endPoint: .bottom))
                    .overlay(CartridgeShape(notch: w * 0.16).stroke(Color.white.opacity(0.18), lineWidth: 1))

                RoundedRectangle(cornerRadius: w * 0.08, style: .continuous)
                    .fill(LinearGradient(colors: [tint.opacity(0.85), tint], startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.76, height: w * 0.62)
                    .overlay(
                        Image(systemName: symbol)
                            .font(.system(size: w * 0.3, weight: .bold))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
                    )
                    .offset(y: w * 0.08)
            }
            .shadow(color: tint.opacity(0.3), radius: 10)
        }
        .aspectRatio(CartridgeView.aspectRatio, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
