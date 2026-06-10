//
//  KillSwitchOverlay.swift
//  AetherTrade
//
//  Two components placed by ContentView:
//
//  KillSwitchFAB      — large pill-shaped FAB, centered at the bottom, always visible
//                       above the tab bar when trading is active. One tap opens a
//                       confirmation dialog; the button is intentionally wide so it
//                       can't be tapped by accident.
//
//  KillSwitchOverlay  — full-screen red cover shown when the kill switch fires.
//                       Blocks every other UI until the user explicitly resumes.
//

import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Kill Switch FAB (Floating Action Button)
// ─────────────────────────────────────────────────────────────────────────────

struct KillSwitchFAB: View {

    @EnvironmentObject private var portfolioVM: PortfolioViewModel

    @State private var showConfirm  = false
    @State private var breatheRing  = false
    @State private var appeared     = false

    var body: some View {
        VStack(spacing: 8) {
            armedBadge
            mainButton
        }
        .scaleEffect(appeared ? 1 : 0.75)
        .opacity(appeared ? 1 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.65)) {
                appeared = true
            }
            // Slight delay so the entrance finishes before the ring starts
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                breatheRing = true
            }
        }
        .confirmationDialog(
            "Activate Kill Switch?",
            isPresented: $showConfirm,
            titleVisibility: .visible
        ) {
            Button("Stop All Trading Now", role: .destructive) {
                Task { await portfolioVM.triggerKillSwitch(reason: "Manual emergency stop") }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Immediately cancels all open orders and disables every active strategy. You can resume from the next screen.")
        }
    }

    // MARK: Armed badge

    private var armedBadge: some View {
        HStack(spacing: 5) {
            // Blinking dot
            Circle()
                .fill(Color.red)
                .frame(width: 5, height: 5)
                .opacity(breatheRing ? 1.0 : 0.3)
                .animation(
                    .easeInOut(duration: 0.9).repeatForever(autoreverses: true),
                    value: breatheRing
                )

            Text("ARMED · MONITORING")
                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                .tracking(1.4)
                .foregroundStyle(Color.red.opacity(0.85))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(Color.red.opacity(0.08))
                .overlay(
                    Capsule()
                        .strokeBorder(Color.red.opacity(0.25), lineWidth: 0.75)
                )
        )
    }

    // MARK: Main pill button

    private var mainButton: some View {
        Button { showConfirm = true } label: {
            ZStack {
                // ── Outer breathing halo ──────────────────────────────────
                Capsule()
                    .fill(Color.red.opacity(0.18))
                    .frame(width: 228, height: 62)
                    .scaleEffect(breatheRing ? 1.10 : 1.0)
                    .animation(
                        .easeInOut(duration: 2.0).repeatForever(autoreverses: true),
                        value: breatheRing
                    )

                // ── Thin ring ─────────────────────────────────────────────
                Capsule()
                    .strokeBorder(Color.red.opacity(0.35), lineWidth: 1)
                    .frame(width: 218, height: 56)
                    .scaleEffect(breatheRing ? 1.06 : 1.0)
                    .animation(
                        .easeInOut(duration: 2.0).delay(0.3).repeatForever(autoreverses: true),
                        value: breatheRing
                    )

                // ── Core button ───────────────────────────────────────────
                HStack(spacing: 11) {
                    ZStack {
                        Circle()
                            .fill(Color.white.opacity(0.15))
                            .frame(width: 34, height: 34)
                        Image(systemName: portfolioVM.killSwitchInProgress
                              ? "ellipsis" : "stop.circle.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(.white)
                            .symbolEffect(.variableColor, isActive: portfolioVM.killSwitchInProgress)
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text("KILL SWITCH")
                            .font(.system(size: 13, weight: .heavy))
                            .tracking(2.0)
                            .foregroundStyle(.white)
                        Text("Emergency Stop")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.68))
                    }
                }
                .padding(.horizontal, 22)
                .frame(width: 208, height: 50)
                .background(
                    LinearGradient(
                        colors: [
                            Color(red: 0.88, green: 0.12, blue: 0.12),
                            Color(red: 0.58, green: 0.05, blue: 0.05),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                )
                // Multi-layer shadow for depth
                .shadow(color: Color.red.opacity(0.60), radius: 14, y: 6)
                .shadow(color: Color.black.opacity(0.35), radius: 6, y: 3)
            }
        }
        .buttonStyle(KillSwitchButtonStyle())
        .disabled(portfolioVM.killSwitchInProgress)
    }
}

