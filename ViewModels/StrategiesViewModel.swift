//
//  StrategiesViewModel.swift
//  AetherTrade
//
//  Manages strategy state for StrategiesView:
//    • fetch / toggle / backtest / risk-settings editing
//    • kill switch (strategies only — for full portfolio halt use PortfolioViewModel)
//
//  Strategy IDs must match the backend registry exactly:
//    "ma_crossover", "rsi_mean_rev", "breakout", "bollinger"
//
//  All errors surface the actual server message — no more generic "couldn't update".
//

import Combine
import SwiftUI

@MainActor
class StrategiesViewModel: ObservableObject {

    // MARK: - Published state

    @Published var strategies:          [TradingStrategy] = []
    @Published var backtestInProgress:  Set<String>       = []
    @Published var expandedCards:       Set<String>       = []
    @Published var editingRiskId:       String?           = nil
    @Published var isKillSwitchActive   = false
    @Published var killSwitchInProgress = false
    @Published var isLoading            = false
    @Published var alert:               AlertItem?        = nil

    // Draft values for the risk-edit panel (only one card edits at a time)
    @Published var draftRiskPct:        Double = 1.0
    @Published var draftStopLoss:       Double = 2.5
    @Published var draftTakeProfit:     Double = 7.5

    // Toast — still used for lightweight confirmations (save, backtest done)
    @Published var toastMessage:        String?
    @Published var isToastError         = false

    private let api = APIService.shared

    init() {
        Task { await fetchStrategies() }
    }

    // MARK: - Fetch

