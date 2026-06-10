//
//  AlpacaSettingsViewModel.swift
//  AetherTrade
//
//  ViewModel for the Alpaca Paper Trading settings screen.
//
//  WHAT THIS DOES
//  ─────────────────────────────────────────────────────────────
//  1. Loads any previously saved Alpaca keys from the Keychain when the
//     screen appears (so the user doesn't have to type them again).
//  2. When "Save & Connect" is tapped, sends the keys to your FastAPI backend,
//     which validates them with Alpaca and replies with account info.
//  3. On success: saves keys to the iOS Keychain and updates the UI.
//  4. On failure: shows a clear error alert explaining what went wrong.
//
//  SECURITY
//  ─────────────────────────────────────────────────────────────
//  Keys are stored in the iOS Keychain (encrypted), not UserDefaults.
//  They are sent ONCE to your backend for validation. Your backend then
//  holds the Alpaca client in memory — the keys never travel to Alpaca
//  directly from the iOS app.
//

import Combine
import SwiftUI

@MainActor
class AlpacaSettingsViewModel: ObservableObject {

    // MARK: - Published state
    // These drive everything the View displays.

    /// Text the user types into the API key field
    @Published var apiKeyDraft:    String = ""

    /// Text the user types into the secret key field
    @Published var secretKeyDraft: String = ""

    /// The current connection state — controls the status dot and button label
    @Published var connectionState: AlpacaConnectionState = .disconnected

    /// Controls whether the success/error alert is visible
    @Published var showAlert  = false
    @Published var alertTitle = ""
    @Published var alertBody  = ""

    // MARK: - Computed helpers used by the View

    /// True while the connect request is in flight — used to disable the button
    var isConnecting: Bool {
        if case .connecting = connectionState { return true }
        return false
    }

    /// True when we have a live connection — used to show the Disconnect button
    var isConnected: Bool { connectionState.isConnected }

    /// True once the user has saved a backend URL in Settings.
    var isBackendConfigured: Bool { api.isConfigured }

    /// The "Save & Connect" button is only enabled when the server is configured
    /// and both credential fields are filled in.
    var canConnect: Bool {
        isBackendConfigured &&
        !apiKeyDraft.trimmingCharacters(in: .whitespaces).isEmpty &&
        !secretKeyDraft.trimmingCharacters(in: .whitespaces).isEmpty &&
        !isConnecting
    }

    /// Short status string shown below the dot, e.g. "Connected" or "Invalid keys"
    var statusLabel: String { connectionState.label }

    /// Equity and buying power as formatted strings (shown when connected)
    var equityLabel: String {
        guard case .connected(let eq, _) = connectionState else { return "" }
        return String(format: "$%.2f", eq)
    }

    var buyingPowerLabel: String {
        guard case .connected(_, let bp) = connectionState else { return "" }
        return String(format: "$%.2f", bp)
    }

    // MARK: - Dependencies

    private let api = APIService.shared

    // MARK: - Lifecycle

    init() {
        loadSavedKeys()
    }

    // MARK: - Public methods

    /// Called when the screen appears.
    /// Populates the draft fields with whatever was saved last time
    /// so the user doesn't have to re-enter their keys.
    func loadSavedKeys() {
        apiKeyDraft    = KeychainService.load(for: .alpacaApiKey)    ?? ""
        secretKeyDraft = KeychainService.load(for: .alpacaSecretKey) ?? ""

        // If both keys exist from a prior session, reflect that in the status dot.
        // (We don't know if they're still valid without hitting the server.)
        if !apiKeyDraft.isEmpty && !secretKeyDraft.isEmpty {
            connectionState = .disconnected   // show as disconnected until re-verified
        }
    }

    /// Send keys to the backend for validation, then save on success.
    ///
    /// This is the core action — called when the user taps "Save & Connect".
    func saveAndConnect() async {
        let key    = apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let secret = secretKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)

        guard isBackendConfigured else {
            showErrorAlert(title: "Backend Not Set Up",
                           body: "Go to Settings → General and enter your server address first.")
            return
        }

        guard !key.isEmpty, !secret.isEmpty else {
            showErrorAlert(title: "Missing Fields",
                           body: "Please enter both your API key and secret key.")
            return
        }

        connectionState = .connecting   // show spinner

        do {
            // POST /connect-alpaca — the backend validates the keys with Alpaca.
            // We send them as a plain JSON body; the backend returns account info.
            let response: AlpacaConnectionResponse = try await api.post(
                "/connect-alpaca",
                body: ["api_key": key, "secret_key": secret]
            )

            if response.success {
                // ✅ Success — save keys to Keychain and update state
                KeychainService.save(key,    for: .alpacaApiKey)
                KeychainService.save(secret, for: .alpacaSecretKey)

                connectionState = .connected(
                    equity:      response.equity      ?? 0,
                    buyingPower: response.buyingPower ?? 0
                )

                showSuccessAlert(
                    title: "Connected!",
                    body:  response.statusLabel   // e.g. "Connected — $100,000 equity"
                )
            } else {
                // ❌ Backend rejected the keys — show the reason
                connectionState = .error(response.message)
                showErrorAlert(title: "Connection Failed", body: response.message)
            }

        } catch {
            // Network error, server error, etc.
            connectionState = .error(error.localizedDescription)
            showErrorAlert(title: "Connection Error", body: error.localizedDescription)
        }
    }

    /// Remove saved credentials and reset to disconnected state.
    func disconnect() {
        KeychainService.delete(for: .alpacaApiKey)
        KeychainService.delete(for: .alpacaSecretKey)
        connectionState = .disconnected
        // Keep the draft fields so the user can reconnect easily
    }

    // MARK: - Private

    private func showSuccessAlert(title: String, body: String) {
        alertTitle = title
        alertBody  = body
        showAlert  = true
    }

    private func showErrorAlert(title: String, body: String) {
        alertTitle = title
        alertBody  = body
        showAlert  = true
    }
}
