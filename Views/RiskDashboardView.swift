//
//  RiskDashboardView.swift
//  AetherTrade
//
//  Full-screen risk dashboard showing portfolio health score, daily loss
//  progress, position concentration, active alerts, and the emergency
//  kill switch. Capital preservation lives here.
//

import SwiftUI

struct RiskDashboardView: View {

    @EnvironmentObject private var portfolioVM: PortfolioViewModel
    @State private var showKillSwitchConfirm = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                healthScoreRing
                dailyLossCard
                concentrationCard

                if !portfolioVM.riskAlerts.isEmpty {
                    alertsSection
                }

                killSwitchButton
            }
            .padding(.horizontal)
            .padding(.bottom, 40)
        }
        .navigationTitle("Risk Dashboard")
        .navigationBarTitleDisplayMode(.large)
        .confirmationDialog(
            "Emergency Kill Switch",
            isPresented: $showKillSwitchConfirm,
            titleVisibility: .visible
        ) {
            Button("Cancel All Orders & Stop Strategies", role: .destructive) {
                Task { await portfolioVM.triggerKillSwitch() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will immediately cancel all open orders and disable all active strategies. This cannot be undone.")
        }
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - Health score ring
    // ─────────────────────────────────────────────────────────────

    private var healthScoreRing: some View {
        VStack(spacing: 16) {

            ZStack {
                // Background track
                Circle()
                    .stroke(Color(.tertiarySystemBackground), lineWidth: 18)
                    .frame(width: 170, height: 170)

                // Score arc — animates when the value changes
                Circle()
                    .trim(from: 0, to: CGFloat(portfolioVM.riskScore) / 100)
                    .stroke(
                        portfolioVM.riskScoreColor,
                        style: StrokeStyle(lineWidth: 18, lineCap: .round)
                    )
                    .frame(width: 170, height: 170)
                    .rotationEffect(.degrees(-90))
                    .animation(.spring(duration: 0.8), value: portfolioVM.riskScore)

                // Score label inside the ring
                VStack(spacing: 4) {
                    Text("\(portfolioVM.riskScore)")
                        .font(.system(size: 52, weight: .bold, design: .rounded))
                        .foregroundStyle(portfolioVM.riskScoreColor)
                        .contentTransition(.numericText())
                        .animation(.spring(duration: 0.4), value: portfolioVM.riskScore)
                    Text(portfolioVM.riskScoreLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }

            Text("Portfolio Health Score")
                .font(.headline)

            // Paper / live trading badge
            if let pf = portfolioVM.portfolio {
                Label(
                    pf.isPaperTrading ? "PAPER TRADING" : "LIVE TRADING",
                    systemImage: pf.isPaperTrading ? "flask.fill" : "exclamationmark.triangle.fill"
                )
                .font(.caption.weight(.bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background((pf.isPaperTrading ? Color.orange : Color.red).opacity(0.18))
                .foregroundStyle(pf.isPaperTrading ? .orange : .red)
                .clipShape(Capsule())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - Daily loss card
    // ─────────────────────────────────────────────────────────────

    private var dailyLossCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Daily Loss Limit")
                    .font(.headline)
                Spacer()
                if portfolioVM.dailyLossLimitReached {
                    Text("LIMIT REACHED")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.red)
                }
            }

            // Progress bar toward the -5% circuit breaker
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color(.tertiarySystemBackground))
                        .frame(height: 12)
                    RoundedRectangle(cornerRadius: 5)
                        .fill(portfolioVM.dailyLossLimitReached ? Color.red : Color.orange)
                        .frame(
                            width: geo.size.width * portfolioVM.dailyLossProgress,
                            height: 12
                        )
                        .animation(.spring(duration: 0.5), value: portfolioVM.dailyLossProgress)
                }
            }
            .frame(height: 12)

            HStack {
                Group {
                    if let pf = portfolioVM.portfolio {
                        Text("Today: \(pf.dayPlPercentFormatted)")
                            .foregroundStyle(pf.dayPlIsPositive ? .green : .red)
                    } else {
                        Text("Today: —")
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.subheadline.weight(.semibold))

                Spacer()

                Text("Circuit breaker: -5.0%")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if portfolioVM.dailyLossLimitReached {
                Label("New trades are blocked until tomorrow.", systemImage: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.top, 2)
            }
        }
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - Position concentration card
    // ─────────────────────────────────────────────────────────────

    private var concentrationCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Position Concentration")
                    .font(.headline)
                Spacer()
                if portfolioVM.isOverConcentrated {
                    Text("OVER LIMIT")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.orange)
                }
            }

            if portfolioVM.positions.isEmpty {
                Text("No open positions")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                ForEach(portfolioVM.positions.prefix(6)) { pos in
                    let totalValue = portfolioVM.portfolio?.totalValue ?? 1
                    let fraction = totalValue > 0 ? pos.marketValue / totalValue : 0.0
                    let isOver = fraction > 0.20

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(pos.symbol)
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text("\(String(format: "%.1f", fraction * 100))%")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(isOver ? .orange : .primary)
                        }

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(Color(.tertiarySystemBackground))
                                    .frame(height: 7)
                                // Bar fills 100% at 25% concentration — over limit is clearly full
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(isOver ? Color.orange : Color.teal)
                                    .frame(
                                        width: min(CGFloat(fraction / 0.25), 1.0) * geo.size.width,
                                        height: 7
                                    )
                            }
                        }
                        .frame(height: 7)
                    }
                }

                HStack {
                    Spacer()
                    Text("Max recommended: 20% per position")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 4)
            }
        }
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - Active alerts
    // ─────────────────────────────────────────────────────────────

    private var alertsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Active Alerts")
                .font(.headline)
                .padding(.horizontal, 2)

            ForEach(portfolioVM.riskAlerts) { alert in
                HStack(spacing: 14) {
                    Image(systemName: iconFor(alert.severity))
                        .font(.title3)
                        .foregroundStyle(colorFor(alert.severity))
                        .frame(width: 28)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(alert.title)
                            .font(.subheadline.weight(.semibold))
                        Text(alert.message)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()
                }
                .padding()
                .background(colorFor(alert.severity).opacity(0.07))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(colorFor(alert.severity).opacity(0.25), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
        }
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - Kill switch button
    // ─────────────────────────────────────────────────────────────

    private var killSwitchButton: some View {
        Button {
            showKillSwitchConfirm = true
        } label: {
            HStack(spacing: 12) {
                if portfolioVM.killSwitchInProgress {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: "stop.circle.fill")
                        .font(.title3)
                }
                Text(portfolioVM.killSwitchInProgress
                     ? "Cancelling orders…"
                     : "Emergency Kill Switch")
                    .font(.headline)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(
                portfolioVM.killSwitchInProgress
                    ? Color.gray
                    : Color.red
            )
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .shadow(color: Color.red.opacity(0.4), radius: 8, y: 4)
        }
        .buttonStyle(.plain)
        .disabled(portfolioVM.killSwitchInProgress)
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - Helpers
    // ─────────────────────────────────────────────────────────────

    private func iconFor(_ severity: RiskAlert.Severity) -> String {
        switch severity {
        case .critical: return "xmark.circle.fill"
        case .warning:  return "exclamationmark.triangle.fill"
        case .info:     return "info.circle.fill"
        }
    }

    private func colorFor(_ severity: RiskAlert.Severity) -> Color {
        switch severity {
        case .critical: return .red
        case .warning:  return .orange
        case .info:     return .blue
        }
    }
}

// ─────────────────────────────────────────────────────────────
// MARK: - Previews
// ─────────────────────────────────────────────────────────────

#Preview("Healthy") {
    NavigationStack {
        RiskDashboardView()
            .environmentObject(PortfolioViewModel())
    }
}

#Preview("High Risk") {
    let vm = PortfolioViewModel()
    // Simulate a bad day: -4% loss, one position over 25%
    vm.portfolio = Portfolio(
        totalValue: 10_000, cash: 500, buyingPower: 500,
        dayPl: -400, dayPlPercent: -4.0,
        totalPl: -400, isPaperTrading: true, isConnected: true
    )
    vm.positions = [
        Position(symbol: "AAPL", qty: 10, avgEntryPrice: 200, currentPrice: 260,
                 marketValue: 2_600, unrealizedPl: 600, unrealizedPlPct: 30),
        Position(symbol: "NVDA", qty: 5, avgEntryPrice: 400, currentPrice: 480,
                 marketValue: 2_400, unrealizedPl: 400, unrealizedPlPct: 20),
    ]
    return NavigationStack {
        RiskDashboardView()
            .environmentObject(vm)
    }
}
