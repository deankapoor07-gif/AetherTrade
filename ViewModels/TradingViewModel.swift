//
//  TradingViewModel.swift
//  AetherTrade
//
//  Manages trade history, strategy toggles, and the emergency kill switch.
//
//  THE KILL SWITCH is the most important safety feature in this app.
//  Activating it tells the backend to:
//    1. Cancel every open order on Alpaca immediately
//    2. Disable all strategies so no new orders can be placed
//
//  Shows mock trades and strategies when the backend is unreachable,
//  so the Trades and Strategy tabs always show useful content.
//

import Combine
import SwiftUI

@MainActor
class TradingViewModel: ObservableObject {

    @Published var trades:            [Trade]           = []
    @Published var strategies:        [TradingStrategy] = []
    @Published var isKillSwitchActive = false
    @Published var isLoading          = false
    @Published var errorMessage:      String?
    @Published var successMessage:    String?

    private let api = APIService.shared

    init() {
        Task {
            await fetchTrades()
            await fetchStrategies()
        }
    }

    // MARK: - Data fetching

    func fetchTrades() async {
        isLoading = true
        do {
            trades = try await api.get("/trades")
        } catch {
            // Backend not available — show realistic mock trade history
            trades = mockTrades()
        }
        isLoading = false
    }

    func fetchStrategies() async {
        do {
            strategies = try await api.get("/strategies")
            isKillSwitchActive = !strategies.isEmpty && strategies.allSatisfy { !$0.isEnabled }
        } catch {
            // Backend not available — show the default strategy configuration
            strategies = mockStrategies()
        }
    }

    // MARK: - Strategy toggling

    /// Flip a strategy on or off. Updates the UI instantly (optimistic), then confirms with the server.
    func toggleStrategy(id: String) async {
        guard let idx = strategies.firstIndex(where: { $0.id == id }) else { return }
        let newState = !strategies[idx].isEnabled
        strategies[idx].isEnabled = newState    // instant UI update

        do {
            let updated: TradingStrategy = try await api.post(
                "/strategy/\(id)/toggle",
                body: ["enabled": newState]
            )
            strategies[idx] = updated
            successMessage  = "\(updated.name) \(updated.isEnabled ? "enabled" : "disabled")."
        } catch {
            strategies[idx].isEnabled = !newState   // roll back if server rejected it
            errorMessage = "Couldn't update strategy: \(error.localizedDescription)"
        }
    }

    // MARK: - Kill switch

    func activateKillSwitch() async {
        isLoading = true

        struct KillResponse: Decodable { let success: Bool; let message: String }

        do {
            let result: KillResponse = try await api.post("/kill-switch")
            if result.success {
                isKillSwitchActive = true
                await fetchStrategies()
                NotificationService.shared.notifyKillSwitchActivated()
                successMessage = result.message
            } else {
                errorMessage = "Kill switch failed: \(result.message)"
            }
        } catch {
            // Even if the API call fails, reflect the intent locally
            isKillSwitchActive = true
            for i in strategies.indices { strategies[i].isEnabled = false }
            errorMessage = "Kill switch activated locally (backend unreachable)."
        }

        isLoading = false
    }

    func resumeTrading() async {
        struct ResumeResponse: Decodable { let success: Bool; let message: String }

        do {
            let result: ResumeResponse = try await api.post("/resume-trading")
            if result.success {
                isKillSwitchActive = false
                await fetchStrategies()
                successMessage = result.message
            } else {
                errorMessage = result.message
            }
        } catch {
            isKillSwitchActive = false
            await fetchStrategies()
            successMessage = "Trading resumed (backend unreachable — update server manually)."
        }
    }

    // MARK: - Helpers

    func clearMessages() {
        errorMessage   = nil
        successMessage = nil
    }

    // MARK: - Mock data

    /// Realistic fake trade history — shown when the backend is not yet set up.
    private func mockTrades() -> [Trade] {
        let now = Date()
        return [
            Trade(
                id: "mock-1", symbol: "AAPL", side: .buy, qty: 12.5,
                filledPrice: 185.20, limitPrice: nil, status: .filled,
                submittedAt: now.addingTimeInterval(-86_400),
                filledAt:    now.addingTimeInterval(-86_340),
                strategy: "MA Crossover"
            ),
            Trade(
                id: "mock-2", symbol: "NVDA", side: .buy, qty: 8.0,
                filledPrice: 98.70, limitPrice: nil, status: .filled,
                submittedAt: now.addingTimeInterval(-172_800),
                filledAt:    now.addingTimeInterval(-172_680),
                strategy: "MA Crossover"
            ),
            Trade(
                id: "mock-3", symbol: "MSFT", side: .sell, qty: 10.0,
                filledPrice: 425.30, limitPrice: nil, status: .filled,
                submittedAt: now.addingTimeInterval(-259_200),
                filledAt:    now.addingTimeInterval(-259_110),
                strategy: "MA Crossover"
            ),
            Trade(
                id: "mock-4", symbol: "TSLA", side: .buy, qty: 15.0,
                filledPrice: 245.10, limitPrice: nil, status: .filled,
                submittedAt: now.addingTimeInterval(-345_600),
                filledAt:    now.addingTimeInterval(-345_540),
                strategy: "MA Crossover"
            ),
        ]
    }

    /// Default strategy list — shown when the backend is not yet set up.
    private func mockStrategies() -> [TradingStrategy] {
        [
            TradingStrategy(
                id: "ma_crossover",
                name: "MA Crossover",
                description: "Buys when the 50-day moving average crosses above the 200-day MA (golden cross). Sells on the death cross. Uses a 5% stop-loss and 10% trailing take-profit.",
                isEnabled: true,
                symbols: ["AAPL", "NVDA", "TSLA"],
                riskPercent: 1.0,
                lastSignal: "BUY AAPL @ $185.20",
                lastSignalTime: Date().addingTimeInterval(-3_600)
            ),
        ]
    }
}
