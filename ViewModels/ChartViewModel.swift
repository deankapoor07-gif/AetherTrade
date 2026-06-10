//
//  ChartViewModel.swift
//  AetherTrade
//
//  Manages OHLCV price data and moving average calculations for the chart screen.
//
//  Generates realistic mock candlestick data automatically when the backend
//  is unreachable, so the chart always displays something useful.
//

import Combine
import SwiftUI

// MARK: - Timeframe options

enum Timeframe: String, CaseIterable, Identifiable {
    case oneDay   = "1D"
    case oneWeek  = "1W"
    case oneMonth = "1M"

    var id: String { rawValue }

    // How many bars to generate for mock data
    var mockBarCount: Int {
        switch self {
        case .oneDay:   return 78    // ~6.5 hours of 5-min bars
        case .oneWeek:  return 35    // 5 weeks of daily bars
        case .oneMonth: return 30    // 30 days of daily bars
        }
    }
}

// MARK: - Moving average data point

struct MAPoint: Identifiable {
    let id    = UUID()
    let time:  Date
    let value: Double
}

// MARK: - ViewModel

@MainActor
class ChartViewModel: ObservableObject {

    @Published var priceBars:         [PriceBar] = []
    @Published var ma20Points:        [MAPoint]  = []   // 20-period SMA (orange line)
    @Published var ma50Points:        [MAPoint]  = []   // 50-period SMA (purple line)
    @Published var symbol:            String     = "AAPL"
    @Published var selectedTimeframe: Timeframe  = .oneDay
    @Published var isLoading          = false
    @Published var errorMessage:      String?

    private let api = APIService.shared

    init(symbol: String = "AAPL") {
        self.symbol = symbol
        Task { await fetchPriceData() }
    }

    // MARK: - Public

    func fetchPriceData() async {
        guard !symbol.isEmpty else { return }
        isLoading    = true
        errorMessage = nil

        do {
            let bars: [PriceBar] = try await api.get(
                "/price/\(symbol)?timeframe=\(selectedTimeframe.rawValue)"
            )
            priceBars = bars.sorted { $0.time < $1.time }
        } catch {
            // Backend not available — generate a realistic random walk
            // so the chart screen is never blank.
            priceBars = generateMockBars()
        }

        calculateMovingAverages()
        isLoading = false
    }

    func changeSymbol(_ newSymbol: String) {
        let cleaned = newSymbol.uppercased().trimmingCharacters(in: .whitespaces)
        guard !cleaned.isEmpty else { return }
        symbol = cleaned
        Task { await fetchPriceData() }
    }

    func changeTimeframe(_ tf: Timeframe) {
        selectedTimeframe = tf
        Task { await fetchPriceData() }
    }

    // Y-axis range with a 5% buffer so lines don't touch the edges
    var priceRange: ClosedRange<Double> {
        guard
            let lo = priceBars.map(\.low).min(),
            let hi = priceBars.map(\.high).max(),
            lo < hi
        else { return 0...1 }
        let pad = (hi - lo) * 0.05
        return (lo - pad)...(hi + pad)
    }

    // MARK: - Moving Averages

    private func calculateMovingAverages() {
        let closes = priceBars.map(\.close)
        ma20Points = buildMAPoints(closes: closes, period: 20)
        ma50Points = buildMAPoints(closes: closes, period: 50)
    }

    /// Simple Moving Average: the average closing price over the last `period` bars.
    /// Only starts producing values once `period` bars have accumulated.
    private func buildMAPoints(closes: [Double], period: Int) -> [MAPoint] {
        guard closes.count >= period else { return [] }
        return (period - 1 ..< closes.count).map { i in
            let avg = closes[(i - period + 1)...i].reduce(0, +) / Double(period)
            return MAPoint(time: priceBars[i].time, value: avg)
        }
    }

    // MARK: - Mock bar generation

    /// Generates a random-walk OHLCV series to populate the chart without a backend.
    private func generateMockBars() -> [PriceBar] {
        // Base price varies by symbol so different symbols look different
        var price = basePrice(for: symbol)
        let count = selectedTimeframe.mockBarCount
        let now   = Date()

        return (0..<count).map { i in
            // Step back in time so the most recent bar is on the right
            let daysBack = Double(count - 1 - i)
            let date = Calendar.current.date(
                byAdding: .minute,
                value: -Int(daysBack * minutesPerBar),
                to: now
            ) ?? now

            // Random walk with a small upward drift to look realistic
            price += Double.random(in: -2.5...3.0)
            price  = max(price, 10)   // price floor

            let open  = price + Double.random(in: -1.0...1.0)
            let close = price + Double.random(in: -1.5...1.5)
            let high  = max(open, close) + Double.random(in: 0.1...2.0)
            let low   = min(open, close) - Double.random(in: 0.1...2.0)

            return PriceBar(
                time:   date,
                open:   open,
                high:   high,
                low:    low,
                close:  close,
                volume: Double.random(in: 500_000...10_000_000)
            )
        }
    }

    /// Minutes between bars, based on the selected timeframe.
    private var minutesPerBar: Double {
        switch selectedTimeframe {
        case .oneDay:   return 5       // 5-minute bars
        case .oneWeek:  return 1_440   // daily (1440 min = 1 day)
        case .oneMonth: return 1_440   // daily
        }
    }

    /// A consistent starting price per symbol so the chart looks different per ticker.
    private func basePrice(for symbol: String) -> Double {
        switch symbol.uppercased() {
        case "AAPL": return 212.45
        case "NVDA": return 134.80
        case "TSLA": return 258.90
        case "MSFT": return 425.30
        case "GOOGL": return 175.50
        case "AMZN": return 198.75
        case "SPY":  return 530.00
        default:     return Double.random(in: 50...500)
        }
    }
}
