//
//  CryptoModels.swift
//  AetherTrade
//
//  All Swift data models for the crypto trading feature.
//  These map exactly to the JSON the FastAPI backend returns from its /crypto/* endpoints.
//  Swift's JSONDecoder(.convertFromSnakeCase) converts "total_usd_value" → "totalUsdValue".
//

import Foundation

// ─────────────────────────────────────────────────────────────
// MARK: - Exchange catalogue
// ─────────────────────────────────────────────────────────────

/// One supported exchange — used to populate the picker in CryptoSettingsView.
struct CryptoExchangeInfo: Identifiable, Codable, Hashable {
    var id: String { exchangeId }
    let exchangeId:     String   // "binance", "coinbase", "kraken", "bybit"
    let displayName:    String   // "Binance", "Coinbase Advanced", "Kraken", "Bybit"
    let supportsTestnet: Bool    // true = we can use sandbox/testnet mode
    let requiresPassphrase: Bool // true = Coinbase Advanced needs an extra passphrase
    let logoSystemImage: String  // SF Symbol to use in the UI (approximate)

    // Hard-coded catalogue — the backend also sends this but we duplicate it here
    // so the settings screen works even when the server is offline.
    static let catalogue: [CryptoExchangeInfo] = [
        CryptoExchangeInfo(
            exchangeId: "binance", displayName: "Binance",
            supportsTestnet: true, requiresPassphrase: false,
            logoSystemImage: "bitcoinsign.circle.fill"
        ),
        CryptoExchangeInfo(
            exchangeId: "coinbase", displayName: "Coinbase Advanced",
            supportsTestnet: false, requiresPassphrase: true,
            logoSystemImage: "c.circle.fill"
        ),
        CryptoExchangeInfo(
            exchangeId: "kraken", displayName: "Kraken",
            supportsTestnet: false, requiresPassphrase: false,
            logoSystemImage: "k.circle.fill"
        ),
        CryptoExchangeInfo(
            exchangeId: "bybit", displayName: "Bybit",
            supportsTestnet: true, requiresPassphrase: false,
            logoSystemImage: "b.circle.fill"
        ),
    ]

    static func info(for id: String) -> CryptoExchangeInfo? {
        catalogue.first { $0.exchangeId == id }
    }
}

// ─────────────────────────────────────────────────────────────
// MARK: - Connection
// ─────────────────────────────────────────────────────────────

/// Backend response from POST /crypto/connect
struct CryptoConnectResponse: Decodable {
    let success:    Bool
    let message:    String
    let exchangeId: String?
    let totalUsdValue: Double?  // approximate portfolio value at connection time
    let isTestnet:  Bool
}

/// Mirrors AlpacaConnectionState — drives the status dot and button labels.
enum CryptoConnectionState: Equatable {
    case disconnected
    case connecting
    case connected(exchange: String, totalUsd: Double)
    case error(String)

    var label: String {
        switch self {
        case .disconnected:             return "Not connected"
        case .connecting:               return "Connecting…"
        case .connected(let ex, _):     return "Connected · \(ex.capitalized)"
        case .error(let msg):           return msg
        }
    }

    var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }
}

// ─────────────────────────────────────────────────────────────
// MARK: - Portfolio
// ─────────────────────────────────────────────────────────────

/// Overall crypto account value — returned by GET /crypto/portfolio
struct CryptoPortfolio: Codable {
    let totalUsdValue:   Double   // total worth of all holdings in USD
    let exchangeId:      String   // which exchange this came from
    let isTestnet:       Bool     // true when using testnet/sandbox mode
    let balances:        [CryptoBalance]  // individual coin balances
    let change24hUsd:    Double   // 24-hour USD change (approximate)
    let change24hPct:    Double   // 24-hour percentage change

    var change24hIsPositive: Bool { change24hUsd >= 0 }

    var change24hFormatted: String {
        let sign = change24hUsd >= 0 ? "+" : ""
        return "\(sign)$\(String(format: "%.2f", change24hUsd)) (\(sign)\(String(format: "%.2f", change24hPct))%)"
    }
}

/// A single coin/token balance within the portfolio.
struct CryptoBalance: Identifiable, Codable {
    // We generate a local ID so SwiftUI's ForEach is happy —
    // the backend doesn't send an "id" field for balances.
    var id: String { coin }

    let coin:        String   // e.g. "BTC", "ETH", "USDT"
    let free:        Double   // amount available to trade
    let locked:      Double   // amount in open orders
    let usdValue:    Double   // current USD equivalent of (free + locked)
    let price:       Double   // current price per coin in USD

    var total: Double { free + locked }

    var isProfit: Bool { usdValue > 0 }

    // e.g. "0.02341 BTC"
    var totalFormatted: String {
        "\(String(format: "%.6f", total)) \(coin)"
    }

    // e.g. "$1,430.52"
    var usdFormatted: String {
        "$\(String(format: "%.2f", usdValue))"
    }
}

// ─────────────────────────────────────────────────────────────
// MARK: - Trades
// ─────────────────────────────────────────────────────────────

/// A single completed or open crypto order — returned by GET /crypto/trades
struct CryptoTrade: Identifiable, Codable {
    let id:          String
    let symbol:      String   // e.g. "BTC/USDT"
    let side:        String   // "buy" or "sell"
    let amount:      Double   // quantity of the base asset
    let price:       Double   // fill price (or 0 if not yet filled)
    let cost:        Double   // amount * price in USD
    let status:      String   // "closed", "open", "canceled"
    let timestamp:   Date

    var isBuy: Bool { side.lowercased() == "buy" }

    var sideLabel: String { side.uppercased() }

    var statusColor: String {
        switch status.lowercased() {
        case "closed": return "green"
        case "open":   return "orange"
        default:       return "red"
        }
    }
}

// ─────────────────────────────────────────────────────────────
// MARK: - Price bars (reuses PriceBar from stocks)
// ─────────────────────────────────────────────────────────────
// Crypto OHLCV bars from GET /crypto/price/{symbol} use exactly
// the same PriceBar model as stocks — same JSON shape, same Swift type.
// No duplication needed.