// Press-down spring feedback
private struct KillSwitchButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}


// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Full-Screen Kill Switch Overlay
// ─────────────────────────────────────────────────────────────────────────────

struct KillSwitchOverlay: View {

    @EnvironmentObject private var portfolioVM: PortfolioViewModel

    @State private var showResumeConfirm = false
    @State private var iconPulse         = false
    @State private var contentAppeared   = false

    var body: some View {
        ZStack {
            // Deep red gradient background
            LinearGradient(
                colors: [
                    Color(red: 0.68, green: 0.04, blue: 0.04),
                    Color(red: 0.28, green: 0.02, blue: 0.02),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            // Subtle radial glow behind the icon
            RadialGradient(
                colors: [Color.red.opacity(0.35), .clear],
                center: .init(x: 0.5, y: 0.38),
                startRadius: 0,
                endRadius: 260
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {

                // ── Top status badge ──────────────────────────────────────
                HStack {
                    Spacer()
                    safeBadge
                }
                .padding(.horizontal, 24)
                .padding(.top, 56)
                .opacity(contentAppeared ? 1 : 0)
                .offset(y: contentAppeared ? 0 : -10)

                Spacer()

                // ── Central icon + headline ───────────────────────────────
                centralContent
                    .opacity(contentAppeared ? 1 : 0)
                    .scaleEffect(contentAppeared ? 1 : 0.88)

                Spacer()

                // ── Details card ──────────────────────────────────────────
                if hasDetails {
                    detailsCard
                        .padding(.horizontal, 20)
                        .opacity(contentAppeared ? 1 : 0)
                        .offset(y: contentAppeared ? 0 : 20)
                }

                // ── Resume section ────────────────────────────────────────
                resumeSection
                    .padding(.horizontal, 24)
                    .padding(.top, 20)
                    .padding(.bottom, 52)
                    .opacity(contentAppeared ? 1 : 0)
                    .offset(y: contentAppeared ? 0 : 20)
            }
        }
        .onAppear {
            iconPulse = true
            withAnimation(.easeOut(duration: 0.45).delay(0.1)) {
                contentAppeared = true
            }
        }
        .confirmationDialog(
            "Resume Trading?",
            isPresented: $showResumeConfirm,
            titleVisibility: .visible
        ) {
            Button("Yes, Resume Trading", role: .destructive) {
                Task { await portfolioVM.resumeFromKillSwitch() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This re-enables all strategies and allows new orders to be placed. Confirm you understand what triggered the kill switch.")
        }
    }

    // MARK: Safe badge

    private var safeBadge: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Color.green)
                .frame(width: 6, height: 6)
            Text("SAFE  ·  TRADING HALTED")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(1.2)
                .foregroundStyle(Color.green.opacity(0.9))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(Color.green.opacity(0.10))
                .overlay(Capsule().strokeBorder(Color.green.opacity(0.30), lineWidth: 0.75))
        )
    }

    // MARK: Central content

    private var centralContent: some View {
        VStack(spacing: 22) {
            // Pulsing icon cluster
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.05))
                    .frame(width: 140, height: 140)
                    .scaleEffect(iconPulse ? 1.20 : 1.0)
                    .animation(
                        .easeInOut(duration: 1.8).repeatForever(autoreverses: true),
                        value: iconPulse
                    )

                Circle()
                    .fill(Color.white.opacity(0.09))
                    .frame(width: 104, height: 104)
                    .scaleEffect(iconPulse ? 1.10 : 1.0)
                    .animation(
                        .easeInOut(duration: 1.8).delay(0.2).repeatForever(autoreverses: true),
                        value: iconPulse
                    )

                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.15))
                        .frame(width: 76, height: 76)
                    Image(systemName: "stop.circle.fill")
                        .font(.system(size: 52))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.3), radius: 6)
                }
            }

            // Headline
            VStack(spacing: 8) {
                Text("TRADING HALTED")
                    .font(.system(size: 28, weight: .heavy))
                    .foregroundStyle(.white)
                    .tracking(3.0)

                Text("Emergency stop activated.\nAll orders cancelled.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.72))
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
            }
        }
    }

    // MARK: Details card

    private var hasDetails: Bool {
        portfolioVM.killSwitchActivatedAt != nil
        || !portfolioVM.killSwitchReason.isEmpty
        || !portfolioVM.killSwitchSummary.isEmpty
    }

    @ViewBuilder
    private var detailsCard: some View {
        VStack(alignment: .leading, spacing: 0) {

            if let time = portfolioVM.killSwitchActivatedAt {
                detailRow(
                    icon:  "clock.fill",
                    label: "Activated",
                    value: time.formatted(.dateTime.month(.abbreviated).day().hour().minute())
                )
            }

            if !portfolioVM.killSwitchReason.isEmpty {
                Divider()
                    .background(Color.white.opacity(0.15))
                    .padding(.vertical, 10)
                detailRow(
                    icon:  "exclamationmark.triangle.fill",
                    label: "Reason",
                    value: portfolioVM.killSwitchReason
                )
            }

            if !portfolioVM.killSwitchSummary.isEmpty {
                Divider()
                    .background(Color.white.opacity(0.15))
                    .padding(.vertical, 10)
                detailRow(
                    icon:  "checkmark.circle.fill",
                    label: "Actions taken",
                    value: portfolioVM.killSwitchSummary
                )
            }
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 18)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.15), lineWidth: 1)
                )
        )
    }

    private func detailRow(icon: String, label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.60))
                .frame(width: 14, height: 14, alignment: .top)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                Text(label)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.60))
                    .tracking(0.5)
                Text(value)
                    .font(.system(size: 13))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Resume section

    private var resumeSection: some View {
        VStack(spacing: 12) {
            Button {
                showResumeConfirm = true
            } label: {
                HStack(spacing: 10) {
                    if portfolioVM.resumeInProgress {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.red)
                    } else {
                        Image(systemName: "play.circle.fill")
                            .font(.title3)
                    }
                    Text(portfolioVM.resumeInProgress ? "Resuming…" : "Resume Trading")
                        .font(.system(size: 16, weight: .semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 17)
                .background(Color.white)
                .foregroundStyle(Color(red: 0.70, green: 0.04, blue: 0.04))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .shadow(color: .black.opacity(0.20), radius: 12, y: 5)
            }
            .disabled(portfolioVM.resumeInProgress)
            .buttonStyle(.plain)

            Text("Review the trigger reason before resuming.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.48))
                .multilineTextAlignment(.center)
        }
    }
}


// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Previews
// ─────────────────────────────────────────────────────────────────────────────

#Preview("FAB — Armed") {
    ZStack(alignment: .bottom) {
        Color(red: 0.08, green: 0.10, blue: 0.13)
            .ignoresSafeArea()

        // Simulate tab bar presence
        VStack {
            Spacer()
            Rectangle()
                .fill(Color(white: 0.12))
                .frame(height: 83)
        }
        .ignoresSafeArea()

        KillSwitchFAB()
            .environmentObject(PortfolioViewModel())
            .padding(.bottom, 100)
    }
    .preferredColorScheme(.dark)
}

#Preview("Overlay — Active") {
    let vm = PortfolioViewModel()
    vm.simulateKillSwitch(
        reason:  "Daily loss limit reached (−5.2%)",
        summary: "3 Alpaca orders cancelled · 2 strategies disabled"
    )
    return KillSwitchOverlay()
        .environmentObject(vm)
        .preferredColorScheme(.dark)
}

#Preview("Overlay — Minimal") {
    let vm = PortfolioViewModel()
    vm.simulateKillSwitch(reason: "Manual emergency stop", summary: "")
    return KillSwitchOverlay()
        .environmentObject(vm)
        .preferredColorScheme(.dark)
}
