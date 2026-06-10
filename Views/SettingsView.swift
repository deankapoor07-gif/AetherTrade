//
//  SettingsView.swift
//  AetherTrade
//
//  Configure the backend URL, auto-refresh interval, and notifications.
//
//  The backend URL is the only thing you need to set up before the app
//  can do anything. Example: http://123.45.67.89:8000
//

import SwiftUI

// Represents the three possible outcomes of a "Test Connection" ping.
// Defined outside the struct so it can be used as a @State type.
private enum PingState {
    case idle
    case testing
    case success(ms: Int)
    case failed(String)
}

struct SettingsView: View {

    @EnvironmentObject var portfolioVM: PortfolioViewModel

    // @AppStorage reads/writes directly from UserDefaults
    @AppStorage(AppStorageKeys.backendURL)      private var savedURL          = "http://127.0.0.1:8000"
    @AppStorage(AppStorageKeys.refreshInterval) private var savedInterval     = 30.0

    @State private var urlDraft              = ""
    @State private var pingState: PingState  = .idle
    @State private var notificationsEnabled  = false
    @State private var showURLSavedAlert     = false

    // API key lives in the Keychain, not in @AppStorage / UserDefaults.
    // We load it into a local @State so the text field can edit it.
    @State private var apiKeyDraft           = ""
    @State private var showAPIKey            = false
    @State private var showAPIKeySavedAlert  = false

    // Alpaca credentials are managed by AlpacaSettingsView — no local state needed here

    // True while the ping request is in flight — prevents double-taps
    private var isTesting: Bool {
        if case .testing = pingState { return true }
        return false
    }

    var body: some View {
        NavigationStack {
            Form {
                backendSection
                alpacaSection       // ← Alpaca paper key connection
                cryptoSection       // ← Crypto exchange connection
                securitySection
                refreshSection
                notificationsSection
                aboutSection
            }
            .navigationTitle("Settings")
            .onAppear {
                urlDraft    = savedURL.isEmpty ? "http://127.0.0.1:8000" : savedURL
                apiKeyDraft = KeychainService.load(for: .apiKey) ?? ""
                Task { notificationsEnabled = await NotificationService.shared.hasPermission() }
            }
            .alert("Saved", isPresented: $showURLSavedAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Backend URL updated. Reconnecting…")
            }
            .alert("API Key Saved", isPresented: $showAPIKeySavedAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Your API key has been stored securely in the iOS Keychain.")
            }
        }
    }

    // MARK: - Sections

    // MARK: - Backend server section

    private var backendSection: some View {
        Section {

            // ── URL text field ────────────────────────────────────
            VStack(alignment: .leading, spacing: 8) {
                Label("Server Address", systemImage: "network")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    TextField("http://your-server:8000", text: $urlDraft)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .font(.system(.body, design: .monospaced))
                        .onChange(of: urlDraft) { _, _ in
                            // Reset ping badge whenever the user edits the URL
                            if case .success = pingState { pingState = .idle }
                            if case .failed  = pingState { pingState = .idle }
                        }

                    if !urlDraft.isEmpty {
                        Button {
                            urlDraft  = ""
                            pingState = .idle
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(Color(.tertiaryLabel))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(10)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 10))

                // Quick preset chips — tap to fill the field instantly
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        presetChip("Local Mac",   "http://127.0.0.1:8000",  "desktopcomputer")
                        presetChip("Local (LAN)", "http://192.168.1.100:8000", "wifi")
                        presetChip("Render.com",  "https://your-app.onrender.com", "cloud.fill")
                        presetChip("VPS",         "http://your-vps-ip:8000", "server.rack")
                    }
                    .padding(.top, 2)
                }
            }
            .padding(.vertical, 4)

