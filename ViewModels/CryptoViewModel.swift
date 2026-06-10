//
//  CryptoViewModel.swift
//  AetherTrade
//
//  Manages all state for the Crypto tab: connection, portfolio, trades.
//
//  FLOW
//  ─────────────────────────────────────────────────────────────
//  1. On appear → loadAll() pings backend, then fetches portfolio + trades.
//  2. If backend offline → loadMockData() so the screen is never blank.
//  3. CryptoSettingsView calls connectExchange() when user taps "Connect".
//  4. On success, keys are saved to Keychain and portfolio is refreshed.
//

import Combine
import SwiftUI

@MainActor
class CryptoViewModel: ObservableObject {

    // MARK: - Published state

    @Published var portfolio:        CryptoPortfolio? = nil
    @Published var trades:           [CryptoTrade]    = []
    @Published var connectionState:  CryptoConnectionState = .disconnected

    @Published var isRefreshing:     Bool    = false
    @Published var isBackendOnline:  Bool    = false
    @Published var errorMessage:     String? = nil
    @Published var lastUpdated:      Date?   = nil

    // Settings screen state (bound to text fields)
    @Published var selectedExchange: String  = "binance"
    @Published var apiKeyDraft:      String  = ""
    @Published var secretKeyDraft:   String  = ""
    @Published var passphraseDraft:  String  = ""

    // Persisted to UserDefaults so the user's choice survives app restarts.
    // Defaults to true (testnet) so no real money is ever risked by accident.
    @Published var useTestnet: Bool = UserDefaults.standard.object(forKey: "cryptoUseTestnet") == nil
        ? true
        : UserDefaults.standard.bool(forKey: "cryptoUseTestnet") {
        didSet { UserDefaults.standard.set(useTestnet, forKey: "cryptoUseTestnet") }
    }

    @Published var showAlert:        Bool    = false
    @Published var alertTitle:       String  = ""
    @Published var alertBody:        String  = ""

    // MARK: - Computed helpers

    var isConnected: Bool { connectionState.isConnected }

    var isConnecting: Bool {
        if case .connecting = connectionState { return true }
        return false
    }

    var isBackendConfigured: Bool { api.isConfigured }

    var canConnect: Bool {
        isBackendConfigured &&
        !apiKeyDraft.trimmingCharacters(in: .whitespaces).isEmpty &&
        !secretKeyDraft.trimmingCharacters(in: .whitespaces).isEmpty &&
        !isConnecting
    }

    /// Info for the currently selected exchange (catalogue entry)
    var selectedExchangeInfo: CryptoExchangeInfo? {
        CryptoExchangeInfo.info(for: selectedExchange)
    }

    // MARK: - Dependencies

    private let api = APIService.shared

    // MARK: - Init

    nonisolated init() {
        Task { @MainActor [weak self] in
            self?.loadSavedKeys()
            await self?.loadAll()
        }
    }

    // MARK: - Load saved credentials

    /// Pre-fill the text fields with whatever was saved last session.
    func loadSavedKeys() {
        selectedExchange = KeychainService.load(for: .cryptoExchange)  ?? "binance"
        apiKeyDraft      = KeychainService.load(for: .cryptoApiKey)    ?? ""
        secretKeyDraft   = KeychainService.load(for: .cryptoSecretKey) ?? ""
        passphraseDraft  = KeychainService.load(for: .cryptoPassphrase) ?? ""
    }

    // MARK: - Main data load

    func loadAll() async {
        isRefreshing = true
        errorMessage = nil

        isBackendOnline = await api.ping()

        guard isBackendOnline else {
            loadMockData()
            isRefreshing = false
            return
        }

        // Only fetch live data if an exchange is connected on the backend.
        // (The backend loses its in-memory CryptoClient on restart, so we
        //  auto-reconnect using saved Keychain keys if needed.)
        if !isConnected {
            await autoReconnect()
        }

        if isConnected {
            await refreshPortfolio()
        } else {
            loadMockData()
        }

        isRefreshing = false
    }

    // MARK: - Portfolio refresh

    func refreshPortfolio() async {
        do {
            let pf: CryptoPortfolio = try await api.get("/crypto/portfolio")
            portfolio    = pf
            lastUpdated  = Date()

            if case .connected(let ex, _) = connectionState {
                connectionState = .connected(exchange: ex, totalUsd: pf.totalUsdValue)
            }
        } catch {
            errorMessage = error.localizedDescription
            if portfolio == nil { loadMockData() }
        }
    }

    // MARK: - Connect exchange

