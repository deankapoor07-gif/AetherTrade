//
//  DashboardView.swift
//  AetherTrade
//
//  Premium command-centre dashboard.
//  Capital preservation first. Beautiful, trustworthy design always.
//

import Charts
import SwiftUI

struct DashboardView: View {

    @StateObject private var vm: DashboardViewModel
    @EnvironmentObject private var cryptoVM:    CryptoViewModel
    @EnvironmentObject private var portfolioVM: PortfolioViewModel

    @AppStorage("dashboardTradingMode") private var mode: TradingMode = .stocks

    init(viewModel: DashboardViewModel = DashboardViewModel()) {
        _vm = StateObject(wrappedValue: viewModel)
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    // ── Always-visible top section ──────────────────────
                    VStack(spacing: 12) {
                        modePicker
                        riskStatusBadge
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 16)

                    // ── Mode content ─────────────────────────────────────
                    if mode == .stocks {
                        stocksContent
                    } else {
                        cryptoContent
                    }
                }
                .animation(.easeInOut(duration: 0.22), value: mode)
                .padding(.bottom, 40)
            }
            .background {
                LinearGradient(
                    colors: [
                        Color(red: 0.03, green: 0.07, blue: 0.14),
                        Color(red: 0.01, green: 0.03, blue: 0.09),
                    ],
                    startPoint: .top, endPoint: .bottom
                )
                .ignoresSafeArea()
            }
            .navigationTitle("Dashboard")
            .navigationBarTitleDisplayMode(.large)
            .toolbar { toolbarContent }
            .refreshable {
                if mode == .stocks { await vm.loadAll() }
                else               { await cryptoVM.loadAll() }
            }
            .overlay(alignment: .bottom) { toastOverlay }
        }
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - Mode picker
    // ─────────────────────────────────────────────────────────────

    private var modePicker: some View {
        Picker("Mode", selection: $mode) {
            ForEach(TradingMode.allCases, id: \.self) { m in
                Label(m.label, systemImage: m.icon).tag(m)
            }
        }
        .pickerStyle(.segmented)
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - Risk status badge
    // ─────────────────────────────────────────────────────────────

    private var riskStatusBadge: some View {
        NavigationLink(destination: RiskDashboardView()) {
            HStack(spacing: 10) {
                // Color-coded status dot
                Circle()
                    .fill(portfolioVM.riskScoreColor)
                    .frame(width: 8, height: 8)
                    .shadow(color: portfolioVM.riskScoreColor.opacity(0.6), radius: 4)

                Text("Health:")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Text(portfolioVM.riskScoreLabel)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(portfolioVM.riskScoreColor)

                Text("· \(portfolioVM.riskScore)/100")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer()

                // Alert badge — only shown when there are active warnings
                if !portfolioVM.riskAlerts.isEmpty {
                    let critical = portfolioVM.riskAlerts.contains { $0.severity == .critical }
                    Label("\(portfolioVM.riskAlerts.count)", systemImage: critical
                          ? "exclamationmark.circle.fill"
                          : "exclamationmark.triangle.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(critical ? .red : .orange)
                }

                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(.quaternary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.secondarySystemBackground))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(portfolioVM.riskScoreColor.opacity(0.35), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - Stocks content
    // ─────────────────────────────────────────────────────────────

    private var stocksContent: some View {
        VStack(spacing: 14) {
            offlineBanner
            heroCard
            chartCard
            holdingsSection
            strategiesSection
        }
        .padding(.horizontal, 16)
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - Offline banner
    // ─────────────────────────────────────────────────────────────

    @ViewBuilder
    private var offlineBanner: some View {
        if !vm.isBackendOnline {
            HStack(spacing: 12) {
                Image(systemName: "wifi.slash")
                    .font(.subheadline.weight(.semibold))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Backend Offline")
                        .font(.subheadline.weight(.semibold))
                    Text(vm.errorMessage ?? "Configure your server URL in Settings.")
                        .font(.caption)
                }
                Spacer()
            }
            .foregroundStyle(.white)
            .padding(14)
            .background(
                LinearGradient(
                    colors: [Color.red, Color.red.opacity(0.75)],
                    startPoint: .leading, endPoint: .trailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - Portfolio hero card
    // ─────────────────────────────────────────────────────────────

    private var heroCard: some View {
        ZStack(alignment: .topLeading) {
            // Deep navy gradient base
            RoundedRectangle(cornerRadius: 28)
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color(red: 0.06, green: 0.14, blue: 0.26), location: 0),
                            .init(color: Color(red: 0.02, green: 0.07, blue: 0.16), location: 1),
                        ],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )

            // Teal glow — top right
            Circle()
                .fill(Color.teal.opacity(0.22))
                .frame(width: 220, height: 220)
                .blur(radius: 55)
                .offset(x: 140, y: -55)

            // Purple accent — bottom left
            Circle()
                .fill(Color.purple.opacity(0.12))
                .frame(width: 180, height: 180)
                .blur(radius: 45)
                .offset(x: -40, y: 90)

            VStack(spacing: 0) {
                VStack(spacing: 10) {

                    if vm.portfolio?.isPaperTrading == true {
                        Label("PAPER TRADING", systemImage: "flask.fill")
                            .font(.caption2.weight(.bold))
                            .tracking(0.8)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.orange.opacity(0.22))
                            .foregroundStyle(.orange)
                            .clipShape(Capsule())
                    }

                    if let pf = vm.portfolio {
                        Text("$\(String(format: "%.2f", pf.totalValue))")
                            .font(.system(size: 54, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .contentTransition(.numericText())
                            .animation(.spring(duration: 0.45), value: pf.totalValue)

                        HStack(spacing: 5) {
                            Image(systemName: pf.dayPlIsPositive ? "arrow.up.right" : "arrow.down.right")
                                .font(.subheadline.weight(.bold))
                            Text(pf.dayPlFormatted)
                                .font(.headline.weight(.semibold))
                            Text("(\(pf.dayPlPercentFormatted))")
                                .font(.subheadline).opacity(0.85)
                            Text("today")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.50))
                        }
                        .foregroundStyle(pf.dayPlIsPositive ? Color.green : Color.red)

                    } else if vm.isRefreshing {
                        ProgressView("Connecting…")
                            .tint(.white)
                            .foregroundStyle(.white)
                            .padding(.vertical, 30)
                    } else {
                        noPortfolioPrompt
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 24)
                .padding(.horizontal, 22)
                .padding(.bottom, 18)

                if let pf = vm.portfolio {
                    Divider().opacity(0.12)

                    HStack(spacing: 0) {
                        statCell("Cash",         value: "$\(String(format: "%.0f", pf.cash))")
                        statDivider
                        statCell("Buying Power", value: "$\(String(format: "%.0f", pf.buyingPower))")
                        statDivider
                        let sign = pf.totalPl >= 0 ? "+" : "-"
                        statCell("All-Time P&L", value: "\(sign)$\(String(format: "%.0f", abs(pf.totalPl)))")
                    }
                    .padding(.vertical, 16)
                    .padding(.horizontal, 12)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .overlay(
            RoundedRectangle(cornerRadius: 28)
                .strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
        )
        .shadow(color: Color.teal.opacity(0.22), radius: 32, y: 14)
    }

    private var noPortfolioPrompt: some View {
        VStack(spacing: 10) {
            Image(systemName: "gearshape.2")
                .font(.title2)
                .foregroundStyle(.white.opacity(0.30))
            Text("Open Settings → enter your backend URL to get started.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.55))
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 28)
    }

    private func statCell(_ title: String, value: String) -> some View {
        VStack(spacing: 5) {
            Text(value)
                .font(.callout.weight(.semibold))
                .minimumScaleFactor(0.65)
                .lineLimit(1)
                .foregroundStyle(.white)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.40))
        }
        .frame(maxWidth: .infinity)
    }

    private var statDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.12))
            .frame(width: 1, height: 32)
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - Chart card
    // ─────────────────────────────────────────────────────────────

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 14) {

            // Header row: symbol + live dot + change badge
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(vm.chartSymbol)
                            .font(.title3.weight(.bold))

                        // Live / offline dot
                        HStack(spacing: 4) {
                            Circle()
                                .fill(vm.isBackendOnline ? Color.green : Color.red)
                                .frame(width: 6, height: 6)
                                .shadow(
                                    color: vm.isBackendOnline
                                        ? Color.green.opacity(0.7)
                                        : Color.clear,
                                    radius: 3
                                )
                            Text(vm.isBackendOnline ? "Live" : "Demo")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let lastClose = vm.chartBars.last?.close {
                        Text("$\(String(format: "%.2f", lastClose))")
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(.primary)
                    }
                }

                Spacer()

                // Change badge
                if vm.chartBars.count > 1 {
                    Text(vm.chartChangeLabel)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(vm.chartIsUp ? .green : .red)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background((vm.chartIsUp ? Color.green : Color.red).opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }

            // Symbol chips
            if !vm.positions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(vm.positions.prefix(6), id: \.symbol) { pos in
                            symbolChip(pos.symbol)
                        }
                    }
                    .padding(.horizontal, 1)
                }
            }

            // Chart
            Group {
                if vm.chartBars.isEmpty {
                    chartPlaceholder
                } else {
                    premiumAreaChart
                }
            }
            .animation(.easeInOut(duration: 0.3), value: vm.chartSymbol)
            .animation(.easeInOut(duration: 0.25), value: vm.selectedTimeframe)

            // Timeframe picker
            timeframePicker
        }
        .padding(18)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private func symbolChip(_ symbol: String) -> some View {
        let selected = vm.chartSymbol == symbol
        return Button(symbol) { vm.loadChart(for: symbol) }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 13)
            .padding(.vertical, 6)
            .background(selected ? Color.teal : Color(.tertiarySystemBackground))
            .foregroundStyle(selected ? .white : .secondary)
            .clipShape(Capsule())
            .buttonStyle(.plain)
            .animation(.easeInOut(duration: 0.15), value: selected)
    }

    private var premiumAreaChart: some View {
        let tint: Color = vm.chartIsUp ? .green : .red
        return Chart {
            ForEach(vm.chartBars) { bar in
                AreaMark(
                    x: .value("Date",  bar.time),
                    y: .value("Price", bar.close)
                )
                .foregroundStyle(
                    LinearGradient(
                        stops: [
                            .init(color: tint.opacity(0.38), location: 0.0),
                            .init(color: tint.opacity(0.04), location: 1.0),
                        ],
                        startPoint: .top, endPoint: .bottom
                    )
                )
                .interpolationMethod(.catmullRom)
            }
            ForEach(vm.chartBars) { bar in
                LineMark(
                    x: .value("Date",  bar.time),
                    y: .value("Price", bar.close)
                )
                .foregroundStyle(tint)
                .lineStyle(StrokeStyle(lineWidth: 2.5))
                .interpolationMethod(.catmullRom)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { val in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [4, 3]))
                    .foregroundStyle(Color(.separator).opacity(0.35))
                AxisValueLabel {
                    if let p = val.as(Double.self) {
                        Text("$\(Int(p))")
                            .font(.caption2)
                            .foregroundStyle(Color(.tertiaryLabel))
                    }
                }
            }
        }
        .chartYScale(domain: vm.chartPriceRange)
        .frame(height: 170)
    }

    private var chartPlaceholder: some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(Color(.tertiarySystemBackground))
            .frame(height: 170)
            .overlay {
                if vm.isRefreshing {
                    ProgressView()
                } else {
                    Label("No chart data", systemImage: "chart.line.uptrend.xyaxis")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
    }

    private var timeframePicker: some View {
        HStack(spacing: 6) {
            ForEach(ChartTimeframe.allCases, id: \.self) { tf in
                Button(tf.rawValue) { vm.selectTimeframe(tf) }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        vm.selectedTimeframe == tf
                            ? Color.teal
                            : Color(.tertiarySystemBackground)
                    )
                    .foregroundStyle(
                        vm.selectedTimeframe == tf ? Color.white : Color.secondary
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .buttonStyle(.plain)
                    .animation(.easeInOut(duration: 0.15), value: vm.selectedTimeframe)
            }
            Spacer()
        }
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - Holdings section
    // ─────────────────────────────────────────────────────────────

    @ViewBuilder
    private var holdingsSection: some View {
        if !vm.positions.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                sectionHeader("Holdings", badge: "\(vm.positions.count) open")

                ForEach(vm.positions.prefix(3)) { pos in
                    holdingCard(pos)
                }

                if vm.positions.count > 3 {
                    NavigationLink(destination: PortfolioView()) {
                        HStack {
                            Text("View all \(vm.positions.count) positions")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.teal)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.teal.opacity(0.7))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Color.teal.opacity(0.07))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func holdingCard(_ pos: Position) -> some View {
        Button { vm.loadChart(for: pos.symbol) } label: {
            HStack(spacing: 14) {
                // Symbol badge
                ZStack {
                    Circle()
                        .fill((pos.isProfit ? Color.green : Color.red).opacity(0.12))
                        .frame(width: 46, height: 46)
                    Text(String(pos.symbol.prefix(2)))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(pos.isProfit ? .green : .red)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(pos.symbol)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                    Text("\(String(format: "%.0f", pos.qty)) shares · entry $\(String(format: "%.2f", pos.avgEntryPrice))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 3) {
                    Text("$\(String(format: "%.2f", pos.currentPrice))")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    HStack(spacing: 3) {
                        Text(pos.plDollarString)
                        Text(pos.plPercentString)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(pos.isProfit ? .green : .red)
                }

                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(.quaternary)
            }
            .padding(14)
            .background(Color.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - Strategies section
    // ─────────────────────────────────────────────────────────────

    @ViewBuilder
    private var strategiesSection: some View {
        if !vm.strategies.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                let active = vm.strategies.filter(\.isEnabled).count
                sectionHeader("Strategies", badge: "\(active) active")

                ForEach(vm.strategies) { strategy in
                    strategyCard(strategy)
                }
            }
        }
    }

    private func strategyCard(_ strategy: TradingStrategy) -> some View {
        Button {
            Task { await vm.toggleStrategy(id: strategy.id) }
        } label: {
            HStack(spacing: 12) {

                // Animated status dot
                ZStack {
                    if strategy.isEnabled {
                        Circle()
                            .fill(Color.green.opacity(0.22))
                            .frame(width: 26, height: 26)
                    }
                    Circle()
                        .fill(strategy.isEnabled ? Color.green : Color(.systemGray4))
                        .frame(width: 11, height: 11)
                        .shadow(
                            color: strategy.isEnabled ? Color.green.opacity(0.6) : .clear,
                            radius: 4
                        )
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(strategy.name)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                    Text(strategy.symbolsLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let sig = strategy.lastSignal, !sig.isEmpty {
                        Text(sig)
                            .font(.caption2)
                            .foregroundStyle(.teal)
                            .lineLimit(1)
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 6) {
                    // Risk badge
                    Text(strategy.riskPercentLabel)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.orange.opacity(0.13))
                        .foregroundStyle(.orange)
                        .clipShape(Capsule())

                    // Toggle icon
                    Image(systemName: strategy.isEnabled
                          ? "pause.circle.fill" : "play.circle.fill")
                        .font(.title3)
                        .foregroundStyle(strategy.isEnabled ? .red : .green)
                }
            }
            .padding(14)
            .background(Color.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
            .opacity(strategy.isEnabled ? 1.0 : 0.50)
        }
        .buttonStyle(.plain)
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - Crypto content
    // ─────────────────────────────────────────────────────────────

    private var cryptoContent: some View {
        VStack(spacing: 14) {
            cryptoOfflineBanner
            cryptoHeroCard
            cryptoBalancesSection
            cryptoTradesSection
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private var cryptoOfflineBanner: some View {
        if !cryptoVM.isBackendOnline {
            HStack(spacing: 12) {
                Image(systemName: "wifi.slash").font(.subheadline.weight(.semibold))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Backend Offline").font(.subheadline.weight(.semibold))
                    Text("Showing demo crypto data.").font(.caption)
                }
                Spacer()
            }
            .foregroundStyle(.white)
            .padding(14)
            .background(
                LinearGradient(
                    colors: [Color.red, Color.red.opacity(0.75)],
                    startPoint: .leading, endPoint: .trailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
    }

    private var cryptoHeroCard: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 28)
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color(red: 0.04, green: 0.14, blue: 0.22), location: 0),
                            .init(color: Color(red: 0.02, green: 0.07, blue: 0.14), location: 1),
                        ],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )

            // Teal glow — top right
            Circle()
                .fill(Color.teal.opacity(0.20))
                .frame(width: 200, height: 200)
                .blur(radius: 50)
                .offset(x: 140, y: -50)

            VStack(spacing: 14) {
                if let pf = cryptoVM.portfolio {
                    Label(
                        pf.isTestnet ? "TESTNET — No Real Money" : "LIVE CRYPTO",
                        systemImage: pf.isTestnet ? "flask.fill" : "bitcoinsign.circle.fill"
                    )
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background((pf.isTestnet ? Color.teal : Color.orange).opacity(0.15))
                    .foregroundStyle(pf.isTestnet ? .teal : .orange)
                    .clipShape(Capsule())

                    Text("$\(String(format: "%.2f", pf.totalUsdValue))")
                        .font(.system(size: 50, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                        .animation(.spring(duration: 0.45), value: pf.totalUsdValue)

                    HStack(spacing: 5) {
                        Image(systemName: pf.change24hIsPositive
                              ? "arrow.up.right" : "arrow.down.right")
                        Text(pf.change24hFormatted)
                            .font(.headline.weight(.semibold))
                        Text("24h")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .foregroundStyle(pf.change24hIsPositive ? .green : .red)

                    Divider().opacity(0.4)

                    HStack {
                        Label(pf.exchangeId.capitalized, systemImage: "building.2.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        NavigationLink(destination: CryptoSettingsView()) {
                            Label("Manage", systemImage: "gearshape")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.teal)
                        }
                    }
                } else if cryptoVM.isRefreshing {
                    ProgressView("Loading crypto…").padding(.vertical, 30)
                } else {
                    cryptoConnectPrompt
                }
            }
            .frame(maxWidth: .infinity)
            .padding(20)
        }
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .overlay(
            RoundedRectangle(cornerRadius: 28)
                .strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
        )
        .shadow(color: Color.teal.opacity(0.20), radius: 30, y: 12)
    }

    private var cryptoConnectPrompt: some View {
        VStack(spacing: 12) {
            Image(systemName: "bitcoinsign.circle")
                .font(.system(size: 42))
                .foregroundStyle(Color.teal.opacity(0.7))
            Text("Connect a Crypto Exchange")
                .font(.headline)
            Text("Link Binance, Coinbase, Kraken, or Bybit\nin Settings to get started.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            NavigationLink(destination: CryptoSettingsView()) {
                Text("Connect Now")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 11)
                    .background(Color.teal)
                    .clipShape(Capsule())
            }
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var cryptoBalancesSection: some View {
        if let pf = cryptoVM.portfolio, !pf.balances.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                sectionHeader("Holdings", badge: "\(pf.balances.count) coins")

                ForEach(pf.balances.prefix(4)) { b in
                    HStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .fill(Color.teal.opacity(0.12))
                                .frame(width: 44, height: 44)
                            Text(String(b.coin.prefix(3)))
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(.teal)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(b.coin).font(.subheadline.weight(.semibold))
                            Text(b.totalFormatted).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(b.usdFormatted)
                            .font(.subheadline.weight(.semibold))
                    }
                    .padding(14)
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
                }
            }
        }
    }

    @ViewBuilder
    private var cryptoTradesSection: some View {
        if !cryptoVM.trades.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                sectionHeader("Recent Orders", badge: "\(cryptoVM.trades.count)")

                ForEach(cryptoVM.trades.prefix(3)) { t in
                    HStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .fill((t.isBuy ? Color.green : Color.red).opacity(0.12))
                                .frame(width: 38, height: 38)
                            Image(systemName: t.isBuy ? "arrow.down.left" : "arrow.up.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(t.isBuy ? .green : .red)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(t.sideLabel) \(t.symbol)").font(.subheadline.weight(.semibold))
                            Text(t.timestamp, style: .relative).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("$\(String(format: "%.2f", t.cost))")
                            .font(.subheadline.weight(.semibold))
                    }
                    .padding(14)
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - Toolbar
    // ─────────────────────────────────────────────────────────────

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .navigationBarLeading) {
            let updated = mode == .stocks ? vm.lastUpdated : cryptoVM.lastUpdated
            if let updated {
                Text(updated, style: .relative)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        ToolbarItem(placement: .navigationBarTrailing) {
            let busy = mode == .stocks ? vm.isRefreshing : cryptoVM.isRefreshing
            Button {
                Task {
                    if mode == .stocks { await vm.loadAll() }
                    else               { await cryptoVM.loadAll() }
                }
            } label: {
                if busy {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .disabled(busy)
        }
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - Shared helpers
    // ─────────────────────────────────────────────────────────────

    private func sectionHeader(_ title: String, badge: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.headline.weight(.semibold))
            Text(badge)
                .font(.caption)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color(.tertiarySystemBackground))
                .foregroundStyle(.secondary)
                .clipShape(Capsule())
            Spacer()
        }
        .padding(.horizontal, 2)
    }

    @ViewBuilder
    private var toastOverlay: some View {
        if let msg = vm.successMessage ?? vm.errorMessage {
            let isError = vm.errorMessage != nil
            Text(msg)
                .font(.subheadline)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(isError ? Color.red.opacity(0.92) : Color.teal.opacity(0.92))
                .foregroundStyle(.white)
                .clipShape(Capsule())
                .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
                .padding(.bottom, 30)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.spring(duration: 0.35), value: msg)
                .onAppear {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                        withAnimation { vm.clearMessages() }
                    }
                }
        }
    }
}

// ─────────────────────────────────────────────────────────────
// MARK: - Previews
// ─────────────────────────────────────────────────────────────

#Preview("Stocks – Light") {
    DashboardView(viewModel: .preview)
        .environmentObject(CryptoViewModel.preview)
        .environmentObject(PortfolioViewModel())
}

#Preview("Stocks – Dark") {
    DashboardView(viewModel: .preview)
        .environmentObject(CryptoViewModel.preview)
        .environmentObject(PortfolioViewModel())
        .preferredColorScheme(.dark)
}

#Preview("Crypto Mode") {
    DashboardView(viewModel: .preview)
        .environmentObject(CryptoViewModel.preview)
        .environmentObject(PortfolioViewModel())
        .onAppear {
            UserDefaults.standard.set(TradingMode.crypto.rawValue, forKey: "dashboardTradingMode")
        }
}

#Preview("Offline") {
    let vm = DashboardViewModel.preview
    vm.isBackendOnline = false
    vm.errorMessage    = "No response from server."
    return DashboardView(viewModel: vm)
        .environmentObject(CryptoViewModel())
        .environmentObject(PortfolioViewModel())
        .preferredColorScheme(.dark)
}