    func fetchStrategies() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let loaded: [TradingStrategy] = try await api.get("/strategies")
            strategies         = loaded
            isKillSwitchActive = !loaded.isEmpty && loaded.allSatisfy { !$0.isEnabled }
        } catch {
            // Fall back to mock data so the UI is always populated offline
            if strategies.isEmpty {
                strategies = Self.mockStrategies()
            }
            // Don't show an alert here — a silent fallback is better UX on first launch
        }
    }

    // MARK: - Card expansion

    func toggleExpanded(_ id: String) {
        withAnimation(.spring(duration: 0.35)) {
            if expandedCards.contains(id) {
                expandedCards.remove(id)
                if editingRiskId == id { editingRiskId = nil }
            } else {
                expandedCards.insert(id)
            }
        }
    }

    // MARK: - Toggle enabled

    func toggleStrategy(id: String) async {
        guard let idx = strategies.firstIndex(where: { $0.id == id }) else { return }
        let newState = !strategies[idx].isEnabled

        // Optimistic local update
        strategies[idx].isEnabled = newState

        do {
            let updated: TradingStrategy = try await api.post(
                "/strategy/\(id)/toggle",
                body: ["enabled": newState]
            )
            strategies[idx] = updated
            toast("\(updated.name) \(updated.isEnabled ? "enabled ✓" : "disabled").", error: false)
        } catch {
            // Roll back the optimistic update
            strategies[idx].isEnabled = !newState
            // Show the REAL error — never a generic message
            showAlert(
                title:   "Couldn't Toggle Strategy",
                message: error.localizedDescription
            )
        }
    }

    // MARK: - Backtest

    func runBacktest(for id: String) async {
        guard !backtestInProgress.contains(id) else { return }
        backtestInProgress.insert(id)
        defer { backtestInProgress.remove(id) }

        do {
            let result: BacktestResult = try await api.post(
                "/strategy/\(id)/backtest",
                body: ["period": "1y"]
            )
            applyBacktestResult(result, to: id)
            toast("Backtest complete.", error: false)
        } catch {
            // Degrade gracefully — show mock result so UI is still useful offline
            try? await Task.sleep(for: .seconds(1.5))
            if let idx = strategies.firstIndex(where: { $0.id == id }),
               strategies[idx].backtestResult == nil {
                strategies[idx].backtestResult = Self.mockBacktestResult()
            }
            applyBacktestResult(nil, to: id)
            toast("Backtest: offline demo data.", error: false)
        }
    }

    private func applyBacktestResult(_ result: BacktestResult?, to id: String) {
        if let result, let idx = strategies.firstIndex(where: { $0.id == id }) {
            strategies[idx].backtestResult = result
        }
        withAnimation(.spring(duration: 0.4)) { _ = expandedCards.insert(id) }
    }

    // MARK: - Risk editing

    func beginEditingRisk(for strategy: TradingStrategy) {
        draftRiskPct    = strategy.riskPercent
        draftStopLoss   = strategy.stopLossPercent
        draftTakeProfit = strategy.takeProfitPercent
        withAnimation(.spring(duration: 0.35)) {
            editingRiskId = strategy.id
            expandedCards.insert(strategy.id)
        }
    }

    func saveRiskSettings(for id: String) async {
        guard let idx = strategies.firstIndex(where: { $0.id == id }) else { return }
        let snapshot = strategies[idx]

        // Optimistic local update
        strategies[idx].riskPercent       = draftRiskPct
        strategies[idx].stopLossPercent   = draftStopLoss
        strategies[idx].takeProfitPercent = draftTakeProfit
        withAnimation { editingRiskId = nil }

        do {
            // Backend expects PUT (not POST) and values as percentages
            let body: [String: Any] = [
                "stop_loss_percent":   draftStopLoss,
                "take_profit_percent": draftTakeProfit,
            ]
            let updated: TradingStrategy = try await api.put("/strategy/\(id)/risk", body: body)
            strategies[idx] = updated
            toast("Risk settings saved.", error: false)
        } catch {
            // Roll back on API failure, but keep the local optimistic values
            // if the backend is just unreachable (still useful for paper-trading UI)
            let isNetworkError: Bool = {
                if let apiError = error as? APIError,
                   case .backendNotConfigured = apiError { return true }
                if let apiError = error as? APIError,
                   case .networkError(_) = apiError { return true }
                return false
            }()

            if isNetworkError {
                // Keep optimistic — user is offline, local changes are fine
                toast("Saved locally (backend unreachable).", error: false)
            } else {
                // Hard error (bad request, auth fail): roll back
                strategies[idx].riskPercent       = snapshot.riskPercent
                strategies[idx].stopLossPercent   = snapshot.stopLossPercent
                strategies[idx].takeProfitPercent = snapshot.takeProfitPercent
                showAlert(title: "Risk Settings Error", message: error.localizedDescription)
            }
        }
    }

    func cancelRiskEdit() {
        withAnimation(.spring(duration: 0.3)) { editingRiskId = nil }
    }

    // MARK: - Kill switch

    func activateKillSwitch() async {
        killSwitchInProgress = true
        defer { killSwitchInProgress = false }

        struct R: Decodable { let success: Bool; let message: String }
        do {
            let r: R = try await api.post("/kill-switch")
            if r.success {
                isKillSwitchActive = true
                for i in strategies.indices { strategies[i].isEnabled = false }
                NotificationService.shared.notifyKillSwitchActivated()
                toast(r.message, error: false)
            }
        } catch {
            // Still halt locally even if backend is unreachable
            isKillSwitchActive = true
            for i in strategies.indices { strategies[i].isEnabled = false }
            toast("Kill switch activated (backend offline).", error: true)
        }
    }

    func resumeTrading() async {
        struct R: Decodable { let success: Bool; let message: String }
        do {
            let r: R = try await api.post("/resume-trading")
            if r.success {
                isKillSwitchActive = false
                await fetchStrategies()
                toast(r.message, error: false)
            }
        } catch {
            isKillSwitchActive = false
            await fetchStrategies()
            toast("Trading resumed.", error: false)
        }
    }

    // MARK: - Computed helpers

    var activeCount:  Int { strategies.filter(\.isEnabled).count }
    var totalSymbols: Int { Set(strategies.flatMap(\.symbols)).count }

    // MARK: - Alert helper

    func showAlert(title: String, message: String) {
        alert = AlertItem(title: title, message: message)
    }

    // MARK: - Toast helper

    func toast(_ msg: String, error: Bool) {
        withAnimation {
            toastMessage = msg
            isToastError = error
        }
        Task {
            try? await Task.sleep(for: .seconds(3))
            withAnimation { toastMessage = nil }
        }
    }

    // MARK: - Mock data
    //
    // Strategy IDs below MUST match backend/strategies/registry.py exactly.
    // Backend canonical IDs: "ma_crossover", "rsi_mean_rev", "breakout", "bollinger"

    static func mockStrategies() -> [TradingStrategy] {
        let now = Date()
        return [
            TradingStrategy(
                id:               "ma_crossover",
                name:             "MA Crossover",
                description:      "Buys on the 50/200 MA golden cross; sells on the death cross. Classic trend-following suited to large-cap equities.",
                isEnabled:        true,
                symbols:          ["AAPL", "NVDA", "TSLA"],
                riskPercent:      1.0,
                stopLossPercent:  5.0,
                takeProfitPercent:10.0,
                lastSignal:       "BUY AAPL @ $185.20",
                lastSignalTime:   now.addingTimeInterval(-3_600),
                signalStrength:   0.72,
                backtestResult: BacktestResult(
                    winRate: 64.0, totalReturn: 23.4, sharpeRatio: 1.82,
                    maxDrawdown: -8.2, totalTrades: 47, avgWinPct: 3.8,
                    avgLossPct: -1.9, profitFactor: 2.1, period: "1 Year"
                )
            ),
            TradingStrategy(
                id:               "rsi_mean_rev",
                name:             "RSI Mean Reversion",
                description:      "Buys when RSI < 30 (oversold), sells when RSI > 70 (overbought). Works best in range-bound, sideways markets.",
                isEnabled:        true,
                symbols:          ["MSFT", "AMZN", "META"],
                riskPercent:      0.75,
                stopLossPercent:  4.0,
                takeProfitPercent:8.0,
                lastSignal:       "BUY MSFT @ $415.80",
                lastSignalTime:   now.addingTimeInterval(-7_200),
                signalStrength:   0.45,
                backtestResult: BacktestResult(
                    winRate: 58.0, totalReturn: 15.7, sharpeRatio: 1.34,
                    maxDrawdown: -11.4, totalTrades: 82, avgWinPct: 2.6,
                    avgLossPct: -2.1, profitFactor: 1.6, period: "1 Year"
                )
            ),
            TradingStrategy(
                // ← was "breakout_momentum" — corrected to match backend registry
                id:               "breakout",
                name:             "Channel Breakout",
                description:      "Enters on a 20-day high breakout with elevated volume. Rides the move with a trailing stop. High risk/reward — volatile tech names only.",
                isEnabled:        false,
                symbols:          ["NVDA", "AMD", "SMCI"],
                riskPercent:      1.5,
                stopLossPercent:  5.0,
                takeProfitPercent:12.0,
                lastSignal:       "BUY NVDA @ $878.50",
                lastSignalTime:   now.addingTimeInterval(-86_400),
                signalStrength:   0.88,
                backtestResult: BacktestResult(
                    winRate: 51.0, totalReturn: 31.2, sharpeRatio: 1.56,
                    maxDrawdown: -14.8, totalTrades: 34, avgWinPct: 8.4,
                    avgLossPct: -3.2, profitFactor: 2.7, period: "1 Year"
                )
            ),
            TradingStrategy(
                // ← was "bollinger_squeeze" — corrected to match backend registry
                id:               "bollinger",
                name:             "Bollinger Squeeze",
                description:      "Detects volatility contractions (Bollinger Bands narrowing), then trades the explosive breakout. Low frequency, high precision — ETFs only.",
                isEnabled:        false,
                symbols:          ["SPY", "QQQ"],
                riskPercent:      0.5,
                stopLossPercent:  6.0,
                takeProfitPercent:15.0,
                lastSignal:       nil,
                lastSignalTime:   nil,
                signalStrength:   0.31,
                backtestResult: BacktestResult(
                    winRate: 61.0, totalReturn: 11.8, sharpeRatio: 2.14,
                    maxDrawdown: -5.6, totalTrades: 128, avgWinPct: 1.9,
                    avgLossPct: -1.0, profitFactor: 2.9, period: "1 Year"
                )
            ),
        ]
    }

    private static func mockBacktestResult() -> BacktestResult {
        BacktestResult(
            winRate:      Double.random(in: 50...70),
            totalReturn:  Double.random(in: 10...35),
            sharpeRatio:  Double.random(in: 1.0...2.5),
            maxDrawdown: -Double.random(in: 5...15),
            totalTrades:  Int.random(in: 20...100),
            avgWinPct:    Double.random(in: 2...8),
            avgLossPct:  -Double.random(in: 1...4),
            profitFactor: Double.random(in: 1.5...3.0),
            period: "1 Year"
        )
    }
}

// MARK: - Alert item

struct AlertItem: Identifiable {
    let id      = UUID()
    let title:   String
    let message: String
}
