//
//  TradingStrategy.swift
//  AetherTrade
//
//  A trading algorithm configured on the backend.
//  Maps to the JSON from your FastAPI /strategies endpoint.
//

import Foundation

// MARK: - BacktestResult

struct BacktestResult: Codable, Equatable {
    let winRate:       Double    // e.g. 64.0 = 64 %
    let totalReturn:   Double    // e.g. 23.4 = +23.4 %
    let sharpeRatio:   Double
    let maxDrawdown:   Double    // e.g. -8.2 (always negative)
    let totalTrades:   Int
    let avgWinPct:     Double    // average winning trade %
    let avgLossPct:    Double    // average losing trade % (negative)
    let profitFactor:  Double    // gross wins / gross losses
    let period:        String    // e.g. "1 Year"

    var winRateLabel:      String { "\(Int(winRate))%" }
    var returnLabel:       String { (totalReturn >= 0 ? "+" : "") + String(format: "%.1f%%", totalReturn) }
    var sharpeLabel:       String { String(format: "%.2f", sharpeRatio) }
    var maxDrawdownLabel:  String { String(format: "%.1f%%", maxDrawdown) }
    var profitFactorLabel: String { String(format: "%.1f×", profitFactor) }
}

// MARK: - TradingStrategy

struct TradingStrategy: Identifiable, Codable {
    let id:                  String
    let name:                String
    let description:         String
    var isEnabled:           Bool
    let symbols:             [String]
    var riskPercent:         Double       // max % of portfolio to risk per trade
    var stopLossPercent:     Double       // stop-loss distance from entry
    var takeProfitPercent:   Double       // take-profit distance from entry
    let lastSignal:          String?      // e.g. "BUY AAPL @ $185.20"
    let lastSignalTime:      Date?
    let signalStrength:      Double?      // 0–1 confidence level; nil = no active signal
    var backtestResult:      BacktestResult?

    // MARK: Codable — new fields decode with safe defaults for backward compatibility

    enum CodingKeys: String, CodingKey {
        case id, name, description, isEnabled, symbols
        case riskPercent, stopLossPercent, takeProfitPercent
        case lastSignal, lastSignalTime, signalStrength, backtestResult
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id                = try c.decode(String.self,    forKey: .id)
        name              = try c.decode(String.self,    forKey: .name)
        description       = try c.decode(String.self,    forKey: .description)
        isEnabled         = try c.decode(Bool.self,      forKey: .isEnabled)
        symbols           = try c.decode([String].self,  forKey: .symbols)
        riskPercent       = try c.decode(Double.self,    forKey: .riskPercent)
        stopLossPercent   = try c.decodeIfPresent(Double.self,         forKey: .stopLossPercent)  ?? 2.5
        takeProfitPercent = try c.decodeIfPresent(Double.self,         forKey: .takeProfitPercent) ?? 7.5
        lastSignal        = try c.decodeIfPresent(String.self,         forKey: .lastSignal)
        lastSignalTime    = try c.decodeIfPresent(Date.self,           forKey: .lastSignalTime)
        signalStrength    = try c.decodeIfPresent(Double.self,         forKey: .signalStrength)
        backtestResult    = try c.decodeIfPresent(BacktestResult.self, forKey: .backtestResult)
    }

    init(
        id:                  String,
        name:                String,
        description:         String,
        isEnabled:           Bool,
        symbols:             [String],
        riskPercent:         Double,
        stopLossPercent:     Double          = 2.5,
        takeProfitPercent:   Double          = 7.5,
        lastSignal:          String?         = nil,
        lastSignalTime:      Date?           = nil,
        signalStrength:      Double?         = nil,
        backtestResult:      BacktestResult? = nil
    ) {
        self.id                = id
        self.name              = name
        self.description       = description
        self.isEnabled         = isEnabled
        self.symbols           = symbols
        self.riskPercent       = riskPercent
        self.stopLossPercent   = stopLossPercent
        self.takeProfitPercent = takeProfitPercent
        self.lastSignal        = lastSignal
        self.lastSignalTime    = lastSignalTime
        self.signalStrength    = signalStrength
        self.backtestResult    = backtestResult
    }

    var riskPercentLabel: String { String(format: "%.1f%%", riskPercent) + " risk/trade" }
    var symbolsLabel:     String { symbols.joined(separator: ", ") }
}
