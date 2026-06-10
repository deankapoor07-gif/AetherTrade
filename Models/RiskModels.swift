//
//  RiskModels.swift
//  AetherTrade
//
//  Swift Codable models for the backend risk management API.
//
//  Endpoint → Swift model mapping
//  ─────────────────────────────────────────────────────────────
//  GET  /risk/status                → PortfolioRiskStatus
//  POST /risk/validate-trade        → TradeValidationResult
//  POST /stock/order (risk_setup)   → StockTradeSetup
//  POST /crypto/order (risk_setup)  → CryptoTradeSetup   (in CryptoModels.swift)
//  POST /kill-switch / /kill-switch/all → KillSwitchResponse
//

import Foundation
import SwiftUI

// ─────────────────────────────────────────────────────────────
// MARK: - Portfolio risk status  (GET /risk/status)
// ─────────────────────────────────────────────────────────────

/// Full portfolio risk snapshot returned by the backend /risk/status endpoint.
/// The iOS app uses this to drive the Risk Dashboard view with live backend data.
struct PortfolioRiskStatus: Codable {

    // Kill switch
    let killSwitchActive:    Bool
    let killSwitchReason:    String
    let killSwitchTime:      String?    // ISO-8601 or nil

    // Overall halt
    let tradingHalted:       Bool
    let haltReason:          String

    // Daily P&L
    let dailyPnlPct:         Double
    let dailyLossLimitPct:   Double     // e.g. -5.0
    let dailyLossProgress:   Double     // 0–1 fraction toward the limit

    // Portfolio drawdown from high-water mark
    let drawdownPct:         Double     // negative = below peak
    let drawdownWarnPct:     Double     // e.g. -10.0
    let drawdownHaltPct:     Double     // e.g. -15.0
    let highWaterMark:       Double

    // Portfolio totals
    let portfolioValue:      Double
    let maxStockPositionPct:  Double    // e.g. 20.0
    let maxCryptoPositionPct: Double    // e.g. 15.0
    let maxRiskPerTradePct:   Double    // e.g. 1.0

    // Session
    let tradesToday:         Int
    let sessionDate:         String?
    let lastSynced:          String?

    // ── Computed helpers ──────────────────────────────────────

    /// True when the daily loss limit has been reached.
    var dailyLossLimitReached: Bool {
        dailyPnlPct <= dailyLossLimitPct
    }

    /// True when portfolio drawdown is in the warning band.
    var inDrawdownWarning: Bool {
        drawdownPct <= drawdownWarnPct && drawdownPct > drawdownHaltPct
    }

    /// True when the drawdown halt threshold is breached.
    var drawdownHaltReached: Bool {
        drawdownPct <= drawdownHaltPct
    }

    /// 0–100 health score mirroring the client-side PortfolioViewModel logic.
    var healthScore: Int {
        guard !killSwitchActive else { return 0 }
        var score = 100
        if tradingHalted             { score -= 40 }
        else if dailyPnlPct < -2    { score -= 20 }
        else if dailyPnlPct < -1    { score -= 10 }
        if drawdownHaltReached       { score -= 30 }
        else if inDrawdownWarning    { score -= 15 }
        return max(score, 0)
    }

    var healthLabel: String {
        switch healthScore {
        case 80...100: return "Healthy"
        case 60..<80:  return "Moderate"
        case 40..<60:  return "Elevated"
        default:       return "High Risk"
        }
    }

    var healthColor: Color {
        switch healthScore {
        case 80...100: return .teal
        case 60..<80:  return .yellow
        case 40..<60:  return .orange
        default:       return .red
        }
    }

    /// Formatted daily P&L string, e.g. "+1.23%" or "-3.45%"
    var dailyPnlFormatted: String {
        let sign = dailyPnlPct >= 0 ? "+" : ""
        return "\(sign)\(String(format: "%.2f", dailyPnlPct))%"
    }

    var dailyPnlIsPositive: Bool { dailyPnlPct >= 0 }
}

