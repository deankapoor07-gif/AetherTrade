//
//  PortfolioView.swift
//  AetherTrade
//
//  Full portfolio view: account summary header, open positions as premium cards
//  with allocation bars and P&L highlights, plus a total unrealized P&L footer.
//

import SwiftUI

// MARK: - PortfolioView

struct PortfolioView: View {

    @EnvironmentObject var portfolioVM: PortfolioViewModel

    @State private var sortOrder: PositionSort = .byPnl

    // The three sort modes available via the sort menu
    enum PositionSort: String, CaseIterable {
        case byPnl    = "P&L"
        case byValue  = "Value"
        case bySymbol = "Symbol"
    }

    private var sortedPositions: [Position] {
        switch sortOrder {
        case .byPnl:    return portfolioVM.positions.sorted { $0.unrealizedPl    > $1.unrealizedPl    }
        case .byValue:  return portfolioVM.positions.sorted { $0.marketValue     > $1.marketValue     }
        case .bySymbol: return portfolioVM.positions.sorted { $0.symbol          < $1.symbol          }
        }
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            Group {
                if portfolioVM.isLoading && portfolioVM.positions.isEmpty {
                    loadingView
                } else if portfolioVM.positions.isEmpty {
                    emptyState
                } else {
                    scrollContent
                }
            }
            .navigationTitle("Portfolio")
            .navigationBarTitleDisplayMode(.large)
            .toolbar { toolbarItems }
            .refreshable { await portfolioVM.refresh() }
        }
        .background(Color(.systemGroupedBackground))
    }

    // MARK: - Scroll content

    private var scrollContent: some View {
        ScrollView {
            LazyVStack(spacing: 0) {

                // ── Account summary ────────────────────────────────
                summaryCard
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 20)

                // ── Holdings header with sort ──────────────────────
                holdingsHeader
                    .padding(.horizontal, 18)
                    .padding(.bottom, 12)

                // ── Position cards ────────────────────────────────
                ForEach(sortedPositions) { pos in
                    positionCard(pos)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 10)
                }

                // ── Total P&L footer ──────────────────────────────
                totalFooter
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 60)
            }
        }
        .background(Color(.systemGroupedBackground))
    }

    // MARK: - Account summary card

    private var summaryCard: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 24)
                .fill(Color(.secondarySystemBackground))

            // Teal glow top-left
            LinearGradient(
                stops: [
                    .init(color: Color.teal.opacity(0.13), location: 0),
                    .init(color: Color.clear,              location: 0.60),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .clipShape(RoundedRectangle(cornerRadius: 24))

            VStack(spacing: 0) {

                // ── Top: equity + day P&L ──────────────────────
                VStack(spacing: 8) {

                    if portfolioVM.portfolio?.isPaperTrading == true {
                        Label("PAPER TRADING", systemImage: "flask.fill")
                            .font(.caption2.weight(.bold))
                            .tracking(0.8)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.orange.opacity(0.14))
                            .foregroundStyle(.orange)
                            .clipShape(Capsule())
                    }

                    if let pf = portfolioVM.portfolio {
                        Text("$\(String(format: "%.2f", pf.totalValue))")
                            .font(.system(size: 44, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                            .contentTransition(.numericText())
                            .animation(.spring(duration: 0.45), value: pf.totalValue)

                        HStack(spacing: 5) {
                            Image(systemName: pf.dayPlIsPositive ? "arrow.up.right" : "arrow.down.right")
                                .font(.subheadline.weight(.bold))
                            Text(pf.dayPlFormatted)
                                .font(.headline.weight(.semibold))
                            Text("(\(pf.dayPlPercentFormatted))")
                                .font(.subheadline)
                                .opacity(0.85)
                            Text("today")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .opacity(0.7)
                        }
                        .foregroundStyle(pf.dayPlIsPositive ? .green : .red)

                    } else {
                        Text("—")
                            .font(.system(size: 44, weight: .bold, design: .rounded))
                            .foregroundStyle(.tertiary)
                            .padding(.vertical, 8)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 22)
                .padding(.horizontal, 20)
                .padding(.bottom, 18)

                if let pf = portfolioVM.portfolio {

                    Divider().opacity(0.4)

                    // ── Stats row ──────────────────────────────────
                    HStack(spacing: 0) {
                        summaryStat("Cash",           value: pf.cash.currencyString)
                        summaryDivider
                        summaryStat("Buying Power",   value: pf.buyingPower.currencyString)
                        summaryDivider
                        let sign = pf.totalPl >= 0 ? "+" : "-"
                        summaryStat("All-Time P&L",   value: "\(sign)\(abs(pf.totalPl).currencyString)")
                    }
                    .padding(.vertical, 14)
                    .padding(.horizontal, 12)

                    Divider().opacity(0.4)

                    // ── Risk score link ────────────────────────────
                    NavigationLink(destination: RiskDashboardView()) {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(portfolioVM.riskScoreColor)
                                .frame(width: 7, height: 7)
                                .shadow(color: portfolioVM.riskScoreColor.opacity(0.55), radius: 3)
                            Text("Health: \(portfolioVM.riskScoreLabel) · \(portfolioVM.riskScore)/100")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundStyle(.quaternary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .shadow(color: Color.teal.opacity(0.09), radius: 22, y: 7)
    }

    private func summaryStat(_ label: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.callout.weight(.semibold))
                .minimumScaleFactor(0.65)
                .lineLimit(1)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
    }

    private var summaryDivider: some View {
        Rectangle()
            .fill(Color(.separator).opacity(0.45))
            .frame(width: 1, height: 30)
    }

    // MARK: - Holdings header

    private var holdingsHeader: some View {
        HStack {
            Text("Holdings")
                .font(.headline.weight(.semibold))
            Text("\(portfolioVM.positions.count) open")
                .font(.caption)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color(.tertiarySystemBackground))
                .foregroundStyle(.secondary)
                .clipShape(Capsule())

            Spacer()

            Menu {
                ForEach(PositionSort.allCases, id: \.self) { order in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { sortOrder = order }
                    } label: {
                        HStack {
                            Text("Sort by \(order.rawValue)")
                            if sortOrder == order {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(sortOrder.rawValue)
                        .font(.caption.weight(.semibold))
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                }
                .foregroundStyle(.teal)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.teal.opacity(0.09))
                .clipShape(Capsule())
            }
        }
    }

    // MARK: - Position card

    private func positionCard(_ pos: Position) -> some View {
        let totalPortfolio = max(portfolioVM.portfolio?.totalValue ?? 1, 1)
        let allocationPct  = pos.marketValue / totalPortfolio

        return VStack(spacing: 0) {

            // ── Main row ──────────────────────────────────────
            HStack(spacing: 14) {

                // Symbol badge
                ZStack {
                    Circle()
                        .fill((pos.isProfit ? Color.green : Color.red).opacity(0.12))
                        .frame(width: 50, height: 50)
                    Text(String(pos.symbol.prefix(2)))
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(pos.isProfit ? .green : .red)
                }

                // Left: symbol + qty + entry
                VStack(alignment: .leading, spacing: 4) {
                    Text(pos.symbol)
                        .font(.headline.weight(.bold))
                    Text("\(String(format: "%.0f", pos.qty)) shares · entry $\(String(format: "%.2f", pos.avgEntryPrice))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                // Right: current price + P&L
                VStack(alignment: .trailing, spacing: 4) {
                    Text("$\(String(format: "%.2f", pos.currentPrice))")
                        .font(.subheadline.weight(.bold))
                    HStack(spacing: 3) {
                        Text(pos.plDollarString)
                        Text(pos.plPercentString)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(pos.isProfit ? .green : .red)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 10)

            // ── Stats strip ───────────────────────────────────
            HStack(spacing: 0) {
                posStatCell(
                    "Market Value",
                    value:  "$\(String(format: "%.2f", pos.marketValue))"
                )
                Rectangle()
                    .fill(Color(.separator).opacity(0.35))
                    .frame(width: 1, height: 22)
                posStatCell(
                    "Unrealized P&L",
                    value:  pos.plDollarString,
                    color:  pos.isProfit ? .green : .red
                )
                Rectangle()
                    .fill(Color(.separator).opacity(0.35))
                    .frame(width: 1, height: 22)
                posStatCell(
                    "Portfolio %",
                    value:  "\(String(format: "%.1f", allocationPct * 100))%"
                )
            }
            .padding(.bottom, 10)

            // ── Allocation bar ────────────────────────────────
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color(.systemFill))
                        .frame(height: 4)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [
                                    pos.isProfit ? Color.teal.opacity(0.7) : Color.red.opacity(0.5),
                                    pos.isProfit ? Color.green             : Color.red.opacity(0.75),
                                ],
                                startPoint: .leading, endPoint: .trailing
                            )
                        )
                        .frame(width: geo.size.width * min(allocationPct, 1.0), height: 4)
                        .animation(.easeOut(duration: 0.6), value: allocationPct)
                }
            }
            .frame(height: 4)
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
        }
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(
                    (pos.isProfit ? Color.green : Color.red).opacity(0.14),
                    lineWidth: 1
                )
        )
        .shadow(color: .black.opacity(0.06), radius: 8, y: 3)
    }

    private func posStatCell(_ label: String, value: String, color: Color = Color(.secondaryLabel)) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.caption.weight(.semibold))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Color(.tertiaryLabel))
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Total unrealized P&L footer

    private var totalFooter: some View {
        let total      = portfolioVM.positions.map(\.unrealizedPl).reduce(0, +)
        let isPositive = total >= 0
        let portfolioTotal = max(portfolioVM.portfolio?.totalValue ?? 1, 1)
        let pct        = abs(total) / portfolioTotal * 100

        return HStack(spacing: 12) {
            Image(
                systemName: isPositive
                    ? "arrow.up.right.circle.fill"
                    : "arrow.down.right.circle.fill"
            )
            .font(.title3)
            .foregroundStyle(isPositive ? .green : .red)

            VStack(alignment: .leading, spacing: 2) {
                Text("Total Unrealized P&L")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    Text(
                        isPositive
                            ? "+$\(String(format: "%.2f", total))"
                            : "-$\(String(format: "%.2f", abs(total)))"
                    )
                    .font(.headline.weight(.bold))
                    .foregroundStyle(isPositive ? .green : .red)

                    Text("(\(String(format: "%.2f", pct))%)")
                        .font(.subheadline)
                        .foregroundStyle(isPositive ? Color.green.opacity(0.8) : Color.red.opacity(0.8))
                }
            }

            Spacer()
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill((isPositive ? Color.green : Color.red).opacity(0.07))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(
                            (isPositive ? Color.green : Color.red).opacity(0.20),
                            lineWidth: 1
                        )
                )
        )
    }

    // MARK: - Loading state

    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView().controlSize(.large).tint(.teal)
            Text("Loading positions…")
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
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(Color.teal.opacity(0.55))
            }
            VStack(spacing: 8) {
                Text("No Open Positions")
                    .font(.title3.weight(.semibold))
                Text("Your active strategies will open positions\nas entry signals fire.")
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
        ToolbarItem(placement: .navigationBarLeading) {
            if let updated = portfolioVM.lastUpdated {
                Text(updated, style: .relative)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        ToolbarItem(placement: .navigationBarTrailing) {
            if portfolioVM.isLoading {
                ProgressView().controlSize(.small).tint(.teal)
            }
        }
    }
}

// MARK: - Previews

#Preview("Positions — Dark") {
    PortfolioView()
        .environmentObject(PortfolioViewModel())
        .preferredColorScheme(.dark)
}

#Preview("Empty State") {
    let vm = PortfolioViewModel()
    return PortfolioView()
        .environmentObject(vm)
        .preferredColorScheme(.dark)
}
