//
//  PortfolioViewModel.swift
//  AetherTrade
//
//  Manages portfolio summary, open positions, Alpaca connection,
//  and the global kill switch that persists across app restarts.
//

import Combine
import SwiftUI

// MARK: - RiskAlert

struct RiskAlert: Identifiable {
    enum Severity { case info, warning, critical }
    let id = UUID()
    let severity: Severity
    let title: String
    let message: String
}

// MARK: - PortfolioViewModel

@MainActor
class PortfolioViewModel: ObservableObject {

    // MARK: - Portfolio state

    @Published var portfolio:      Portfolio?
    @Published var positions:      [Position]  = []
    @Published var isLoading       = false
    @Published var errorMessage:   String?
    @Published var lastUpdated:    Date?
    @Published var isBackendOnline = false

    // MARK: - Alpaca connection state

    @Published var alpacaState: AlpacaConnectionState = .disconnected

    var alpacaIsConnected: Bool  { alpacaState.isConnected }
    var alpacaEquity:      Double? {
        if case .connected(let eq, _) = alpacaState { return eq }
        return nil
    }
    var alpacaBuyingPower: Double? {
        if case .connected(_, let bp) = alpacaState { return bp }
        return nil
    }

    // MARK: - Kill switch (global, persistent across app restarts)
    //
    // State is written to UserDefaults immediately so that if the app is killed
    // and relaunched, the overlay shows before the user can interact with anything.
    // On launch, syncKillSwitchStatus() also pings the backend to reconcile state.

    @Published var killSwitchActive:      Bool
    @Published var killSwitchActivatedAt: Date?
    @Published var killSwitchReason:      String
    @Published var killSwitchSummary:     String
    @Published var killSwitchInProgress   = false
    @Published var resumeInProgress       = false

    private enum KSKey {
        static let active      = "ks_active"
        static let activatedAt = "ks_activated_at"   // Double timestamp
        static let reason      = "ks_reason"
        static let summary     = "ks_summary"
    }

    // MARK: - Private

    private let api = APIService.shared
    private var refreshTask: Task<Void, Never>?

    private var refreshInterval: TimeInterval {
        let saved = UserDefaults.standard.double(forKey: AppStorageKeys.refreshInterval)
        return saved > 0 ? saved : 30
    }

    // MARK: - Init

    init() {
        // Load persisted kill switch state BEFORE any UI renders.
        let d = UserDefaults.standard
        self.killSwitchActive      = d.bool(forKey: KSKey.active)
        let ts                     = d.double(forKey: KSKey.activatedAt)
        self.killSwitchActivatedAt = ts > 0 ? Date(timeIntervalSince1970: ts) : nil
        self.killSwitchReason      = d.string(forKey: KSKey.reason)  ?? ""
        self.killSwitchSummary     = d.string(forKey: KSKey.summary) ?? ""

        Task {
            await refresh()
            await syncKillSwitchStatus()
        }
        startAutoRefresh()
    }

    // MARK: - Kill switch — trigger

    /// Activates the emergency stop: cancels all orders, disables all strategies.
    /// State is persisted immediately so the overlay survives app restarts.
    func triggerKillSwitch(reason: String = "Manual emergency stop") async {
        killSwitchInProgress = true
        defer { killSwitchInProgress = false }

        // Decode the richer response from the updated /kill-switch/all endpoint.
        struct KSDetailedResponse: Decodable {
            let success:            Bool
            let message:            String
            let alpacaMessage:      String?
            let cryptoMessage:      String?
            let strategiesDisabled: Int?
            let activatedAt:        String?
            let reason:             String?
        }

        var summary = ""

        do {
            let r: KSDetailedResponse = try await api.post(
                "/kill-switch/all",
                body: ["reason": reason]
            )

            // Build a human-readable summary from what the server actually cancelled.
            var parts: [String] = []
            if let am = r.alpacaMessage, !am.isEmpty { parts.append(am) }
            if let cm = r.cryptoMessage, !cm.isEmpty { parts.append(cm) }
            if let sd = r.strategiesDisabled, sd > 0 {
                parts.append("\(sd) strateg\(sd == 1 ? "y" : "ies") disabled")
            }
            summary = parts.isEmpty ? r.message : parts.joined(separator: " · ")

            if !r.success {
                errorMessage = r.message
                return
            }

        } catch {
            // Server unreachable — still activate the overlay and surface it.
            summary = "Activated locally (server unreachable)"
        }

        persistKillSwitch(active: true, reason: reason, summary: summary)
        NotificationService.shared.notifyKillSwitchActivated()
        await refresh()
    }