            // ── Save + Test row ───────────────────────────────────
            HStack(spacing: 10) {

                // Save — writes the draft URL to UserDefaults
                Button {
                    saveURL()
                } label: {
                    Label("Save", systemImage: "checkmark")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .tint(.teal)
                .disabled(urlDraft.trimmingCharacters(in: .whitespaces).isEmpty)

                // Test — pings the draft URL WITHOUT saving first
                Button {
                    Task { await testConnection() }
                } label: {
                    if isTesting {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.teal)
                            .frame(width: 80, height: 20)
                    } else {
                        Label("Test", systemImage: "antenna.radiowaves.left.and.right")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 80, height: 20)
                    }
                }
                .buttonStyle(.bordered)
                .tint(.teal)
                .disabled(urlDraft.trimmingCharacters(in: .whitespaces).isEmpty || isTesting)
            }

            // ── Live status indicator ─────────────────────────────
            pingStatusRow

        } header: {
            // Show latency in the section header when online — nice at-a-glance info
            HStack {
                Text("Backend Server")
                Spacer()
                if case .success(let ms) = pingState {
                    Text("\(ms) ms")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.teal)
                        .monospacedDigit()
                        .transition(.opacity.combined(with: .scale(scale: 0.85)))
                }
            }
            .animation(.easeInOut(duration: 0.25), value: {
                if case .success = pingState { return true }
                return false
            }())
        } footer: {
            VStack(alignment: .leading, spacing: 5) {
                Text("Enter your FastAPI server address **including the port**, then tap **Test** to verify it works.")
                Divider().padding(.vertical, 2)
                Text("Examples:").fontWeight(.semibold)
                Group {
                    Text("• Local Mac:  \(Text("http://127.0.0.1:8000").font(.system(.caption2, design: .monospaced)).foregroundStyle(Color.primary))")
                    Text("• Render.com: \(Text("https://your-app.onrender.com").font(.system(.caption2, design: .monospaced)).foregroundStyle(Color.primary))")
                    Text("• VPS:        \(Text("http://123.45.67.89:8000").font(.system(.caption2, design: .monospaced)).foregroundStyle(Color.primary))")
                }
            }
            .font(.caption)
        }
    }

    // MARK: - Ping status row

    @ViewBuilder
    private var pingStatusRow: some View {
        HStack(spacing: 10) {
            Group {
                switch pingState {
                case .idle:
                    HStack(spacing: 7) {
                        Circle()
                            .fill(Color.orange)
                            .frame(width: 9, height: 9)
                        Text("Tap Test to verify the connection")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                case .testing:
                    HStack(spacing: 7) {
                        ProgressView().controlSize(.mini).tint(.orange)
                        Text("Connecting to server…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                case .success(let ms):
                    HStack(spacing: 7) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 9, height: 9)
                            .shadow(color: .green.opacity(0.6), radius: 4)
                        Text("Server online · \(ms) ms · URL saved")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.green)
                    }

                case .failed(let reason):
                    HStack(alignment: .top, spacing: 7) {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 9, height: 9)
                            .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Cannot reach server")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.red)
                            Text(reason)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .animation(.easeInOut(duration: 0.3), value: isTesting)

            Spacer()
        }
        .padding(.vertical, 2)
    }

    // MARK: - Preset URL chip

    private func presetChip(_ label: String, _ url: String, _ icon: String) -> some View {
        Button {
            urlDraft  = url
            pingState = .idle
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.caption2.weight(.semibold))
                Text(label).font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color(.tertiarySystemFill))
            .foregroundStyle(Color(.label))
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(Color(.separator).opacity(0.5), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Actions

    /// Saves the current draft URL to UserDefaults (picked up by APIService on next request).
    private func saveURL() {
        var trimmed = urlDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        // Strip trailing slash so every path append works correctly
        while trimmed.hasSuffix("/") { trimmed = String(trimmed.dropLast()) }
        savedURL  = trimmed
        pingState = .idle
        showURLSavedAlert = true
        Task { await portfolioVM.refresh() }
    }

    /// Pings the DRAFT URL (without saving first) and updates pingState.
    /// Auto-saves the URL if the ping succeeds — one less step for the user.
    private func testConnection() async {
        let trimmed = urlDraft
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !trimmed.isEmpty, !isTesting else { return }

        withAnimation { pingState = .testing }

        let (online, latencyMs) = await APIService.shared.pingURL(trimmed)

        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
            if online, let ms = latencyMs {
                pingState = .success(ms: ms)
                // Auto-save on success so the app immediately starts using the new URL
                savedURL  = trimmed
                urlDraft  = trimmed  // normalise the draft to match what was saved
            } else {
                pingState = .failed("Check the address, port, and that the server is running.")
            }
        }
    }

    private var refreshSection: some View {
        Section {
            Picker("Interval", selection: $savedInterval) {
                Text("15 seconds").tag(15.0)
                Text("30 seconds").tag(30.0)
                Text("1 minute").tag(60.0)
                Text("5 minutes").tag(300.0)
            }
            .onChange(of: savedInterval) { _, _ in
                // Restart the polling timer with the new interval
                portfolioVM.resetAutoRefreshTimer()
            }
        } header: {
            Text("Auto-Refresh Interval")
        } footer: {
            Text("How often the app polls the backend for updated portfolio data.")
        }
    }

    private var notificationsSection: some View {
        Section("Notifications") {
            if notificationsEnabled {
                Label("Notifications are enabled", systemImage: "bell.fill")
                    .foregroundStyle(.green)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Enable notifications to receive alerts when trades are filled or the kill switch fires.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button("Enable Notifications") {
                        Task {
                            notificationsEnabled = await NotificationService.shared.requestPermission()
                        }
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    // MARK: - Crypto exchange section

    private var cryptoSection: some View {
        Section {
            NavigationLink(destination: CryptoSettingsView()) {
                HStack {
                    Label("Crypto Exchange", systemImage: "bitcoinsign.circle.fill")
                    Spacer()
                    // Status dot — reads from Keychain to show saved state
                    Circle()
                        .fill(KeychainService.exists(for: .cryptoApiKey)
                              ? Color.teal : Color(.systemGray3))
                        .frame(width: 8, height: 8)
                    Text(KeychainService.exists(for: .cryptoApiKey)
                         ? (KeychainService.load(for: .cryptoExchange) ?? "").capitalized
                         : "Not connected")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Crypto")
        } footer: {
            Text("Connect Binance, Coinbase, Kraken, or Bybit. Testnet mode available.")
                .font(.caption)
        }
    }

    // MARK: - Alpaca connection section

    private var alpacaSection: some View {
        Section {
            NavigationLink(destination: AlpacaSettingsView()) {
                HStack {
                    Label("Alpaca Account", systemImage: "building.columns")
                    Spacer()
                    Circle()
                        .fill(portfolioVM.alpacaIsConnected ? Color.green : Color(.systemGray3))
                        .frame(width: 8, height: 8)
                    Text(portfolioVM.alpacaState.label)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Broker")
        } footer: {
            Text("Paper trading only. Connect your Alpaca account to enable live strategy execution.")
                .font(.caption)
        }
    }

    // MARK: - Security section

    private var securitySection: some View {
        Section {
            // Show/hide toggle so the user can verify the key without it being
            // visible on screen by default (like a password field).
            HStack {
                Group {
                    if showAPIKey {
                        TextField("Server bearer token (optional)", text: $apiKeyDraft)
                    } else {
                        SecureField("Server bearer token (optional)", text: $apiKeyDraft)
                    }
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.system(.body, design: .monospaced))

                Button {
                    showAPIKey.toggle()
                } label: {
                    Image(systemName: showAPIKey ? "eye.slash" : "eye")
                        .foregroundStyle(.secondary)
                }
            }

            // Status row
            HStack(spacing: 8) {
                Image(systemName: KeychainService.exists(for: .apiKey)
                      ? "checkmark.shield.fill" : "exclamationmark.shield")
                    .foregroundStyle(KeychainService.exists(for: .apiKey)
                                     ? .green : .orange)
                Text(KeychainService.exists(for: .apiKey) ? "API key stored" : "No API key set")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                // Save — writes to Keychain
                Button("Save Key") {
                    let trimmed = apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.isEmpty {
                        KeychainService.delete(for: .apiKey)
                    } else {
                        KeychainService.save(trimmed, for: .apiKey)
                    }
                    showAPIKeySavedAlert = true
                }
                .buttonStyle(.borderedProminent)

                // Clear — removes from Keychain so the server becomes publicly accessible
                Button("Clear", role: .destructive) {
                    KeychainService.delete(for: .apiKey)
                    apiKeyDraft = ""
                }
                .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity)

        } header: {
            Text("Security")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text("**This is your server's bearer token — not your Alpaca or crypto exchange keys.** It prevents unauthorized access to your backend.")
                Text("To generate one, run this on your VPS:")
                Text("python3 -c \"import secrets; print(secrets.token_urlsafe(32))\"")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.primary)
                Text("Set IOS_APP_API_KEY=<result> in your backend .env, then paste the same value above.")
                Text("Leave blank if your server is local-only and not exposed to the internet.")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private var aboutSection: some View {
        Section("About") {
            LabeledContent("App", value: "AetherTrade")
            LabeledContent(
                "Trading Mode",
                value: portfolioVM.portfolio?.isPaperTrading == true
                    ? "Paper Trading"
                    : portfolioVM.portfolio == nil ? "—" : "Live Trading"
            )
            if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
                LabeledContent("Version", value: version)
            }
        }
    }
}
