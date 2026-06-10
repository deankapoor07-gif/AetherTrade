//
//  AetherTradeApp.swift
//  AetherTrade
//
//  App entry point. Creates the two shared ViewModels and wires everything up.
//
//  AUTO-RECONNECT
//  ─────────────────────────────────────────────────────────────
//  If the user previously connected their Alpaca keys, they are saved in the
//  iOS Keychain. On every launch we silently re-send those keys to the backend
//  so the backend's in-memory Alpaca client is restored (it's lost on restart).
//

import SwiftUI

@main
struct AetherTradeApp: App {

    // Shared ViewModels — created once, live for the entire app session.
    // cryptoVM is here (not in ContentView) so both DashboardView and
    // CryptoView always share the same instance and connection state.
    @StateObject private var portfolioVM = PortfolioViewModel()
    @StateObject private var tradingVM   = TradingViewModel()
    @StateObject private var cryptoVM    = CryptoViewModel()

    @AppStorage("onboardingComplete") private var onboardingComplete = false

    var body: some Scene {
        WindowGroup {
            Group {
                if onboardingComplete {
                    ContentView()
                        .environmentObject(portfolioVM)
                        .environmentObject(tradingVM)
                        .environmentObject(cryptoVM)
                        .preferredColorScheme(nil)
                        .transition(.asymmetric(
                            insertion: .move(edge: .bottom).combined(with: .opacity),
                            removal:   .opacity
                        ))
                        .task {
                            _ = await NotificationService.shared.requestPermission()
                            await portfolioVM.autoReconnect()
                        }
                } else {
                    OnboardingView()
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.5), value: onboardingComplete)
        }
    }
}
