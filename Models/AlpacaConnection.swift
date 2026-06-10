//
//  AlpacaConnection.swift
//  AetherTrade
//
//  Models for the Alpaca paper-trading connection flow.
//
//  FLOW OVERVIEW
//  ─────────────────────────────────────────────────────────────
//  1. User opens Settings → Alpaca Account section
//  2. Types their Alpaca paper API key and secret key
//  3. Taps "Connect" → app calls POST /connect-alpaca on your FastAPI backend
//  4. Backend validates keys with Alpaca and responds with account info
//  5. App shows "Connected ✓" with equity and buying power
//  6. Keys are stored in iOS Keychain so the app can auto-reconnect later
//

import Foundation

// MARK: - Request sent to POST /connect-alpaca

struct AlpacaConnectRequest: Encodable {
    let apiKey:    String   // "api_key" in JSON (encoder converts camelCase → snake_case)
    let secretKey: String   // "secret_key" in JSON
}

// MARK: - Response received from POST /connect-alpaca

struct AlpacaConnectionResponse: Decodable {
    let success:     Bool
    let message:     String          // human-readable status, shown directly in the UI
    let accountId:   String?         // Alpaca's internal account UUID
    let equity:      Double?         // total account value in dollars
    let buyingPower: Double?         // available cash for new trades
    let isPaper:     Bool            // should always be true in this app

    // True when the account is connected and has funds available
    var isReady: Bool {
        success && (buyingPower ?? 0) > 0
    }

    // e.g. "Connected — $12,485 equity"
    var statusLabel: String {
        guard success, let equity else { return message }
        return String(format: "Connected — $%.0f equity", equity)
    }
}

// MARK: - Local connection state (drives UI)

enum AlpacaConnectionState: Equatable {
    case disconnected           // no keys saved, never attempted
    case connecting             // waiting for the backend to respond
    case connected(equity: Double, buyingPower: Double)  // all good
    case error(String)          // something went wrong — message to display

    /// Short label for the status indicator dot
    var label: String {
        switch self {
        case .disconnected:          return "Not connected"
        case .connecting:            return "Connecting…"
        case .connected:             return "Connected"
        case .error(let msg):        return msg
        }
    }

    var dotColor: String {   // used with SwiftUI Color(named:) or direct Color values
        switch self {
        case .connected:    return "green"
        case .connecting:   return "orange"
        case .disconnected: return "gray"
        case .error:        return "red"
        }
    }

    var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }
}
