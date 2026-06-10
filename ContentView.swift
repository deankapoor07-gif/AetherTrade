//
//  ContentView.swift
//  AetherTrade
//
//  Root tab navigator with a global kill switch layer.
//
//  LAYER STACK (bottom → top)
//  ─────────────────────────────────────────────────────────────
//  1. TabView            — five tabs (Dashboard, Strategies, Portfolio, History, Settings)
//  2. KillSwitchFAB      — large pill FAB, horizontally centered above the tab bar.
//                          Only shown when the kill switch is NOT active.
//  3. KillSwitchOverlay  — full-screen red overlay; sits above everything until
//                          the user deliberately taps "Resume Trading".
//

import SwiftUI

struct ContentView: View {

    @EnvironmentObject var portfolioVM: PortfolioViewModel
    @EnvironmentObject var tradingVM:   TradingViewModel
    @EnvironmentObject var cryptoVM:    CryptoViewModel

    var body: some View {
        // Bottom alignment keeps the FAB horizontally centered
        ZStack(alignment: .bottom) {

            // ── 1. Tab bar ────────────────────────────────────────
            TabView {
                DashboardView()
                    .tabItem { Label("Dashboard",  systemImage: "house.fill") }

                StrategiesView()
                    .tabItem { Label("Strategies", systemImage: "cpu") }

                PortfolioView()
                    .tabItem { Label("Portfolio",  systemImage: "chart.bar.fill") }

                TradesView()
                    .tabItem { Label("History",    systemImage: "list.bullet") }

                SettingsView()
                    .tabItem { Label("Settings",   systemImage: "gearshape.fill") }
            }
            .tint(.teal)

            // ── 2. Kill Switch FAB (centered, above tab bar) ──────
            if !portfolioVM.killSwitchActive {
                KillSwitchFAB()
                    .padding(.bottom, 96)           // clears tab bar + home indicator
                    .transition(
                        .asymmetric(
                            insertion: .scale(scale: 0.75, anchor: .bottom)
                                .combined(with: .opacity),
                            removal:   .scale(scale: 0.85, anchor: .bottom)
                                .combined(with: .opacity)
                        )
                    )
                    .zIndex(100)
            }

            // ── 3. Full-screen kill switch overlay ────────────────
            if portfolioVM.killSwitchActive {
                KillSwitchOverlay()
                    .transition(
                        .opacity
                        .combined(with: .scale(scale: 1.02, anchor: .center))
                    )
                    .zIndex(1000)
            }
        }
        .animation(.spring(response: 0.40, dampingFraction: 0.78),
                   value: portfolioVM.killSwitchActive)
        .preferredColorScheme(.dark)
    }
}

// MARK: - Previews

#Preview("Normal") {
    ContentView()
        .environmentObject(PortfolioViewModel())
        .environmentObject(TradingViewModel())
        .environmentObject(CryptoViewModel())
        .preferredColorScheme(.dark)
}

#Preview("Kill Switch Active") {
    let vm = PortfolioViewModel()
    vm.simulateKillSwitch(
        reason:  "Daily loss limit reached (−5.2%)",
        summary: "3 Alpaca orders cancelled · 2 strategies disabled"
    )
    return ContentView()
        .environmentObject(vm)
        .environmentObject(TradingViewModel())
        .environmentObject(CryptoViewModel())
        .preferredColorScheme(.dark)
}
 
