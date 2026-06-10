//
//  DashboardViewModel.swift
//  AetherTrade
//
//  Self-contained ViewModel for the Dashboard screen.
//
//  MOCK DATA
//  When the backend is unreachable the app shows realistic demo data
//  automatically, so the screen is never blank. Configure the backend
//  URL in Settings to switch to live data on the next refresh.
//

import Combine
import SwiftUI

// MARK: - TradingMode

/// Which asset class the Dashboard is showing.
/// Persisted in @AppStorage so the last selection survives app restarts.
enum TradingMode: String, CaseIterable {
    case stocks = "stocks"
    case crypto = "crypto"

    var label: String {
        switch self {
        case .stocks: return "Stocks"
        case .crypto: return "Crypto"
        }
    }

    var icon: String {
        switch self {
        case .stocks: return "chart.bar.fill"
        case .crypto: return "bitcoinsign.circle.fill"
        }
    }
}

// MARK: - ChartTimeframe

enum ChartTimeframe: String, CaseIterable {
    case oneDay   = "1D"
    case oneWeek  = "1W"
    case oneMonth = "1M"
    case threeMonths = "3M"

    var apiValue: String { rawValue }
    var barCount: Int {
        switch self {
        case .oneDay:       return 78    // ~5-min bars
        case .oneWeek:      return 35
        case .oneMonth:     return 30
        case .threeMonths:  return 90
        }
    }
}

@MainActor
class DashboardViewModel: ObservableObject {

    // MARK: - Published state

    @Published var portfolio:        Portfolio?        = nil
    @Published var positions:        [Position]        = []
    @Published var strategies:       [TradingStrategy] = []
    @Published var chartBars:        [PriceBar]        = []
    @Published var chartSymbol:      String            = "AAPL"
    @Published var selectedTimeframe: ChartTimeframe   = .oneMonth

    @Published var isRefreshing:     Bool              = false
    @Published var isBackendOnline:  Bool              = false
    @Published var errorMessage:     String?           = nil
    @Published var successMessage:   String?           = nil
    @Published var lastUpdated:      Date?             = nil

    // MARK: - Dependencies

    private let api = APIService.shared

    // MARK: - Init

    /// Standard init — schedules a data load on the next run-loop tick.
    /// `nonisolated` is required because SwiftUI may call this from a
    /// non-main-actor context when setting up @StateObject.
    nonisolated init() {
        Task { @MainActor [weak self] in
            await self?.loadAll()
        }
    }

    /// Preview-only init — skips all network calls.
    nonisolated private init(preview: Bool) { }

    // MARK: - Load all

    /// Ping the backend, then fire 4 requests concurrently.
    /// Falls back to mock data if the server is unreachable.
    func loadAll() async {
        isRefreshing = true
        errorMessage = nil

        isBackendOnline = await api.ping()

        guard isBackendOnline else {
            loadMockData()
            isRefreshing = false
            return
        }

        do {
            async let pfFetch:    Portfolio         = api.get("/portfolio")
            async let posFetch:   [Position]        = api.get("/positions")
            async let stratFetch: [TradingStrategy] = api.get("/strategies")
            async let barsFetch:  [PriceBar]        = api.get("/price/\(chartSymbol)?timeframe=\(selectedTimeframe.apiValue)")

            let (pf, pos, strats, bars) = try await (pfFetch, posFetch, stratFetch, barsFetch)

            portfolio        = pf
            positions        = pos
            strategies       = strats
            chartBars        = bars.sorted { $0.time < $1.time }
            lastUpdated      = Date()

        } catch {
            errorMessage = error.localizedDescription
            loadMockData()
        }

        isRefreshing = false
    }

    // MARK: - Chart

