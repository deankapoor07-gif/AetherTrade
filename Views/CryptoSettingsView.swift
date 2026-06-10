//
//  CryptoSettingsView.swift
//  AetherTrade
//
//  Screen for connecting a crypto exchange.
//  Reached via Settings → Crypto Exchange, or from the Crypto tab's empty state.
//
//  UX FLOW
//  ─────────────────────────────────────────────────────────────
//  1. User picks an exchange from the segmented picker.
//  2. Enters their API key + secret (+ passphrase for Coinbase).
//  3. Toggles testnet on/off (Binance & Bybit only).
//  4. Taps "Connect" → backend validates → success/error alert shown.
//  5. Keys are saved to Keychain on success.
//

import SwiftUI

struct CryptoSettingsView: View {

    // Shared instance — same connection state as the Dashboard and Crypto tab.
    @EnvironmentObject private var vm: CryptoViewModel

    @State private var showAPIKey     = false
    @State private var showSecretKey  = false
    @State private var showPassphrase = false

    var body: some View {
        Form {
            if !vm.isBackendConfigured {
                backendWarningSection
            }
            statusSection
            exchangePickerSection
            credentialsSection
            testnetSection
            actionSection
            disclaimerSection
        }
        .navigationTitle("Crypto Exchange")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { vm.loadSavedKeys() }
        .alert(vm.alertTitle, isPresented: $vm.showAlert) {
            Button("OK", role: .cancel) { vm.clearMessages() }
        } message: {
            Text(vm.alertBody)
        }
        .overlay {
            if vm.isConnecting {
                connectingOverlay
            }
        }
    }

    // ─── Backend warning (shown when server URL is not yet configured) ───

    private var backendWarningSection: some View {
        Section {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title3)
                    .foregroundStyle(.orange)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 5) {
                    Text("Backend Not Configured")
                        .font(.subheadline.weight(.semibold))
                    Text("Open **Settings → General** and enter your server address before connecting an exchange.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 6)
        }
        .listRowBackground(Color.orange.opacity(0.08))
    }

    // ─── Status ──────────────────────────────────────────────