    // MARK: - Kill switch — resume

    /// Clears the kill switch and re-enables trading on the backend.
    func resumeFromKillSwitch() async {
        resumeInProgress = true
        defer { resumeInProgress = false }

        struct ResumeResponse: Decodable { let success: Bool; let message: String }

        do {
            let r: ResumeResponse = try await api.post("/resume-trading")
            if !r.success {
                errorMessage = r.message
                return
            }
        } catch {
            // Allow local resume even if server is unreachable.
        }

        persistKillSwitch(active: false, reason: "", summary: "")
        await refresh()
    }

    // MARK: - Kill switch — sync on launch

    /// Queries the backend's /kill-switch/status to reconcile state on launch.
    ///
    /// - If the backend says active and the app didn't know → show overlay.
    /// - If the backend says inactive (e.g. after a server restart) and local
    ///   state still has the kill switch on → DON'T auto-clear; user must
    ///   explicitly resume so they notice the situation.
    func syncKillSwitchStatus() async {
        guard await api.ping() else { return }

        struct KSStatus: Decodable {
            let active:      Bool
            let reason:      String
            let activatedAt: String?
        }

        do {
            let status: KSStatus = try await api.get("/kill-switch/status")
            if status.active && !killSwitchActive {
                let reason = status.reason.isEmpty ? "Remote kill switch" : status.reason
                persistKillSwitch(active: true, reason: reason, summary: "Synced from server")
            }
        } catch {
            // The endpoint might not exist on an older backend version — that's fine.
        }
    }

    // MARK: - Kill switch — persistence helper

    /// Sets kill switch state without persisting — used only in SwiftUI previews.
    func simulateKillSwitch(reason: String, summary: String) {
        killSwitchActive      = true
        killSwitchActivatedAt = Date()
        killSwitchReason      = reason
        killSwitchSummary     = summary
    }

    private func persistKillSwitch(active: Bool, reason: String, summary: String) {
        killSwitchActive      = active
        killSwitchReason      = reason
        killSwitchSummary     = summary
        killSwitchActivatedAt = active ? Date() : nil

        let d = UserDefaults.standard
        d.set(active, forKey: KSKey.active)
        d.set(active ? Date().timeIntervalSince1970 : 0.0, forKey: KSKey.activatedAt)
        d.set(reason,  forKey: KSKey.reason)
        d.set(summary, forKey: KSKey.summary)
    }

    // MARK: - Risk metrics

    var dailyPnlPct: Double { portfolio?.dayPlPercent ?? 0 }

    var dailyLossLimitReached: Bool { dailyPnlPct <= -5.0 }

    var dailyLossProgress: Double {
        guard dailyPnlPct < 0 else { return 0 }
        return min(abs(dailyPnlPct) / 5.0, 1.0)
    }

    var maxPositionConcentration: Double {
        guard let total = portfolio?.totalValue, total > 0 else { return 0 }
        return (positions.map(\.marketValue).max() ?? 0) / total * 100
    }

    var isOverConcentrated: Bool { maxPositionConcentration > 20 }

    var riskScore: Int {
        guard !killSwitchActive else { return 0 }
        var score = 100
        if dailyLossLimitReached               { score -= 40 }
        else if dailyPnlPct < -2              { score -= 20 }
        else if dailyPnlPct < -1              { score -= 10 }
        if isOverConcentrated                 { score -= 20 }
        else if maxPositionConcentration > 15 { score -= 10 }
        if positions.count > 10              { score -= 10 }
        return max(score, 0)
    }

    var riskScoreLabel: String {
        guard !killSwitchActive else { return "Halted" }
        switch riskScore {
        case 80...100: return "Healthy"
        case 60..<80:  return "Moderate"
        case 40..<60:  return "Elevated"
        default:       return "High Risk"
        }
    }

    var riskScoreColor: Color {
        guard !killSwitchActive else { return .red }
        switch riskScore {
        case 80...100: return .teal
        case 60..<80:  return .yellow
        case 40..<60:  return .orange
        default:       return .red
        }
    }

