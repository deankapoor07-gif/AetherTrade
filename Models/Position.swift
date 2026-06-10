//
//  Position.swift
//  AetherTrade
//
//  An open stock position — shares we currently hold.
//  Maps to the JSON from your FastAPI /positions endpoint.
//

import Foundation

struct Position: Identifiable, Codable {
    // Using symbol as the ID is safe because you can only hold
    // one position per symbol at a time in Alpaca.
    var id: String { symbol }

    let symbol: String
    let qty: Double
    let avgEntryPrice: Double    // average price paid per share
    let currentPrice: Double     // most recent market price
    let marketValue: Double      // qty × currentPrice
    let unrealizedPl: Double     // profit/loss in dollars (not yet banked)
    let unrealizedPlPct: Double  // profit/loss as a percentage

    var isProfit: Bool { unrealizedPl >= 0 }

    // e.g. "+2.34%" or "-1.05%"
    var plPercentString: String {
        let sign = unrealizedPlPct >= 0 ? "+" : ""
        return "\(sign)\(String(format: "%.2f", unrealizedPlPct))%"
    }

    // e.g. "+$234.50" or "-$105.20"
    var plDollarString: String {
        let sign = unrealizedPl >= 0 ? "+" : ""
        return "\(sign)$\(String(format: "%.2f", abs(unrealizedPl)))"
    }
}
