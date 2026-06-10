//
//  TradesView.swift
//  AetherTrade
//
//  Complete trade history with stats summary, side/strategy filters,
//  and premium trade cards showing symbol, strategy, fill price, and status.
//

import SwiftUI

// MARK: - TradesView

struct TradesView: View {

    @EnvironmentObject var tradingVM: TradingViewModel

    @State private var sideFilter:     SideFilter = .all
    @State private var strategyFilter: String     = "All"

    // All unique strategy names present in the trade list (for the filter menu)
    private var availableStrategies: [String] {
        var seen = Set<String>()
        var result = ["All"]
        for trade in tradingVM.trades {
            if let s = trade.strategy, !seen.contains(s) {
                seen.insert(s)
                result.append(s)
            }
        }
        return result
    }

    // Trades after applying both filters
    private var filteredTrades: [Trade] {
        tradingVM.trades.filter { trade in
            let passesside = switch sideFilter {
                case .all:  true
                case .buy:  trade.side == .buy
                case .sell: trade.side == .sell
            }
            let passesStrategy = strategyFilter == "All" || trade.strategy == strategyFilter
            return passesside && passesStrategy
        }
    }

    // Summary stats derived from filled trades only
    private var filledTrades: [Trade] { tradingVM.trades.filter { $0.status == .filled } }

    private var totalBuyVolume: Double {
        filledTrades.filter { $0.side == .buy }.compactMap(\.totalValue).reduce(0, +)
    }

    private var totalSellVolume: Double {
        filledTrades.filter { $0.side == .sell }.compactMap(\.totalValue).reduce(0, +)
    }

    // MARK: - Filter enum