// ─────────────────────────────────────────────────────────────
// MARK: - Pre-trade validation  (POST /risk/validate-trade)
// ─────────────────────────────────────────────────────────────

/// Response from the backend when you ask it to validate a trade
/// without actually placing it. Used for UI preview before order confirmation.
struct TradeValidationResult: Codable {
    let approved:  Bool
    let reason:    String
    let warnings:  [String]

    var hasWarnings: Bool { !warnings.isEmpty }
}

// ─────────────────────────────────────────────────────────────
// MARK: - Stock trade setup  (inside POST /stock/order response)
// ─────────────────────────────────────────────────────────────

/// Risk-calculated details for a stock order returned by the backend.
/// When shares == 0 the trade is blocked; check notes[0] for the reason.
struct StockTradeSetup: Codable {
    let symbol:            String
    let side:              String
    let shares:            Int           // 0 = blocked
    let entryPrice:        Double
    let stopLossPrice:     Double
    let takeProfitPrice:   Double
    let trailingStopPct:   Double        // e.g. 3.0 (percentage, not fraction)
    let dollarRisk:        Double        // Max $ that can be lost if stop is hit
    let reward:            Double        // Potential $ profit if TP is hit
    let rewardRiskRatio:   Double        // reward / dollarRisk
    let positionValue:     Double        // shares × entryPrice
    let portfolioPct:      Double        // positionValue / portfolioValue (%)
    let riskPct:           Double        // dollarRisk / portfolioValue (%)
    let profile:           String        // "large_cap", "mid_cap", etc.
    let isBlocked:         Bool
    let stopDistancePct:   Double        // Stop distance as % of entry price
    let notes:             [String]      // Explanatory notes (includes block reason)

    // ── Computed helpers ──────────────────────────────────────

    var isBuy: Bool { side.lowercased() == "buy" }

    /// Human-readable stop-loss label, e.g. "$198.40 (-2.5%)"
    var stopLossLabel: String {
        "$\(String(format: "%.2f", stopLossPrice)) (-\(String(format: "%.1f", stopDistancePct))%)"
    }

    /// Human-readable take-profit label, e.g. "$231.20 (+8.8%)"
    var takeProfitLabel: String {
        let pct = entryPrice > 0
            ? (takeProfitPrice - entryPrice) / entryPrice * 100
            : 0
        return "$\(String(format: "%.2f", takeProfitPrice)) (+\(String(format: "%.1f", pct))%)"
    }

    var dollarRiskFormatted: String { "$\(String(format: "%.2f", dollarRisk))" }
    var rewardFormatted:     String { "$\(String(format: "%.2f", reward))" }
}

// ─────────────────────────────────────────────────────────────
// MARK: - Kill switch  (POST /kill-switch, /kill-switch/all)
// ─────────────────────────────────────────────────────────────

struct KillSwitchResponse: Codable {
    let status:  String?
    let message: String?
    let alpaca:  String?
    let crypto:  String?
}

// ─────────────────────────────────────────────────────────────
// MARK: - Stock order request  (POST /stock/order)
// ─────────────────────────────────────────────────────────────

/// Body sent to POST /stock/order.
/// Either provide `shares` directly OR let the backend auto-size
/// using `riskPct` + `entryPrice`.
struct StockOrderRequest: Codable {
    let symbol:     String
    let side:       String        // "buy" or "sell"
    let orderType:  String        // "market" or "limit"
    let shares:     Int?          // Manual share count (nil = auto-size)
    let entryPrice: Double?       // Required for limit orders or auto-sizing
    let riskPct:    Double?       // Desired risk fraction (0.01 = 1%, auto-sizes shares)
    let stopLoss:   Double?       // Override stop-loss price
}

/// Response from POST /stock/order.
struct StockOrderResponse: Codable {
    let id:           String
    let symbol:       String
    let side:         String
    let shares:       Int
    let price:        Double
    let status:       String
    let orderType:    String
    let timestamp:    String
    let riskSetup:    StockTradeSetup?  // Present when auto-sized via riskPct
}