    /// Called from CryptoSettingsView when the user taps "Connect".
    func connectExchange() async {
        let key    = apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let secret = secretKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let phrase = passphraseDraft.trimmingCharacters(in: .whitespacesAndNewlines)

        guard isBackendConfigured else {
            showError(title: "Backend Not Set Up",
                      body: "Go to Settings → General and enter your server address first.")
            return
        }

        guard !key.isEmpty, !secret.isEmpty else {
            showError(title: "Missing Fields", body: "Please enter both your API key and secret key.")
            return
        }

        connectionState = .connecting

        // Field names must match CryptoConnectRequest exactly:
        //   exchange (not exchange_id), sandbox (not testnet)
        let body: [String: Any] = [
            "exchange":   selectedExchange,
            "api_key":    key,
            "secret_key": secret,
            "passphrase": phrase,
            "sandbox":    useTestnet,
        ]

        do {
            let response: CryptoConnectResponse = try await api.post("/crypto/connect", body: body)

            if response.success {
                // Save credentials to Keychain so we can auto-reconnect next launch
                KeychainService.save(selectedExchange, for: .cryptoExchange)
                KeychainService.save(key,              for: .cryptoApiKey)
                KeychainService.save(secret,           for: .cryptoSecretKey)
                if !phrase.isEmpty {
                    KeychainService.save(phrase,        for: .cryptoPassphrase)
                }

                connectionState = .connected(
                    exchange: selectedExchange,
                    totalUsd: response.totalUsdValue ?? 0
                )

                showSuccess(
                    title: "Connected!",
                    body:  response.message
                )

                // Refresh so the portfolio screen fills in immediately
                await refreshPortfolio()

            } else {
                connectionState = .error(response.message)
                showError(title: "Connection Failed", body: response.message)
            }

        } catch {
            connectionState = .error(error.localizedDescription)
            showError(title: "Connection Error", body: error.localizedDescription)
        }
    }

    // MARK: - Disconnect

    func disconnect() {
        KeychainService.delete(for: .cryptoExchange)
        KeychainService.delete(for: .cryptoApiKey)
        KeychainService.delete(for: .cryptoSecretKey)
        KeychainService.delete(for: .cryptoPassphrase)
        connectionState = .disconnected
        portfolio       = nil
        trades          = []
    }

    // MARK: - Auto-reconnect on launch

    /// Silently re-sends saved keys to the backend (which loses its in-memory
    /// state on restart, just like the Alpaca trader).
    private func autoReconnect() async {
        let key    = KeychainService.load(for: .cryptoApiKey)    ?? ""
        let secret = KeychainService.load(for: .cryptoSecretKey) ?? ""
        let exch   = KeychainService.load(for: .cryptoExchange)  ?? ""

        guard !key.isEmpty, !secret.isEmpty, !exch.isEmpty else { return }

        // Restore draft fields so settings screen shows the saved values
        selectedExchange = exch
        apiKeyDraft      = key
        secretKeyDraft   = secret
        passphraseDraft  = KeychainService.load(for: .cryptoPassphrase) ?? ""

        // Silently reconnect — no alert on success, only on failure
        let body: [String: Any] = [
            "exchange":   exch,
            "api_key":    key,
            "secret_key": secret,
            "passphrase": passphraseDraft,
            "sandbox":    useTestnet,
        ]

        do {
            let response: CryptoConnectResponse = try await api.post("/crypto/connect", body: body)
            if response.success {
                connectionState = .connected(
                    exchange: exch,
                    totalUsd: response.totalUsdValue ?? 0
                )
            }
        } catch {
            // Silent failure on auto-reconnect — user can manually reconnect in Settings
        }
    }

    // MARK: - Message helpers

    func clearMessages() {
        errorMessage = nil
        alertTitle   = ""
        alertBody    = ""
        showAlert    = false
    }

    private func showSuccess(title: String, body: String) {
        alertTitle = title
        alertBody  = body
        showAlert  = true
    }

    private func showError(title: String, body: String) {
        alertTitle = title
        alertBody  = body
        showAlert  = true
        errorMessage = body
    }

    // MARK: - Mock data

    /// Realistic fake data shown when backend is offline or not yet connected.
    func loadMockData() {
        portfolio = CryptoPortfolio(
            totalUsdValue:  15_230.48,
            exchangeId:     "binance",
            isTestnet:      true,
            balances: [
                CryptoBalance(coin: "BTC",  free: 0.21340, locked: 0.0,
                              usdValue: 8_992.14, price: 42_140.20),
                CryptoBalance(coin: "ETH",  free: 1.84200, locked: 0.0,
                              usdValue: 4_118.75, price: 2_235.50),
                CryptoBalance(coin: "SOL",  free: 12.500,  locked: 0.5,
                              usdValue: 1_625.00, price: 125.00),
                CryptoBalance(coin: "USDT", free: 494.59,  locked: 0.0,
                              usdValue: 494.59,   price: 1.0),
            ],
            change24hUsd:  342.18,
            change24hPct:   2.30
        )

        trades = [
            CryptoTrade(id: "1", symbol: "BTC/USDT", side: "buy",
                        amount: 0.05, price: 41_800.0, cost: 2_090.0,
                        status: "closed", timestamp: Date().addingTimeInterval(-7_200)),
            CryptoTrade(id: "2", symbol: "ETH/USDT", side: "buy",
                        amount: 0.5,  price: 2_210.0,  cost: 1_105.0,
                        status: "closed", timestamp: Date().addingTimeInterval(-14_400)),
            CryptoTrade(id: "3", symbol: "SOL/USDT", side: "buy",
                        amount: 5.0,  price: 122.0,   cost: 610.0,
                        status: "closed", timestamp: Date().addingTimeInterval(-86_400)),
        ]

        lastUpdated = Date()
    }

    // MARK: - Preview factory

    @MainActor
    static var preview: CryptoViewModel {
        let vm = CryptoViewModel()
        vm.loadMockData()
        vm.connectionState  = .connected(exchange: "binance", totalUsd: 15_230.48)
        vm.isBackendOnline  = true
        vm.selectedExchange = "binance"
        vm.useTestnet       = true
        return vm
    }
}