    enum SideFilter: String, CaseIterable {
        case all  = "All"
        case buy  = "Buy"
        case sell = "Sell"
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            Group {
                if tradingVM.isLoading && tradingVM.trades.isEmpty {
                    loadingView
                } else if tradingVM.trades.isEmpty {
                    emptyState
                } else {
                    scrollContent
                }
            }
            .navigationTitle("Trade History")
            .navigationBarTitleDisplayMode(.large)
            .toolbar { toolbarItems }
        }
    }

    // MARK: - Scroll content

    private var scrollContent: some View {
        ScrollView {
            LazyVStack(spacing: 0) {

                // ── Stats header ───────────────────────────────
                statsHeader
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 18)

                // ── Filter bar ─────────────────────────────────
                filterBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 14)

                // ── Trades list ────────────────────────────────
                if filteredTrades.isEmpty {
                    noResultsView
                        .padding(.top, 40)
                } else {
                    ForEach(filteredTrades) { trade in
                        tradeCard(trade)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 10)
                    }
                }

                Spacer().frame(height: 60)
            }
        }
        .background(Color(.systemGroupedBackground))
        .refreshable { await tradingVM.fetchTrades() }
    }

    // MARK: - Stats header

    private var statsHeader: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemBackground))

            LinearGradient(
                stops: [
                    .init(color: Color.teal.opacity(0.10), location: 0),
                    .init(color: Color.clear,              location: 0.6),
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .clipShape(RoundedRectangle(cornerRadius: 20))

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "list.bullet.rectangle.fill")
                        .foregroundStyle(.teal)
                    Text("Activity Summary")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    if !tradingVM.trades.isEmpty {
                        Text("\(tradingVM.trades.count) total")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color(.tertiarySystemBackground))
                            .clipShape(Capsule())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 12)

                Divider().opacity(0.35)

                HStack(spacing: 0) {
                    statCell(
                        icon:  "checkmark.circle.fill",
                        color: .teal,
                        label: "Filled",
                        value: "\(filledTrades.count)"
                    )
                    statDivider
                    statCell(
                        icon:  "arrow.down.left.circle.fill",
                        color: .green,
                        label: "Buy Volume",
                        value: totalBuyVolume > 0
                               ? "$\(Int(totalBuyVolume).formatted())"
                               : "—"
                    )
                    statDivider
                    statCell(
                        icon:  "arrow.up.right.circle.fill",
                        color: .red,
                        label: "Sell Volume",
                        value: totalSellVolume > 0
                               ? "$\(Int(totalSellVolume).formatted())"
                               : "—"
                    )
                }
                .padding(.vertical, 14)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.06), radius: 10, y: 4)
    }

    private func statCell(icon: String, color: Color, label: String, value: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 15))
                .foregroundStyle(color)
            Text(value)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var statDivider: some View {
        Rectangle()
            .fill(Color(.separator).opacity(0.4))
            .frame(width: 1, height: 40)
    }

    // MARK: - Filter bar

    private var filterBar: some View {
        HStack(spacing: 8) {

            // Side filter chips
            HStack(spacing: 6) {
                ForEach(SideFilter.allCases, id: \.self) { f in
                    filterChip(f.rawValue, selected: sideFilter == f) {
                        withAnimation(.easeInOut(duration: 0.18)) { sideFilter = f }
                    }
                }
            }

            Spacer()

            // Strategy filter menu
            if availableStrategies.count > 1 {
                Menu {
                    ForEach(availableStrategies, id: \.self) { strat in
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) { strategyFilter = strat }
                        } label: {
                            HStack {
                                Text(strat)
                                if strategyFilter == strat {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "cpu")
                            .font(.caption2.weight(.semibold))
                        Text(strategyFilter == "All" ? "Strategy" : strategyFilter)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(strategyFilter == "All" ? Color(.secondaryLabel) : Color.teal)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(strategyFilter == "All"
                                  ? Color(.tertiarySystemFill)
                                  : Color.teal.opacity(0.11))
                    )
                }
            }
        }
    }

    private func filterChip(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(selected ? Color.teal : Color(.tertiarySystemFill))
                .foregroundStyle(selected ? .white : Color(.secondaryLabel))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.15), value: selected)
    }

    // MARK: - Trade card

    private func tradeCard(_ trade: Trade) -> some View {
        HStack(spacing: 14) {

            // ── Side indicator ────────────────────────────────
            ZStack {
                Circle()
                    .fill((trade.side == .buy ? Color.green : Color.red).opacity(0.12))
                    .frame(width: 46, height: 46)
                VStack(spacing: 2) {
                    Image(systemName: trade.side == .buy
                          ? "arrow.down.left"
                          : "arrow.up.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(trade.side == .buy ? .green : .red)
                    Text(trade.side == .buy ? "BUY" : "SELL")
                        .font(.system(size: 8, weight: .heavy))
                        .foregroundStyle(trade.side == .buy ? .green : .red)
                }
            }

            // ── Middle: symbol + strategy + quantity ──────────
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(trade.symbol)
                        .font(.headline.weight(.bold))

                    if let strat = trade.strategy {
                        Text(strat)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.teal.opacity(0.10))
                            .foregroundStyle(.teal)
                            .clipShape(Capsule())
                    }
                }

                if let price = trade.filledPrice {
                    Text("\(String(format: "%.0f", trade.qty)) shares · $\(String(format: "%.2f", price))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("\(String(format: "%.0f", trade.qty)) shares")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            // ── Right: total value + status + time ────────────
            VStack(alignment: .trailing, spacing: 4) {
                if let total = trade.totalValue {
                    Text("$\(String(format: "%.2f", total))")
                        .font(.subheadline.weight(.semibold))
                }

                Text(trade.status.displayName)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(statusColor(trade.status).opacity(0.12))
                    .foregroundStyle(statusColor(trade.status))
                    .clipShape(Capsule())

                Text(trade.submittedAt, style: .relative)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(
                    (trade.side == .buy ? Color.green : Color.red).opacity(0.10),
                    lineWidth: 1
                )
        )
        .shadow(color: .black.opacity(0.05), radius: 6, y: 2)
    }

    private func statusColor(_ status: Trade.TradeStatus) -> Color {
        switch status {
        case .filled:                         return .green
        case .canceled, .expired, .rejected:  return .red
        case .pendingNew, .accepted:          return .orange
        default:                              return Color(.secondaryLabel)
        }
    }

    // MARK: - No results

    private var noResultsView: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.title2)
                .foregroundStyle(.tertiary)
            Text("No trades match these filters")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("Clear Filters") {
                withAnimation {
                    sideFilter     = .all
                    strategyFilter = "All"
                }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.teal)
        }
    }

    // MARK: - Loading state

    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView().controlSize(.large).tint(.teal)
            Text("Loading trade history…")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(Color.teal.opacity(0.08))
                    .frame(width: 110, height: 110)
                Circle()
                    .fill(Color.teal.opacity(0.12))
                    .frame(width: 78, height: 78)
                Image(systemName: "list.bullet.rectangle.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(Color.teal.opacity(0.55))
            }
            VStack(spacing: 8) {
                Text("No Trades Yet")
                    .font(.title3.weight(.semibold))
                Text("Orders placed by your strategies\nwill appear here as they execute.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
        }
        .padding(.top, 60)
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        ToolbarItem(placement: .navigationBarTrailing) {
            Button {
                Task { await tradingVM.fetchTrades() }
            } label: {
                if tradingVM.isLoading {
                    ProgressView().controlSize(.small).tint(.teal)
                } else {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .disabled(tradingVM.isLoading)
        }
    }
}

// MARK: - Previews

#Preview("Trades — Dark") {
    TradesView()
        .environmentObject(TradingViewModel())
        .preferredColorScheme(.dark)
}

#Preview("Trades — Light") {
    TradesView()
        .environmentObject(TradingViewModel())
}