    private var statusSection: some View {
        Section {
            HStack(spacing: 14) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 12, height: 12)
                    .shadow(color: dotColor.opacity(0.4), radius: 4)

                VStack(alignment: .leading, spacing: 4) {
                    Text(vm.connectionState.label)
                        .font(.subheadline.weight(.medium))

                    if case .connected(_, let usd) = vm.connectionState {
                        Text("Portfolio: $\(String(format: "%.2f", usd))")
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

    private var dotColor: Color {
        switch vm.connectionState {
        case .connected:    return .green
        case .connecting:   return .orange
        case .disconnected: return Color(.systemGray3)
        case .error:        return .red
        }
    }

    // ─── Exchange picker ──────────────────────────────────────

    private var exchangePickerSection: some View {
        Section {
            // Horizontal scrolling chip picker — cleaner than a Picker wheel for 4 items
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(CryptoExchangeInfo.catalogue) { info in
                        exchangeChip(info)
                    }
                }
                .padding(.vertical, 4)
            }
        } header: {
            Text("Exchange")
        } footer: {
            if let info = vm.selectedExchangeInfo {
                Text(info.supportsTestnet
                     ? "✓ Testnet/sandbox supported — safe to practice with."
                     : "⚠ No testnet for \(info.displayName). Use very small amounts for testing.")
                    .font(.caption)
            }
        }
    }

    private func exchangeChip(_ info: CryptoExchangeInfo) -> some View {
        let selected = vm.selectedExchange == info.exchangeId
        return Button {
            vm.selectedExchange = info.exchangeId
        } label: {
            HStack(spacing: 6) {
                Image(systemName: info.logoSystemImage)
                    .font(.caption)
                Text(info.displayName)
                    .font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(selected ? Color.teal : Color(.tertiarySystemBackground))
            .foregroundStyle(selected ? .white : .primary)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.15), value: selected)
    }

    // ─── Credentials ──────────────────────────────────────────

    private var credentialsSection: some View {
        Section {

            // API Key
            VStack(alignment: .leading, spacing: 6) {
                Label("API Key", systemImage: "key.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                HStack {
                    if showAPIKey {
                        TextField("API Key", text: $vm.apiKeyDraft)
                            .font(.system(.body, design: .monospaced))
                    } else {
                        SecureField("API Key", text: $vm.apiKeyDraft)
                            .font(.system(.body, design: .monospaced))
                    }
                    Button { showAPIKey.toggle() } label: {
                        Image(systemName: showAPIKey ? "eye.slash.fill" : "eye.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            }
            .padding(.vertical, 4)

            // Secret Key
            VStack(alignment: .leading, spacing: 6) {
                Label("Secret Key", systemImage: "lock.shield.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                HStack {
                    if showSecretKey {
                        TextField("Secret Key", text: $vm.secretKeyDraft)
                            .font(.system(.body, design: .monospaced))
                    } else {
                        SecureField("Secret Key", text: $vm.secretKeyDraft)
                            .font(.system(.body, design: .monospaced))
                    }
                    Button { showSecretKey.toggle() } label: {
                        Image(systemName: showSecretKey ? "eye.slash.fill" : "eye.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            }
            .padding(.vertical, 4)

            // Passphrase — only shown for exchanges that require it (Coinbase Advanced)
            if vm.selectedExchangeInfo?.requiresPassphrase == true {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Passphrase", systemImage: "ellipsis.rectangle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    HStack {
                        if showPassphrase {
                            TextField("Passphrase", text: $vm.passphraseDraft)
                                .font(.system(.body, design: .monospaced))
                        } else {
                            SecureField("Passphrase", text: $vm.passphraseDraft)
                                .font(.system(.body, design: .monospaced))
                        }
                        Button { showPassphrase.toggle() } label: {
                            Image(systemName: showPassphrase ? "eye.slash.fill" : "eye.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                }
                .padding(.vertical, 4)
            }

        } header: {
            Text("API Credentials")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Create read + trade API keys on your exchange.")
                Text("IMPORTANT: Never enable withdrawal permissions on trading keys.")
                    .fontWeight(.semibold)
                Text("Keys are stored securely in the iOS Keychain.")
            }
            .font(.caption)
        }
    }

    // ─── Testnet toggle ───────────────────────────────────────

    @ViewBuilder
    private var testnetSection: some View {
        if vm.selectedExchangeInfo?.supportsTestnet == true {
            Section {
                Toggle("Use Testnet / Sandbox", isOn: $vm.useTestnet)
                    .tint(.teal)
            } header: {
                Text("Safety Mode")
            } footer: {
                Text(vm.useTestnet
                     ? "Testnet ON — all orders go to the paper-trading sandbox. No real money."
                     : "Testnet OFF — orders will use REAL funds. Be careful.")
                    .font(.caption)
                    .foregroundStyle(vm.useTestnet ? Color.secondary : Color.red)
            }
        }
    }

    // ─── Action buttons ───────────────────────────────────────

    private var actionSection: some View {
        Section {
            Button {
                Task { await vm.connectExchange() }
            } label: {
                HStack {
                    Spacer()
                    Label(
                        vm.isConnected ? "Reconnect" : "Connect to Exchange",
                        systemImage: vm.isConnected ? "arrow.clockwise" : "link"
                    )
                    .font(.headline)
                    Spacer()
                }
            }
            .disabled(!vm.canConnect)
            .foregroundStyle(vm.canConnect ? .white : .secondary)
            .listRowBackground(vm.canConnect ? Color.teal : Color(.systemGray5))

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

    // ─── Disclaimer ───────────────────────────────────────────

    private var disclaimerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Label("Risk Warning", systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)

                Text("Crypto markets are open 24/7 and are significantly more volatile than stocks. Prices can move 10–50% in hours. Only trade with money you can afford to lose entirely.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Divider()

                Text("Always use testnet mode first. Test your strategy thoroughly before using real funds.")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
    }

    // ─── Loading overlay ──────────────────────────────────────

    private var connectingOverlay: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 14) {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
                Text("Connecting…")
                    .font(.subheadline)
                    .foregroundStyle(.white)
            }
            .padding(28)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
        }
    }
}

// ─── Previews ─────────────────────────────────────────────────

#Preview("Disconnected") {
    NavigationStack {
        CryptoSettingsView()
            .environmentObject(CryptoViewModel())
    }
}

#Preview("Connected") {
    NavigationStack {
        CryptoSettingsView()
            .environmentObject(CryptoViewModel.preview)
    }
}
