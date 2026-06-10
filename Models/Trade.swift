//
//  Trade.swift
//  AetherTrade
//
//  A single buy or sell order — pending or filled.
//  Mirrors the JSON shape returned by your FastAPI /trades endpoint.
//

import Foundation

struct Trade: Identifiable, Codable {
    let id: String
    let symbol: String
    let side: TradeSide
    let qty: Double
    let filledPrice: Double?      // nil until the order is matched on the exchange
    let limitPrice: Double?       // set for limit orders, nil for market orders
    let status: TradeStatus
    let submittedAt: Date
    let filledAt: Date?           // nil until the order is filled
    let strategy: String?         // name of the strategy that triggered this trade

    // MARK: - Nested types

    enum TradeSide: String, Codable {
        case buy, sell
        var displayName: String { rawValue.capitalized }
    }

    // These raw values match Alpaca's order status strings exactly
    enum TradeStatus: String, Codable {
        case filled
        case partiallyFilled  = "partially_filled"
        case pendingNew       = "pending_new"
        case accepted
        case canceled
        case expired
        case replaced
        case rejected

        var displayName: String {
            switch self {
            case .filled:          return "Filled"
            case .partiallyFilled: return "Partial"
            case .pendingNew:      return "Pending"
            case .accepted:        return "Accepted"
            case .canceled:        return "Cancelled"
            case .expired:         return "Expired"
            case .replaced:        return "Replaced"
            case .rejected:        return "Rejected"
            }
        }

        // An active order can still be cancelled by the kill switch
        var isActive: Bool {
            self == .pendingNew || self == .accepted
        }
    }

    // Convenience: total dollar value of the filled trade
    var totalValue: Double? {
        guard let price = filledPrice else { return nil }
        return price * qty
    }
}