    /// Switch the chart to a new symbol, keeping the current timeframe.
    func loadChart(for symbol: String) {
        let s = symbol.uppercased().trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return }
        chartSymbol = s
        fetchChartBars()
    }

    /// Change the chart timeframe and reload bars.
    func selectTimeframe(_ tf: ChartTimeframe) {
        selectedTimeframe = tf
        fetchChartBars()
    }

    private func fetchChartBars() {
        Task {
            do {
                let bars: [PriceBar] = try await api.get(
                    "/price/\(chartSymbol)?timeframe=\(selectedTimeframe.apiValue)"
                )
                chartBars = bars.sorted { $0.time < $1.time }
            } catch {
                chartBars = Self.mockPriceBars(
                    startPrice: Double.random(in: 100...500),
                    count: selectedTimeframe.barCount
                )
            }
        }
    }

    // MARK: - Strategy toggle

    /// Optimistic toggle: flip the UI immediately, revert on server rejection.
    func toggleStrategy(id: String) async {
        guard let idx = strategies.firstIndex(where: { $0.id == id }) else { return }

        let newState = !strategies[idx].isEnabled
        strategies[idx].isEnabled = newState

        do {
            let updated: TradingStrategy = try await api.post(
                "/strategy/\(id)/toggle",
                body: ["enabled": newState]
            )
            strategies[idx] = updated
            successMessage  = "\(updated.name) \(updated.isEnabled ? "enabled" : "disabled")."
        } catch {
            strategies[idx].isEnabled = !newState
            errorMessage = "Toggle failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Computed chart helpers

    var chartIsUp: Bool {
        guard let first = chartBars.first?.close,
              let last  = chartBars.last?.close else { return true }
        return last >= first
    }

    var chartPriceRange: ClosedRange<Double> {
        guard
            let lo = chartBars.map(\.low).min(),
            let hi = chartBars.map(\.high).max(),
            lo < hi
        else { return 0...1 }
        let pad = (hi - lo) * 0.08
        return (lo - pad)...(hi + pad)
    }

    /// "+$3.20 (+1.77%)" or "–$1.50 (–0.82%)"
    var chartChangeLabel: String {
        guard let first = chartBars.first?.close,
              let last  = chartBars.last?.close,
              first > 0 else { return "—" }
        let change = last - first
        let pct    = (change / first) * 100
        let sign   = change >= 0 ? "+" : ""
        return "\(sign)$\(String(format: "%.2f", change)) (\(sign)\(String(format: "%.2f", pct))%)"
    }

    // MARK: - Messages

    func clearMessages() {
        errorMessage   = nil
        successMessage = nil
    }

    // MARK: - Mock data

    private func loadMockData() {
        portfolio = Portfolio(
            totalValue:   18_742.30,
            cash:          4_610.80,
            buyingPower:   4_610.80,
            dayPl:           523.45,
            dayPlPercent:      2.87,
            totalPl:       3_742.30,
            isPaperTrading:    true,
            isConnected:      false
        )

        positions = [
            Position(symbol: "AAPL", qty: 12,
                     avgEntryPrice: 185.20, currentPrice: 212.45,
                     marketValue: 2_549.40, unrealizedPl:  326.90, unrealizedPlPct: 14.74),
            Position(symbol: "NVDA", qty: 8,
                     avgEntryPrice:  98.70, currentPrice: 134.80,
                     marketValue: 1_078.40, unrealizedPl:  288.80, unrealizedPlPct: 36.57),
            Position(symbol: "TSLA", qty: 15,
                     avgEntryPrice: 245.10, currentPrice: 258.90,
                     marketValue: 3_883.50, unrealizedPl:  207.00, unrealizedPlPct:  5.63),
            Position(symbol: "MSFT", qty: 5,
                     avgEntryPrice: 380.50, currentPrice: 415.20,
                     marketValue: 2_076.00, unrealizedPl:  173.50, unrealizedPlPct:  9.12),
        ]

        strategies = [
            TradingStrategy(
                id: "ma_crossover", name: "MA Crossover",
                description: "Buys on golden cross (50-day MA crosses above 200-day). Stop-loss 5%, trailing take-profit 10%.",
                isEnabled: true, symbols: ["AAPL", "NVDA", "TSLA"],
                riskPercent: 1.0,
                lastSignal: "BUY AAPL @ $185.20",
                lastSignalTime: Date().addingTimeInterval(-3_600)
            ),
            TradingStrategy(
                id: "rsi_oversold", name: "RSI Mean Reversion",
                description: "Buys when 14-day RSI drops below 30 (oversold). Hard stop at 3%, take-profit at 8%.",
                isEnabled: false, symbols: ["SPY", "QQQ"],
                riskPercent: 0.5,
                lastSignal: "WATCHING — No signal",
                lastSignalTime: Date().addingTimeInterval(-86_400)
            ),
        ]

        chartBars   = Self.mockPriceBars(startPrice: 212.45, count: selectedTimeframe.barCount)
        lastUpdated = Date()
    }

    /// Generates a random-walk OHLCV series for preview / offline mode.
    static func mockPriceBars(startPrice: Double = 180.0, count: Int = 30) -> [PriceBar] {
        var price = startPrice
        let now   = Date()
        return (0..<count).map { i in
            let date  = Calendar.current.date(byAdding: .day, value: i - count + 1, to: now) ?? now
            price    += Double.random(in: -2.5...3.2)
            price     = max(price, 10)
            let open  = price + Double.random(in: -1.0...1.0)
            let close = price + Double.random(in: -1.5...1.5)
            let high  = max(open, close) + Double.random(in: 0.1...1.5)
            let low   = min(open, close) - Double.random(in: 0.1...1.5)
            return PriceBar(
                time: date, open: open, high: high,
                low: low, close: close,
                volume: Double.random(in: 800_000...5_000_000)
            )
        }
    }

    // MARK: - Preview

    @MainActor
    static var preview: DashboardViewModel {
        let vm = DashboardViewModel(preview: true)
        vm.isBackendOnline = true
        vm.loadMockData()
        return vm
    }
}
