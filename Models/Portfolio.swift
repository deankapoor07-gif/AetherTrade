//
//  Portfolio.swift
//  AetherTrade
//
//  Overall account summary — equity, cash, and P&L totals.
//  Maps to the JSON from your FastAPI /portfolio endpoint.
//
//  Note on naming: Swift's JSONDecoder(.convertFromSnakeCase) converts
//  "day_pl" → "dayPl" (lowercase l), so we name the properties accordingly.
//

import Foundation

struct Portfolio: Codable {
    let totalValue: Double       // total account equity in dollars
    let cash: Double             // uninvested cash
    let buyingPower: Double      // cash available for new trades
    let dayPl: Double            // today's profit/loss in dollars
    let dayPlPercent: Double     // today's P&L as a percentage
    let totalPl: Double          // all-time profit/loss since account creation
    let isPaperTrading: Bool     // true when using Alpaca's paper trading account
    let isConnected: Bool        // backend successfully connected to Alpaca

    var dayPlIsPositive: Bool { dayPl >= 0 }

    // e.g. "+$1,250.30" or "-$342.10"
    var dayPlFormatted: String {
        let sign = dayPl >= 0 ? "+" : "-"
        return "\(sign)\(abs(dayPl).currencyString)"
    }

    // e.g. "+1.02%" or "-0.28%"
    var dayPlPercentFormatted: String {
        let sign = dayPlPercent >= 0 ? "+" : ""
        return "\(sign)\(String(format: "%.2f", dayPlPercent))%"
    }
}

// MARK: - Shared formatting helper

extension Double {
    /// Formats a dollar amount like "$1,250.30" (no sign, absolute value).
    var currencyString: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencySymbol = "$"
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 2
        return formatter.string(from: NSNumber(value: abs(self)))
            ?? "$\(String(format: "%.2f", abs(self)))"
    }
}