    var riskAlerts: [RiskAlert] {
        var alerts: [RiskAlert] = []

        if killSwitchActive {
            alerts.append(RiskAlert(
                severity: .critical,
                title: "Kill Switch Active",
                message: killSwitchReason.isEmpty ? "Trading is halted." : killSwitchReason
            ))
            return alerts  // kill switch is the only relevant alert when active
        }

        if dailyLossLimitReached {
            alerts.append(RiskAlert(
                severity: .critical,
                title: "Daily Loss Limit Hit",
                message: "Down \(String(format: "%.1f", abs(dailyPnlPct)))% today. New trades are blocked."
            ))
        } else if dailyPnlPct < -2 {
            alerts.append(RiskAlert(
                severity: .warning,
                title: "Daily Loss Warning",
                message: "\(String(format: "%.1f", abs(dailyPnlPct)))% loss today. Circuit breaker triggers at -5%."
            ))
        }

        if isOverConcentrated,
           let biggest = positions.max(by: { $0.marketValue < $1.marketValue }) {
            alerts.append(RiskAlert(
                severity: .warning,
                title: "Concentration Risk",
                message: "\(biggest.symbol) is \(String(format: "%.0f", maxPositionConcentration))% of portfolio. Consider trimming."
            ))
        }

        if portfolio?.isPaperTrading == false, portfolio?.isConnected == true {
            alerts.append(RiskAlert(
                severity: .info,
                title: "Live Trading Active",
                message: "Real money is at risk. All positions and strategies are live."
            ))
        }

        return alerts
    }

    // MARK: - Portfolio refresh

    func refresh() async {
        isLoading    = true
        errorMessage = nil

        isBackendOnline = await api.ping()

        guard isBackendOnline else {
            loadMockData()
            isLoading = false
            return
        }

        do {
            async let pf:  Portfolio  = api.get("/portfolio")
            async let pos: [Position] = api.get("/positions")
            (portfolio, positions) = try await (pf, pos)
            lastUpdated = Date()
        } catch {
            errorMessage = error.localizedDescription
            loadMockData()
        }

        isLoading = false
    }

    func resetAutoRefreshTimer() {
        startAutoRefresh()
    }

    // MARK: - Alpaca connection

    func connectAlpaca(apiKey: String, secretKey: String) async {
        guard !apiKey.isEmpty, !secretKey.isEmpty else {
            alpacaState = .error("Enter both the API key and secret key.")
            return
        }

        alpacaState = .connecting

        do {
            let response: AlpacaConnectionResponse = try await api.post(
                "/connect-alpaca",
                body: ["api_key": apiKey, "secret_key": secretKey]
            )

            if response.success {
                KeychainService.save(apiKey,    for: .alpacaApiKey)
                KeychainService.save(secretKey, for: .alpacaSecretKey)

                alpacaState = .connected(
                    equity:      response.equity      ?? 0,
                    buyingPower: response.buyingPower ?? 0
                )

                await refresh()
            } else {
                alpacaState = .error(response.message)
            }

        } catch {
            alpacaState = .error(error.localizedDescription)
        }
    }

    func disconnectAlpaca() {
        KeychainService.delete(for: .alpacaApiKey)
        KeychainService.delete(for: .alpacaSecretKey)
        alpacaState = .disconnected
    }

    func autoReconnect() async {
        guard
            let savedKey    = KeychainService.load(for: .alpacaApiKey),
            let savedSecret = KeychainService.load(for: .alpacaSecretKey),
            !savedKey.isEmpty, !savedSecret.isEmpty
        else { return }

        guard await api.ping() else { return }

        await connectAlpaca(apiKey: savedKey, secretKey: savedSecret)
    }

    // MARK: - Private helpers

    private func startAutoRefresh() {
        refreshTask?.cancel()
        refreshTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(refreshInterval))
                guard !Task.isCancelled else { break }
                await refresh()
            }
        }
    }

    private func loadMockData() {
        portfolio = Portfolio(
            totalValue:    12_485.67,
            cash:           3_240.50,
            buyingPower:    3_240.50,
            dayPl:            387.45,
            dayPlPercent:       3.21,
            totalPl:        2_485.67,
            isPaperTrading:     true,
            isConnected:       false
        )
        positions = [
            Position(symbol: "AAPL", qty: 12.5,
                     avgEntryPrice: 185.20, currentPrice: 212.45,
                     marketValue: 2_655.63, unrealizedPl:  341.88, unrealizedPlPct: 14.74),
            Position(symbol: "NVDA", qty: 8.0,
                     avgEntryPrice:  98.70, currentPrice: 134.80,
                     marketValue: 1_078.40, unrealizedPl:  288.80, unrealizedPlPct: 36.57),
            Position(symbol: "TSLA", qty: 15.0,
                     avgEntryPrice: 245.10, currentPrice: 258.90,
                     marketValue: 3_883.50, unrealizedPl:  207.00, unrealizedPlPct:  5.63),
        ]
        lastUpdated = Date()
    }
}
