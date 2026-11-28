// Copyright (c). Gem Wallet. All rights reserved.

import Components
import Localization
import PrimitivesComponents
import Store
import SwiftUI
import Wallet

struct WalletNavigationView: View {
    @Environment(\.navigationRouter) private var navigationRouter
    @Environment(\.navigationState) private var navigationState
    @Environment(\.viewModelFactory) private var viewModelFactory

    @State private var model: WalletSceneViewModel
    @State private var isPresentingDemoPortfolio = false
    @State private var didLongPressScanner = false

    init(model: WalletSceneViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        ZStack {
            WalletScene(model: model)
                .opacity(navigationState.isPresentingWalletSearch ? 0 : 1)

            if navigationState.isPresentingWalletSearch {
                WalletSearchScene(
                    model: viewModelFactory.walletSearchScene(
                        wallet: model.wallet,
                        onDismissSearch: onDismissSearch,
                        onSelectAssetAction: navigationRouter.openAsset,
                        onAddToken: model.onSelectAddCustomToken,
                    ),
                )
                .transition(.opacity)
            }
        }
        .bindQuery(
            model.walletQuery,
            model.assetsQuery,
            model.bannersQuery,
            model.fiatValuesQuery,
            model.perpetualBalanceQuery,
            model.collectionsQuery,
        )
        .navigationTitle(Localized.Wallet.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                if !navigationState.isPresentingWalletSearch {
                    WalletBarView(
                        row: model.walletRow,
                        action: model.onSelectWalletBar,
                    )
                    .liquidGlass()
                }
            }
            if !navigationState.isPresentingWalletSearch {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        if didLongPressScanner {
                            didLongPressScanner = false
                        } else {
                            model.onSelectScanner()
                        }
                    } label: {
                        model.scannerImage
                    }
                    .simultaneousGesture(
                        LongPressGesture(minimumDuration: 0.7)
                            .onEnded { _ in
                                didLongPressScanner = true
                                isPresentingDemoPortfolio = true
                            }
                    )
                    .accessibilityLabel("Scan or long-press for demo portfolio")
                    .accessibilityIdentifier("scan")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: onSelectSearch) {
                        model.searchImage
                    }
                    .accessibilityIdentifier("search")
                }
            }
        }
        .scanReceiveSheet(isPresented: $model.isPresentingScanner, action: onScan)
        .safariSheet(url: $model.isPresentingUrl)
        .toast(message: $model.isPresentingToastMessage)
        .sheet(
            isPresented: $isPresentingDemoPortfolio,
            onDismiss: { didLongPressScanner = false },
        ) {
            DemoPortfolioSheet()
        }
    }
}

// MARK: - Actions

extension WalletNavigationView {
    private func onSelectSearch() {
        navigationState.isPresentingWalletSearch = true
    }

    private func onDismissSearch() {
        navigationState.isPresentingWalletSearch = false
    }

    private func onScan(_ code: String) {
        Task { await navigationRouter.open(code: code) }
    }
}


/// A deliberately separate, locally stored demo portfolio.
/// These entries never enter wallet storage, signing, balances, or blockchain services.
private struct DemoPortfolioSheet: View {
    @AppStorage("gem.demoPortfolio.entries") private var storedEntries = "[]"
    @Environment(\.dismiss) private var dismiss

    @State private var assetSymbol = ""
    @State private var amount = ""

    private var entries: [DemoPortfolioEntry] {
        guard let data = storedEntries.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([DemoPortfolioEntry].self, from: data)
        else { return [] }
        return decoded
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("DEMO PORTFOLIO — NOT REAL FUNDS", systemImage: "testtube.2")
                        .font(.headline)
                    Text("This is an isolated visual test portfolio. Values are stored only on this device and do not represent on-chain assets or confirmed transactions.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Add demo asset") {
                    TextField("Coin symbol (e.g. BTC)", text: $assetSymbol)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    TextField("Amount", text: $amount)
                        .keyboardType(.decimalPad)
                    Button("Add to demo portfolio", action: addEntry)
                        .disabled(
                            assetSymbol.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                            (Double(amount.replacingOccurrences(of: ",", with: ".")) ?? 0) <= 0
                        )
                }

                Section("Demo assets") {
                    if entries.isEmpty {
                        Text("No demo assets yet")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(entries) { entry in
                            HStack {
                                Text(entry.symbol)
                                    .fontWeight(.semibold)
                                Spacer()
                                Text(entry.amount, format: .number)
                                    .monospacedDigit()
                                Text("DEMO")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.orange)
                            }
                        }
                        .onDelete(perform: deleteEntries)
                    }
                }

                if !entries.isEmpty {
                    Section {
                        Button("Clear demo portfolio", role: .destructive) {
                            saveEntries([])
                        }
                    }
                }
            }
            .navigationTitle("Demo portfolio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func addEntry() {
        let symbol = assetSymbol.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let normalizedAmount = amount.replacingOccurrences(of: ",", with: ".")
        guard !symbol.isEmpty, let value = Double(normalizedAmount), value > 0 else { return }
        saveEntries(entries + [DemoPortfolioEntry(symbol: symbol, amount: value)])
        assetSymbol = ""
        amount = ""
    }

    private func deleteEntries(at offsets: IndexSet) {
        var updated = entries
        for offset in offsets.sorted(by: >) {
            updated.remove(at: offset)
        }
        saveEntries(updated)
    }

    private func saveEntries(_ values: [DemoPortfolioEntry]) {
        guard let data = try? JSONEncoder().encode(values),
              let string = String(data: data, encoding: .utf8)
        else { return }
        storedEntries = string
    }
}

private struct DemoPortfolioEntry: Codable, Identifiable {
    var id = UUID()
    let symbol: String
    let amount: Double
}
