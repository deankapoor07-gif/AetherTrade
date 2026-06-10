//
//  StrategiesView.swift
//  AetherTrade
//
//  Card-based strategy management screen.
//
//  Each card shows:
//    • Signal strength bar (confidence indicator)
//    • Risk parameters (risk %, stop-loss, take-profit)
//    • Symbol chips
//    • Expandable backtest results panel (win rate, return, Sharpe, etc.)
//    • Inline risk-settings editor with reward:risk preview
//    • Enable/disable toggle with safety confirmation
//

import SwiftUI

// MARK: - StrategiesView

struct StrategiesView: View {

    @StateObject  private var vm          = StrategiesViewModel()
    @EnvironmentObject private var portfolioVM: PortfolioViewModel

    @State private var showKillConfirm = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color(.systemGroupedBackground).ignoresSafeArea()

                ScrollView {
                    LazyVStack(spacing: 0) {
                        statsHeader
                            .padding(.horizontal, 16)
                            .padding(.top, 8)
                            .padding(.bottom, 18)

                        if vm.strategies.isEmpty && vm.isLoading {
                            loadingPlaceholder
                        } else {
                            ForEach(vm.strategies) { strategy in
                                StrategyCard(strategy: strategy, vm: vm)
                                    .padding(.horizontal, 16)
                                    .padding(.bottom, 14)
                            }
                        }

                        killSwitchSection
                            .padding(.horizontal, 16)
                            .padding(.bottom, 44)
                    }
                }
                .refreshable { await vm.fetchStrategies() }
            }
            .navigationTitle("Strategies")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    if vm.isLoading {
                        ProgressView().controlSize(.small).tint(.teal)
                    }
                }
            }
            .confirmationDialog(
                "Activate Kill Switch?",
                isPresented: $showKillConfirm,
                titleVisibility: .visible
            ) {
                Button("Stop All Trading Now", role: .destructive) {
                    Task {
                        await portfolioVM.triggerKillSwitch(reason: "Manual stop from Strategies tab")
                        await vm.fetchStrategies()
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This immediately cancels all open orders and disables every strategy. You can re-enable them manually.")
            }
            .alert(item: $vm.alert) { a in
                Alert(title: Text(a.title), message: Text(a.message), dismissButton: .default(Text("OK")))
            }
            .overlay(alignment: .bottom) { toastOverlay }
        }
    }

    // MARK: - Stats header

    private var statsHeader: some View {
        HStack(spacing: 0) {
            statCell(value: "\(vm.activeCount)",       label: "Active",   color: .teal)
            Divider().frame(height: 30).opacity(0.25).padding(.horizontal, 10)
            statCell(value: "\(vm.strategies.count)",  label: "Total",    color: Color(.secondaryLabel))
            Divider().frame(height: 30).opacity(0.25).padding(.horizontal, 10)
            statCell(value: "\(vm.totalSymbols)",      label: "Symbols",  color: Color(.secondaryLabel))
            Spacer()

            if vm.isKillSwitchActive || portfolioVM.killSwitchActive {
                HStack(spacing: 5) {
                    Image(systemName: "stop.circle.fill")
                    Text("Halted")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.red)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(Color.red.opacity(0.12))
                .clipShape(Capsule())
            }
        }
    }

    private func statCell(value: String, label: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.weight(.bold)).foregroundStyle(color)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
    }

    // MARK: - Kill switch section

    private var killSwitchSection: some View {
        VStack(spacing: 12) {
            Divider().padding(.bottom, 4)

            if portfolioVM.killSwitchActive || vm.isKillSwitchActive {
                Button {
                    Task {
                        await portfolioVM.resumeFromKillSwitch()
                        await vm.fetchStrategies()
                    }
                } label: {
                    HStack(spacing: 10) {
                        if portfolioVM.resumeInProgress {
                            ProgressView().tint(.white).controlSize(.small)
                        } else {
                            Image(systemName: "play.circle.fill").font(.title3)
                        }
                        Text(portfolioVM.resumeInProgress ? "Resuming…" : "Resume Trading").font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(LinearGradient(
                        colors: [.green.opacity(0.9), .teal.opacity(0.85)],
                        startPoint: .leading, endPoint: .trailing
                    ))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .shadow(color: .green.opacity(0.3), radius: 12, y: 6)
                }
                .disabled(portfolioVM.resumeInProgress)

            } else {
                Button { showKillConfirm = true } label: {
                    HStack(spacing: 10) {
                        if portfolioVM.killSwitchInProgress {
                            ProgressView().tint(.white).controlSize(.small)
                        } else {
                            Image(systemName: "stop.circle.fill").font(.title3)
                        }
                        Text("Kill Switch — Stop All Trading").font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(LinearGradient(
                        colors: [Color.red.opacity(0.85), Color.red.opacity(0.7)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .shadow(color: .red.opacity(0.25), radius: 12, y: 6)
                }
                .disabled(portfolioVM.killSwitchInProgress)

                Text("Immediately cancels all open orders and disables every strategy.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    // MARK: - Loading placeholder

    private var loadingPlaceholder: some View {
        ForEach(0..<4, id: \.self) { _ in
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemGroupedBackground))
                .frame(height: 175)
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
                .opacity(0.5)
        }
    }

    // MARK: - Toast overlay

    @ViewBuilder
    private var toastOverlay: some View {
        if let msg = vm.toastMessage {
            Text(msg)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .background(
                    Capsule().fill(vm.isToastError
                                   ? Color.red.opacity(0.9)
                                   : Color.teal.opacity(0.9))
                )
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
                .padding(.bottom, 28)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

// MARK: - StrategyCard

struct StrategyCard: View {

    let strategy: TradingStrategy
    @ObservedObject var vm: StrategiesViewModel

    @State private var showEnableConfirm = false

    private var isExpanded:    Bool { vm.expandedCards.contains(strategy.id) }
    private var isEditingRisk: Bool { vm.editingRiskId == strategy.id }
    private var isBacktesting: Bool { vm.backtestInProgress.contains(strategy.id) }

    var body: some View {
        VStack(spacing: 0) {
            // ── Main card body ──
            VStack(alignment: .leading, spacing: 14) {
                headerRow
                signalBar
                symbolChips
                riskParamRow
                if let signal = strategy.lastSignal { lastSignalRow(signal) }
                actionRow
            }
            .padding(18)

            // ── Expandable panel ──
            if isExpanded {
                if isEditingRisk {
                    riskEditPanel
                        .transition(.opacity.combined(with: .move(edge: .top)))
                } else if let bt = strategy.backtestResult {
                    backtestPanel(bt)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemGroupedBackground))
                .overlay(alignment: .leading) {
                    // Coloured left accent bar in the strategy's theme colour
                    RoundedRectangle(cornerRadius: 3)
                        .fill(accentColor)
                        .frame(width: 3)
                        .padding(.vertical, 18)
                        .padding(.leading, 1)
                        .opacity(strategy.isEnabled ? 1.0 : 0.28)
                }
        )
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(
                    strategy.isEnabled
                        ? accentColor.opacity(0.28)
                        : Color.white.opacity(0.07),
                    lineWidth: 1
                )
        )
        .shadow(color: .black.opacity(0.14), radius: 8, x: 0, y: 4)
        .confirmationDialog(
            "Enable \(strategy.name)?",
            isPresented: $showEnableConfirm,
            titleVisibility: .visible
        ) {
            Button("Enable Strategy") {
                Task { await vm.toggleStrategy(id: strategy.id) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This strategy will be allowed to place paper trades. Confirm your risk settings are correct first.")
        }
    }

    // MARK: - Header row

    private var headerRow: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(accentColor.opacity(0.14))
                    .frame(width: 44, height: 44)
                Image(systemName: iconName)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(accentColor)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Text(strategy.name)
                        .font(.headline)
                    Text(categoryLabel)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(accentColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(accentColor.opacity(0.12))
                        .clipShape(Capsule())
                }
                Text(strategy.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 4)

            Toggle("", isOn: Binding(
                get: { strategy.isEnabled },
                set: { newVal in
                    if newVal { showEnableConfirm = true }
                    else { Task { await vm.toggleStrategy(id: strategy.id) } }
                }
            ))
            .labelsHidden()
            .tint(.teal)
        }
    }

    // MARK: - Signal strength bar

    @ViewBuilder
    private var signalBar: some View {
        if let strength = strategy.signalStrength {
            let sColor = signalColor(strength)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Text("Signal Strength")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(signalLabel(strength))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(sColor)
                    Text("·")
                        .foregroundStyle(Color(.tertiaryLabel))
                    Text("\(Int(strength * 100))%")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(sColor)
                        .monospacedDigit()
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color(.systemFill))
                        Capsule()
                            .fill(LinearGradient(
                                colors: [sColor.opacity(0.65), sColor],
                                startPoint: .leading, endPoint: .trailing
                            ))
                            .frame(width: geo.size.width * strength)
                    }
                }
                .frame(height: 5)
                .animation(.easeOut(duration: 0.7), value: strength)
            }
        }
    }

    // MARK: - Symbol chips

    private var symbolChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(strategy.symbols, id: \.self) { sym in
                    Text(sym)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.teal.opacity(0.12))
                        .foregroundStyle(.teal)
                        .clipShape(Capsule())
                }
            }
        }
    }

    // MARK: - Risk parameter row (3 inline metrics)

    private var riskParamRow: some View {
        HStack(spacing: 0) {
            riskMetric(
                icon: "exclamationmark.triangle.fill",
                label: "Risk",
                value: String(format: "%.2f%%", strategy.riskPercent),
                color: .orange
            )
            Divider().frame(height: 26).opacity(0.25).padding(.horizontal, 10)
            riskMetric(
                icon: "arrow.down.circle.fill",
                label: "Stop",
                value: String(format: "%.1f%%", strategy.stopLossPercent),
                color: .red.opacity(0.8)
            )
            Divider().frame(height: 26).opacity(0.25).padding(.horizontal, 10)
            riskMetric(
                icon: "arrow.up.circle.fill",
                label: "Target",
                value: String(format: "%.1f%%", strategy.takeProfitPercent),
                color: Color(.systemGreen)
            )
            Spacer()
            // Reward:risk badge
            let rr = strategy.takeProfitPercent / max(strategy.stopLossPercent, 0.01)
            Text(String(format: "%.1f:1 R:R", rr))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(rr >= 2 ? .teal : .orange)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background((rr >= 2 ? Color.teal : Color.orange).opacity(0.10))
                .clipShape(Capsule())
        }
    }

    private func riskMetric(icon: String, label: String, value: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.caption2).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(.caption2).foregroundStyle(.secondary)
                Text(value).font(.caption.weight(.bold)).monospacedDigit()
            }
        }
    }

    // MARK: - Last signal row

    private func lastSignalRow(_ signal: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(Color.teal).frame(width: 5, height: 5)
            Text(signal).font(.caption2).foregroundStyle(.secondary)
            if let t = strategy.lastSignalTime {
                Text("·").font(.caption2).foregroundStyle(Color(.tertiaryLabel))
                Text(t, style: .relative).font(.caption2).foregroundStyle(.secondary)
                Text("ago").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Action row (Backtest · Risk · Chevron)

    private var actionRow: some View {
        HStack(spacing: 8) {
            // Backtest button
            Button {
                Task { await vm.runBacktest(for: strategy.id) }
            } label: {
                HStack(spacing: 5) {
                    if isBacktesting {
                        ProgressView().controlSize(.mini).tint(accentColor)
                    } else {
                        Image(systemName: "chart.xyaxis.line").font(.caption.weight(.semibold))
                    }
                    Text(isBacktesting ? "Running…" : "Backtest")
                        .font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(accentColor.opacity(0.11))
                .foregroundStyle(accentColor)
                .clipShape(Capsule())
            }
            .disabled(isBacktesting)

            // Risk settings button
            Button { vm.beginEditingRisk(for: strategy) } label: {
                HStack(spacing: 5) {
                    Image(systemName: "slider.horizontal.3").font(.caption.weight(.semibold))
                    Text("Risk").font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color.orange.opacity(0.10))
                .foregroundStyle(.orange)
                .clipShape(Capsule())
            }

            Spacer()

            // Expand/collapse chevron — only when there's content to show
            let canExpand = strategy.backtestResult != nil || isEditingRisk
            Button { vm.toggleExpanded(strategy.id) } label: {
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(8)
                    .background(Color(.systemFill))
                    .clipShape(Circle())
            }
            .disabled(!canExpand)
            .opacity(canExpand ? 1.0 : 0.35)
        }
    }

    // MARK: - Backtest results panel

    private func backtestPanel(_ bt: BacktestResult) -> some View {
        VStack(spacing: 14) {
            Divider().padding(.horizontal, 18)

            VStack(alignment: .leading, spacing: 12) {
                // Panel header
                HStack {
                    Label("Backtest Results", systemImage: "chart.xyaxis.line")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(accentColor)
                    Spacer()
                    Text(bt.period)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                // Stats grid — 3 columns × 2 rows
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible()), count: 3),
                    spacing: 8
                ) {
                    btStat("Win Rate",  bt.winRateLabel,      bt.winRate >= 55  ? .teal   : .orange)
                    btStat("Return",    bt.returnLabel,       bt.totalReturn >= 0 ? .teal : .red)
                    btStat("Sharpe",    bt.sharpeLabel,       bt.sharpeRatio >= 1.5 ? .teal : .yellow)
                    btStat("Max DD",    bt.maxDrawdownLabel,  .red)
                    btStat("Trades",    "\(bt.totalTrades)",  Color(.secondaryLabel))
                    btStat("P.Factor",  bt.profitFactorLabel, bt.profitFactor >= 2 ? .teal : .yellow)
                }

                // Win / Loss ratio bar
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Label("Win \(Int(bt.winRate))%",       systemImage: "circle.fill")
                            .font(.caption2).foregroundStyle(.secondary)
                            .labelStyle(.titleAndIcon)
                        Spacer()
                        Label("Loss \(Int(100 - bt.winRate))%", systemImage: "circle.fill")
                            .font(.caption2).foregroundStyle(.secondary)
                            .foregroundStyle(.red.opacity(0.7))
                    }
                    GeometryReader { geo in
                        HStack(spacing: 2) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.teal.opacity(0.75))
                                .frame(width: geo.size.width * (bt.winRate / 100))
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.red.opacity(0.35))
                        }
                    }
                    .frame(height: 8)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 16)
        }
        .background(accentColor.opacity(0.04))
    }

    private func btStat(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(color)
                .monospacedDigit()
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .background(Color(.systemFill).opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Risk edit panel

    private var riskEditPanel: some View {
        VStack(spacing: 14) {
            Divider().padding(.horizontal, 18)

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("Adjust Risk Settings", systemImage: "slider.horizontal.3")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                    Spacer()
                    Text("Saved to backend")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                riskStepper("Risk Per Trade", $vm.draftRiskPct,    0.25...2.0,  0.25, "%")
                riskStepper("Stop-Loss",      $vm.draftStopLoss,   1.0...10.0,  0.5,  "%")
                riskStepper("Take-Profit",    $vm.draftTakeProfit, 2.0...20.0,  0.5,  "%")

                // Live reward:risk feedback
                let rr = vm.draftTakeProfit / max(vm.draftStopLoss, 0.01)
                HStack(spacing: 5) {
                    Image(systemName: rr >= 2 ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(rr >= 2 ? .teal : .orange)
                    Text(rr >= 2
                         ? "R:R \(String(format: "%.1f", rr))× — Good"
                         : "R:R \(String(format: "%.1f", rr))× — Low. Raise target or lower stop.")
                        .font(.caption)
                        .foregroundStyle(rr >= 2 ? Color(.secondaryLabel) : Color.orange)
                }
                .font(.caption)

                // Save / Cancel buttons
                HStack(spacing: 10) {
                    Button("Cancel") { vm.cancelRiskEdit() }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Color(.systemFill))
                        .foregroundStyle(.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 12))

                    Button {
                        Task { await vm.saveRiskSettings(for: strategy.id) }
                    } label: {
                        Text("Save")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(Color.orange)
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 16)
        }
        .background(Color.orange.opacity(0.04))
    }

    private func riskStepper(
        _ label: String,
        _ value: Binding<Double>,
        _ range: ClosedRange<Double>,
        _ step: Double,
        _ suffix: String
    ) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Stepper(value: value, in: range, step: step) {
                Text(String(format: "%.2f", value.wrappedValue) + suffix)
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .frame(minWidth: 56, alignment: .trailing)
            }
        }
    }

    // MARK: - Strategy identity (icon / color / category from id)

    private var iconName: String {
        switch strategy.id {
        case "ma_crossover": return "chart.line.uptrend.xyaxis"
        case "rsi_mean_rev": return "arrow.up.arrow.down.circle.fill"
        case "breakout":     return "bolt.circle.fill"
        case "bollinger":    return "waveform.badge.magnifyingglass"
        default:             return "cpu.fill"
        }
    }

    private var accentColor: Color {
        switch strategy.id {
        case "ma_crossover": return .teal
        case "rsi_mean_rev": return .purple
        case "breakout":     return .orange
        case "bollinger":    return .blue
        default:             return .gray
        }
    }

    private var categoryLabel: String {
        switch strategy.id {
        case "ma_crossover": return "Trend"
        case "rsi_mean_rev": return "Mean Rev."
        case "breakout":     return "Momentum"
        case "bollinger":    return "Volatility"
        default:             return "Strategy"
        }
    }

    // MARK: - Signal colour / label

    private func signalColor(_ s: Double) -> Color {
        switch s {
        case 0.75...: return .teal
        case 0.5..<0.75: return .yellow
        case 0.25..<0.5: return .orange
        default: return .red
        }
    }

    private func signalLabel(_ s: Double) -> String {
        switch s {
        case 0.75...: return "Strong"
        case 0.5..<0.75: return "Moderate"
        case 0.25..<0.5: return "Weak"
        default: return "Minimal"
        }
    }
}

// MARK: - Previews

#Preview("Strategies — Dark") {
    StrategiesView()
        .environmentObject(PortfolioViewModel())
        .preferredColorScheme(.dark)
}

#Preview("Strategies — Light") {
    StrategiesView()
        .environmentObject(PortfolioViewModel())
}
