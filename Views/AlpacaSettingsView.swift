//
//  AlpacaSettingsView.swift
//  AetherTrade
//
//  Dedicated screen for connecting your Alpaca paper-trading account.
//
//  NAVIGATION
//  ─────────────────────────────────────────────────────────────
//  Reached from Settings → "Alpaca Account" row (NavigationLink).
//
//  UX FLOW
//  ─────────────────────────────────────────────────────────────
//  1. User opens this screen — saved keys are pre-filled if they exist.
//  2. User types (or confirms) their paper API key and secret key.
//  3. User taps "Save & Connect to Alpaca".
//  4. App contacts your backend (which validates with Alpaca).
//  5. Success: green status dot, equity shown, keys saved to Keychain.
//  6. Failure: red status dot, error alert with explanation.
//

import SwiftUI

struct AlpacaSettingsView: View {

    // @StateObject creates and owns the ViewModel for this screen's lifetime.
    @StateObject private var vm = AlpacaSettingsViewModel()

    // Controls whether the key fields are visible (like a password field eye button)
    @State private var showAPIKey    = false
    @State private var showSecretKey = false

    var body: some View {
        Form {
            statusSection       // 1. Connection status dot + account info
            credentialsSection  // 2. API key + secret key fields
            actionSection       // 3. Connect / Disconnect buttons
            disclaimerSection   // 4. Paper-only warning
        }
        .navigationTitle("Alpaca Account")
        .navigationBarTitleDisplayMode(.inline)
        // Load saved keys when the screen first appears
        .onAppear { vm.loadSavedKeys() }
        // Show success or error message as an alert
        .alert(vm.alertTitle, isPresented: $vm.showAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(vm.alertBody)
        }
        // Dim the whole screen while the connection request is in flight
        .overlay {
            if vm.isConnecting {
                ZStack {
                    Color.black.opacity(0.35)
                        .ignoresSafeArea()
                    VStack(spacing: 14) {
                        ProgressView()
                            .controlSize(.large)
                            .tint(.white)
                        Text("Connecting to Alpaca…")
                            .font(.subheadline)
                            .foregroundStyle(.white)
                    }
                    .padding(28)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - 1. Status section
    // ─────────────────────────────────────────────────────────────

    private var statusSection: some View {
        Section {
            HStack(spacing: 14) {

                // Coloured dot: gray = disconnected, orange = connecting,
                //               green = connected, red = error
                Circle()
                    .fill(dotColor)
                    .frame(width: 12, height: 12)
                    .shadow(color: dotColor.opacity(0.5), radius: 4)

                VStack(alignment: .leading, spacing: 4) {

                    Text(vm.statusLabel)
                        .font(.subheadline.weight(.medium))

                    // Show equity and buying power when connected
                    if vm.isConnected {
                        HStack(spacing: 4) {
                            Label(vm.equityLabel, systemImage: "chart.bar.fill")
                            Text("·")
                            Label(vm.buyingPowerLabel, systemImage: "dollarsign.circle")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text("Connection Status")
        }
    }

    /// Returns the SwiftUI Color that matches the current connection state.
    private var dotColor: Color {
        switch vm.connectionState {
        case .connected:    return .green
        case .connecting:   return .orange
        case .disconnected: return Color(.systemGray3)
        case .error:        return .red
        }
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - 2. Credentials section
    // ─────────────────────────────────────────────────────────────

    private var credentialsSection: some View {
        Section {

            // Paper API Key field
            // Uses a SecureField (hides characters) with a toggle button to reveal
            VStack(alignment: .leading, spacing: 6) {
                Label("Paper API Key", systemImage: "key")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                HStack {
                    // Swap between SecureField and TextField based on showAPIKey
                    if showAPIKey {
                        TextField("PK…", text: $vm.apiKeyDraft)
                            .font(.system(.body, design: .monospaced))
                    } else {
                        SecureField("PK…", text: $vm.apiKeyDraft)
                            .font(.system(.body, design: .monospaced))
                    }

                    // Eye toggle button
                    Button {
                        showAPIKey.toggle()
                    } label: {
                        Image(systemName: showAPIKey ? "eye.slash.fill" : "eye.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            }
            .padding(.vertical, 4)

            // Secret Key field — same pattern as above
            VStack(alignment: .leading, spacing: 6) {
                Label("Secret Key", systemImage: "lock.shield")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                HStack {
                    if showSecretKey {
                        TextField("Secret…", text: $vm.secretKeyDraft)
                            .font(.system(.body, design: .monospaced))
                    } else {
                        SecureField("Secret…", text: $vm.secretKeyDraft)
                            .font(.system(.body, design: .monospaced))
                    }

                    Button {
                        showSecretKey.toggle()
                    } label: {
                        Image(systemName: showSecretKey ? "eye.slash.fill" : "eye.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            }
            .padding(.vertical, 4)

        } header: {
            Text("Alpaca Paper API Keys")
        } footer: {
            // Step-by-step instructions for a beginner
            VStack(alignment: .leading, spacing: 4) {
                Text("Get free paper-trading keys at alpaca.markets:")
                Text("1. Sign up → go to Paper Account → API Keys")
                Text("2. Generate a new key pair and paste them above")
                Text("3. Tap \"Save & Connect\" — your backend validates them")
            }
            .font(.caption)
        }
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - 3. Action section
    // ─────────────────────────────────────────────────────────────

    private var actionSection: some View {
        Section {

            // ── Save & Connect button ──────────────────────────────
            Button {
                // `Task` wraps the async call so the button's action can be sync.
                Task { await vm.saveAndConnect() }
            } label: {
                HStack {
                    Spacer()
                    Label(
                        vm.isConnected ? "Reconnect to Alpaca" : "Save & Connect to Alpaca",
                        systemImage: vm.isConnected ? "arrow.clockwise" : "link"
                    )
                    .font(.headline)
                    Spacer()
                }
            }
            // Grey out when fields are empty or a request is already running
            .disabled(!vm.canConnect)
            .foregroundStyle(vm.canConnect ? .white : .secondary)
            .listRowBackground(vm.canConnect ? Color.blue : Color(.systemGray5))

            // ── Disconnect button — only shown when connected ──────
            if vm.isConnected {
                Button(role: .destructive) {
                    vm.disconnect()
                } label: {
                    HStack {
                        Spacer()
                        Label("Disconnect", systemImage: "xmark.circle")
                            .font(.headline)
                        Spacer()
                    }
                }
            }

        } header: {
            Text("Actions")
        }
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - 4. Disclaimer section
    // ─────────────────────────────────────────────────────────────

    private var disclaimerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {

                Label("Paper Trading Only", systemImage: "flask.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)

                Text("AetherTrade is configured for Alpaca paper trading only. No real money is involved. Paper trades are simulated — they do not execute on real markets.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Divider()

                Text("⚠️ Trading involves substantial risk of loss. This app is not financial advice. Never risk more than you can afford to lose.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
    }
}

// ─────────────────────────────────────────────────────────────
// MARK: - Preview
// ─────────────────────────────────────────────────────────────

#Preview("Disconnected") {
    NavigationStack {
        AlpacaSettingsView()
    }
}

#Preview("Connected — Dark Mode") {
    NavigationStack {
        AlpacaSettingsView()
    }
    .preferredColorScheme(.dark)
}
