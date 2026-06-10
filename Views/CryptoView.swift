//
//  CryptoView.swift
//  AetherTrade
//
//  Main crypto portfolio screen — shown in the Crypto tab.
//  Displays total USD value, individual coin balances, recent trades,
//  and a quick-access button to the exchange settings screen.
//

import SwiftUI

struct CryptoView: View {

    // Shared instance injected from AetherTradeApp — same connection state
    // as the Dashboard crypto summary, so switching tabs never resets data.
    @EnvironmentObject private var vm: CryptoViewModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if !vm.isBackendOnline {
                        offlineBanner
                    }
                    heroCard
                    if vm.isConnected || vm.portfolio != nil {
                        balancesSection
                        tradesSection
                    } else {
                        connectPrompt
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 32)
            }
            .navigationTitle("Crypto")
            .navigationBarTitleDisplayMode(.large)
            .toolbar { toolbarContent }
            .refreshable { await vm.loadAll() }
        }
    }

    // ─── Offline banner ───────────────────────────────────────

    private var offlineBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "wifi.slash").font(.subheadline.weight(.semibold))
            VStack(alignment: .leading, spacing: 2) {
                Text("Backend Offline").font(.subheadline.weight(.semibold))
                Text("Showing demo data.").font(.caption)
            }
            Spacer()
        }
        .foregroundStyle(.white)
        .padding()
        .background(Color.red.gradient)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    // ─── Hero card ────────────────────────────────────────────

    private var heroCard: some View {
        VStack(spacing: 14) {

            // Testnet / live mode pill
            if let pf = vm.portfolio {
                Label(
                    pf.isTestnet ? "TESTNET — No Real Money" : "LIVE TRADING",
                    systemImage: pf.isTestnet ? "flask.fill" : "dollarsign.circle.fill"
                )
                .font(.caption.weight(.bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background((pf.isTestnet ? Color.teal : Color.orange).opacity(0.18))
                .foregroundStyle(pf.isTestnet ? .teal : .orange)
                .clipShape(Capsule())
            }

            if let pf = vm.portfolio {

                // Total value
                Text("$\(String(format: "%.2f", pf.totalUsdValue))")
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                    .animation(.spring(duration: 0.4), value: pf.totalUsdValue)

                // 24h change
                HStack(spacing: 6) {
                    Image(systemName: pf.change24hIsPositive
                          ? "arrow.up.right" : "arrow.down.right")
                    Text(pf.change24hFormatted)
                        .font(.headline)
                }
                .foregroundStyle(pf.change24hIsPositive ? .green : .red)

                Divider()

                // Exchange + mode info row
                HStack {
                    Label(
                        pf.exchangeId.capitalized,
                        systemImage: "building.2.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    Spacer()

                    // Navigate to settings for this exchange
                    NavigationLink {
                        CryptoSettingsView()
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                            .font(.caption)
                    }
                }

            } else if vm.isRefreshing {
                ProgressView("Connecting…").padding()
            }
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    // ─── Connect prompt ───────────────────────────────────────

    private var connectPrompt: some View {
        VStack(spacing: 16) {
            Image(systemName: "bitcoinsign.circle.fill")
                .font(.system(size: 52))
                .foregroundStyle(.teal.opacity(0.8))

            Text("No Exchange Connected")
                .font(.headline)

            Text("Connect a crypto exchange to see your portfolio and start trading.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            NavigationLink {
                CryptoSettingsView()
            } label: {
                Label("Connect Exchange", systemImage: "link")
                    .font(.headline)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Color.teal)
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    // ─── Coin balances ────────────────────────────────────────

    @ViewBuilder
    private var balancesSection: some View {
        if let pf = vm.portfolio, !pf.balances.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                sectionHeader(title: "Holdings", badge: "\(pf.balances.count) coins")

                ForEach(pf.balances) { balance in
                    balanceRow(balance)
                }
            }
        }
    }

    private func balanceRow(_ b: CryptoBalance) -> some View {
        HStack(spacing: 14) {

            // Coin circle badge
            ZStack {
                Circle()
                    .fill(Color.teal.opacity(0.12))
                    .frame(width: 46, height: 46)
                Text(String(b.coin.prefix(3)))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.teal)
            }

            // Coin + amount
            VStack(alignment: .leading, spacing: 3) {
                Text(b.coin)
                    .font(.headline)
                Text(b.totalFormatted)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            // USD value + price
            VStack(alignment: .trailing, spacing: 3) {
                Text(b.usdFormatted)
                    .font(.subheadline.weight(.semibold))
                Text("@ $\(String(format: "%.4f", b.price))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    // ─── Recent trades ────────────────────────────────────────

    @ViewBuilder
    private var tradesSection: some View {
        if !vm.trades.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                sectionHeader(title: "Recent Orders", badge: "\(vm.trades.count)")

                ForEach(vm.trades.prefix(5)) { trade in
                    tradeRow(trade)
                }
            }
        }
    }

    private func tradeRow(_ t: CryptoTrade) -> some View {
        HStack(spacing: 14) {

            // Buy / sell badge
            ZStack {
                Circle()
                    .fill((t.isBuy ? Color.green : Color.red).opacity(0.12))
                    .frame(width: 36, height: 36)
                Image(systemName: t.isBuy ? "arrow.down.left" : "arrow.up.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(t.isBuy ? .green : .red)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("\(t.sideLabel) \(t.symbol)")
                    .font(.subheadline.weight(.semibold))
                Text(t.timestamp, style: .relative)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 3) {
                Text("$\(String(format: "%.2f", t.cost))")
                    .font(.subheadline.weight(.semibold))
                Text("\(String(format: "%.6f", t.amount)) @ $\(String(format: "%.2f", t.price))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    // ─── Toolbar ──────────────────────────────────────────────

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .navigationBarLeading) {
            if let updated = vm.lastUpdated {
                Text(updated, style: .relative)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        ToolbarItem(placement: .navigationBarTrailing) {
            Button {
                Task { await vm.loadAll() }
            } label: {
                if vm.isRefreshing {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .disabled(vm.isRefreshing)
        }
    }

    // ─── Helpers ──────────────────────────────────────────────

    private func sectionHeader(title: String, badge: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title).font(.headline)
            Text(badge)
                .font(.caption)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Color(.tertiarySystemBackground))
                .foregroundStyle(.secondary)
                .clipShape(Capsule())
            Spacer()
        }
        .padding(.horizontal, 2)
    }
}

// ─── Previews ─────────────────────────────────────────────────

#Preview("Connected — Mock Data") {
    CryptoView()
        .environmentObject(CryptoViewModel.preview)
}

#Preview("Not Connected") {
    CryptoView()
        .environmentObject(CryptoViewModel())
}

#Preview("Dark Mode") {
    CryptoView()
        .environmentObject(CryptoViewModel.preview)
        .preferredColorScheme(.dark)
}
