//
//  OnboardingView.swift
//  AetherTrade
//
//  Five-page onboarding flow shown on first launch.
//  Pages: Welcome → How It Works → Safety → Risk Warning → Risk Quiz
//
//  Completion is gated behind:
//    1. Risk acknowledgment toggle (page 4)
//    2. Passing a 3-question risk quiz (page 5)
//

import SwiftUI

// MARK: - OnboardingView

struct OnboardingView: View {

    @AppStorage("onboardingComplete") private var onboardingComplete = false

    @State private var page         = 0
    @State private var riskAccepted = false
    @State private var answers      = [Int?](repeating: nil, count: 3)
    @State private var quizChecked  = false
    @State private var allCorrect   = false

    // MARK: - Quiz data

    private struct Question {
        let text: String; let options: [String]; let correct: Int; let explanation: String
    }

    private let questions: [Question] = [
        Question(
            text:    "What happens when the daily loss limit (-5%) is reached?",
            options: ["Nothing — trading continues normally",
                      "All trading halts automatically via the kill switch",
                      "A warning notification is sent but nothing stops"],
            correct: 1,
            explanation: "AetherTrade triggers the kill switch at -5% daily loss, cancelling all open orders immediately."
        ),
        Question(
            text:    "What is paper trading?",
            options: ["Simulated trading with virtual money — zero real funds at risk",
                      "Trading low-priced penny stocks",
                      "A type of futures contract on physical commodities"],
            correct: 0,
            explanation: "Paper trading is simulated. You test strategies with virtual money before risking real capital."
        ),
        Question(
            text:    "Who bears full responsibility for trading losses in AetherTrade?",
            options: ["The app developer and its contributors",
                      "Your broker (Alpaca) for executing the orders",
                      "You, as the user, are solely responsible"],
            correct: 2,
            explanation: "You are solely responsible. Algorithmic tools provide no profit guarantee and can lose money."
        ),
    ]

    // MARK: - Background colours

    private var bgColors: [Color] {
        let palettes: [[Color]] = [
            [Color(red: 0.03, green: 0.11, blue: 0.17), Color(red: 0.01, green: 0.04, blue: 0.09)],
            [Color(red: 0.05, green: 0.05, blue: 0.15), Color(red: 0.01, green: 0.01, blue: 0.08)],
            [Color(red: 0.03, green: 0.13, blue: 0.13), Color(red: 0.01, green: 0.06, blue: 0.06)],
            [Color(red: 0.15, green: 0.03, blue: 0.03), Color(red: 0.08, green: 0.01, blue: 0.01)],
            [Color(red: 0.05, green: 0.05, blue: 0.15), Color(red: 0.01, green: 0.01, blue: 0.08)],
        ]
        return palettes[min(page, palettes.count - 1)]
    }

    // MARK: - Body

    var body: some View {
        ZStack(alignment: .bottom) {

            // Animated gradient background
            LinearGradient(colors: bgColors, startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 0.55), value: page)

            // Page content
            Group {
                switch page {
                case 0: welcomePage
                case 1: howItWorksPage
                case 2: safetyPage
                case 3: riskPage
                default: quizPage
                }
            }
            .id(page)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .transition(.asymmetric(
                insertion: .move(edge: .trailing).combined(with: .opacity),
                removal:   .move(edge: .leading).combined(with: .opacity)
            ))

            // Bottom navigation
            navBar
        }
        .animation(.easeInOut(duration: 0.38), value: page)
        .ignoresSafeArea(edges: .bottom)
        .preferredColorScheme(.dark)
    }

    // MARK: - Navigation bar

    private var navBar: some View {
        VStack(spacing: 16) {
            // Page indicator dots
            HStack(spacing: 7) {
                ForEach(0..<5, id: \.self) { i in
                    Capsule()
                        .fill(i == page ? Color.teal : Color.white.opacity(0.22))
                        .frame(width: i == page ? 26 : 7, height: 7)
                        .animation(.spring(duration: 0.32), value: page)
                }
            }

            // Primary action button
            Button(action: handlePrimary) {
                HStack(spacing: 8) {
                    if page == 4, quizChecked, !allCorrect {
                        Image(systemName: "arrow.counterclockwise").font(.subheadline.weight(.bold))
                    }
                    Text(primaryLabel).font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 17)
                .background(primaryEnabled ? Color.teal : Color.white.opacity(0.14))
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .animation(.easeInOut(duration: 0.2), value: primaryEnabled)
            }
            .disabled(!primaryEnabled)

            // Skip / spacer
            if page < 3 {
                Button("Skip intro") { withAnimation(.easeInOut(duration: 0.38)) { page = 3 } }
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.38))
            } else {
                Color.clear.frame(height: 20)
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 16)
        .padding(.bottom, 52)
        .background(
            LinearGradient(
                colors: [Color.clear, Color.black.opacity(0.72)],
                startPoint: .top, endPoint: .bottom
            )
        )
    }

    private var primaryLabel: String {
        switch page {
        case 0: return "Get Started"
        case 3: return riskAccepted ? "I Understand the Risks →" : "Accept the Terms Below First"
        case 4 where quizChecked && allCorrect:  return "Begin Trading"
        case 4 where quizChecked && !allCorrect: return "Try Again"
        case 4: return answers.allSatisfy({ $0 != nil }) ? "Check My Answers" : "Answer All Questions to Continue"
        default: return "Next"
        }
    }

    private var primaryEnabled: Bool {
        switch page {
        case 3: return riskAccepted
        case 4:
            if quizChecked { return true }
            return answers.allSatisfy { $0 != nil }
        default: return true
        }
    }

    private func handlePrimary() {
        switch page {
        case 4:
            if quizChecked && allCorrect {
                onboardingComplete = true
            } else if quizChecked && !allCorrect {
                withAnimation(.easeInOut(duration: 0.3)) {
                    quizChecked = false
                    allCorrect  = false
                    answers     = [nil, nil, nil]
                }
            } else {
                withAnimation(.spring(duration: 0.4)) {
                    quizChecked = true
                    allCorrect  = zip(answers, questions).allSatisfy { a, q in a == q.correct }
                }
            }
        default:
            withAnimation(.easeInOut(duration: 0.38)) { page = min(page + 1, 4) }
        }
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - PAGE 1: Welcome
    // ─────────────────────────────────────────────────────────────

    private var welcomePage: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {

                // Illustration
                ZStack {
                    Circle()
                        .fill(Color.teal.opacity(0.07))
                        .frame(width: 210, height: 210)
                    Circle()
                        .fill(Color.teal.opacity(0.12))
                        .frame(width: 155, height: 155)
                    Circle()
                        .fill(Color.teal.opacity(0.17))
                        .frame(width: 105, height: 105)
                    ZStack {
                        Circle()
                            .fill(LinearGradient(
                                colors: [Color.teal, Color.teal.opacity(0.65)],
                                startPoint: .topLeading, endPoint: .bottomTrailing
                            ))
                            .frame(width: 82, height: 82)
                        Image(systemName: "chart.line.uptrend.xyaxis")
                            .font(.system(size: 38, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
                .padding(.top, 72)
                .padding(.bottom, 38)

                // Headline
                VStack(spacing: 12) {
                    Text("AetherTrade")
                        .font(.system(size: 40, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Algorithmic trading built around\none principle: protect your capital first.")
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.72))
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                }
                .padding(.horizontal, 28)

                // Feature pills
                HStack(spacing: 10) {
                    pill("flask.fill",            "Paper First")
                    pill("stop.circle.fill",      "Kill Switch")
                    pill("shield.checkered",      "Risk Guard")
                }
                .padding(.top, 32)
                .padding(.horizontal, 20)

                // Three highlights
                VStack(spacing: 12) {
                    highlightRow(
                        icon: "cpu.fill", color: .purple,
                        title: "4 Algorithmic Strategies",
                        body: "MA Crossover, RSI, Breakout, and Bollinger — running 24/7."
                    )
                    highlightRow(
                        icon: "lock.shield.fill", color: .teal,
                        title: "Keychain-Protected Keys",
                        body: "Your Alpaca and exchange credentials are stored securely in iOS Keychain."
                    )
                    highlightRow(
                        icon: "bell.badge.fill", color: .orange,
                        title: "Instant Alerts",
                        body: "Push notifications for signals, fills, and emergency stop events."
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 24)

                Spacer().frame(height: 190)
            }
        }
    }

    private func pill(_ icon: String, _ label: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.caption.weight(.semibold)).foregroundStyle(.teal)
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.88))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color.white.opacity(0.07))
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
    }

    private func highlightRow(icon: String, color: Color, title: String, body: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(color.opacity(0.16))
                    .frame(width: 42, height: 42)
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(color)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                Text(body).font(.caption).foregroundStyle(.white.opacity(0.58))
            }
            Spacer()
        }
        .padding(14)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.white.opacity(0.07), lineWidth: 1))
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - PAGE 2: How It Works
    // ─────────────────────────────────────────────────────────────

    private var howItWorksPage: some View {
        let strategies: [(String, String, String, Color)] = [
            ("chart.line.uptrend.xyaxis",        "MA Crossover",       "Trend following via 20/50 moving average crossovers", .teal),
            ("arrow.up.arrow.down.circle.fill",  "RSI Mean Reversion", "Buy oversold dips, sell overbought peaks via RSI",    .purple),
            ("bolt.circle.fill",                 "Breakout Momentum",  "Capture explosive moves beyond key resistance levels", .orange),
            ("waveform.badge.magnifyingglass",   "Bollinger Squeeze",  "Trade volatility contractions before price expansions", .blue),
        ]
        return ScrollView(showsIndicators: false) {
            VStack(spacing: 28) {
                pageHeader(
                    icon: "cpu.fill", color: .purple,
                    title: "Algorithmic Strategies",
                    subtitle: "AetherTrade runs automated strategies that scan for setups, execute trades, and manage risk — without manual intervention."
                )

                VStack(spacing: 10) {
                    ForEach(strategies, id: \.0) { icon, name, desc, color in
                        strategyRow(icon: icon, name: name, desc: desc, color: color)
                    }
                }
                .padding(.horizontal, 20)

                // Flow diagram
                VStack(spacing: 0) {
                    flowStep(number: "1", title: "Scan",    desc: "Strategy monitors market data every minute",    color: .teal)
                    flowConnector
                    flowStep(number: "2", title: "Signal",  desc: "Conditions met → entry signal generated",       color: .purple)
                    flowConnector
                    flowStep(number: "3", title: "Execute", desc: "Order placed via Alpaca or your crypto exchange", color: .orange)
                    flowConnector
                    flowStep(number: "4", title: "Guard",   desc: "Risk engine monitors stop-loss & daily limits",  color: .red)
                }
                .padding(.horizontal, 20)

                infoNote(icon: "flask.fill", color: .teal,
                    text: "All strategies start in paper trading mode. No real money is risked until you explicitly enable live trading.")
                    .padding(.horizontal, 20)

                Spacer().frame(height: 190)
            }
        }
    }

    private func strategyRow(icon: String, name: String, desc: String, color: Color) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(color.opacity(0.16)).frame(width: 46, height: 46)
                Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(color)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                Text(desc).font(.caption).foregroundStyle(.white.opacity(0.58))
            }
            Spacer()
        }
        .padding(14)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }

    private func flowStep(number: String, title: String, desc: String, color: Color) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(color.opacity(0.18)).frame(width: 36, height: 36)
                Text(number).font(.subheadline.weight(.heavy)).foregroundStyle(color)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.bold)).foregroundStyle(.white)
                Text(desc).font(.caption).foregroundStyle(.white.opacity(0.58))
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var flowConnector: some View {
        Rectangle()
            .fill(Color.white.opacity(0.12))
            .frame(width: 2, height: 10)
            .padding(.leading, 31)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - PAGE 3: Safety First
    // ─────────────────────────────────────────────────────────────

    private var safetyPage: some View {
        let features: [(String, String, String, Color)] = [
            ("stop.circle.fill",            "Kill Switch",       "One tap halts all trading instantly from any screen — even mid-order.", .red),
            ("exclamationmark.triangle.fill","Daily Loss Limit", "If you lose 5% in a single day, all trading stops automatically.", .orange),
            ("flask.fill",                  "Paper Trading",     "Test every strategy with virtual money before committing real capital.", .teal),
            ("chart.bar.fill",              "Risk Score 0–100",  "Live portfolio health score based on P&L, concentration, and position count.", .blue),
            ("percent",                     "Per-Trade Sizing",  "Each strategy has a configurable max risk %, stop-loss, and take-profit.", .purple),
            ("lock.shield.fill",            "Secure Key Storage","Alpaca and exchange API keys are stored in the iOS Keychain — never plaintext.", .green),
        ]
        return ScrollView(showsIndicators: false) {
            VStack(spacing: 28) {
                pageHeader(
                    icon: "shield.checkered", color: .teal,
                    title: "Safety First",
                    subtitle: "Every feature in AetherTrade is designed around one goal: keeping your capital safe."
                )

                VStack(spacing: 10) {
                    ForEach(features, id: \.0) { icon, title, desc, color in
                        safetyRow(icon: icon, title: title, desc: desc, color: color)
                    }
                }
                .padding(.horizontal, 20)

                // Kill switch callout
                HStack(spacing: 14) {
                    ZStack {
                        Circle().fill(Color.red.opacity(0.18)).frame(width: 48, height: 48)
                        Image(systemName: "stop.fill").font(.system(size: 20, weight: .bold)).foregroundStyle(.red)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("The Kill Switch is always visible")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        Text("A floating red button appears above the tab bar on every screen. One tap → confirm → all trading stops.")
                            .font(.caption).foregroundStyle(.white.opacity(0.6))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(16)
                .background(Color.red.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.red.opacity(0.25), lineWidth: 1))
                .padding(.horizontal, 20)

                Spacer().frame(height: 190)
            }
        }
    }

    private func safetyRow(icon: String, title: String, desc: String, color: Color) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(color.opacity(0.15)).frame(width: 40, height: 40)
                Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(color)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                Text(desc).font(.caption).foregroundStyle(.white.opacity(0.58))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.subheadline)
                .foregroundStyle(.teal.opacity(0.65))
        }
        .padding(14)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.white.opacity(0.07), lineWidth: 1))
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - PAGE 4: Risk Warning
    // ─────────────────────────────────────────────────────────────

    private var riskPage: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 24) {

                // Illustration
                VStack(spacing: 16) {
                    ZStack {
                        Circle().fill(Color.red.opacity(0.08)).frame(width: 140, height: 140)
                        Circle().fill(Color.red.opacity(0.14)).frame(width: 105, height: 105)
                        Circle().fill(Color.red.opacity(0.20)).frame(width: 76, height: 76)
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 36))
                            .foregroundStyle(.red)
                    }
                    .padding(.top, 56)

                    Text("Important Risk Warning")
                        .font(.system(size: 26, weight: .heavy))
                        .foregroundStyle(.white)
                    Text("Please read carefully before proceeding.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.55))
                }

                // Risk cards
                VStack(spacing: 10) {
                    riskCard("Trading involves substantial risk",
                        "You can lose some or all of your invested capital. Past strategy performance does not guarantee future results.")
                    riskCard("Algorithms can and do fail",
                        "Automated strategies may generate incorrect signals, fail during volatility, or be impaired by connectivity issues.")
                    riskCard("Not financial advice",
                        "AetherTrade is a tool, not a licensed financial advisor. Nothing in this app constitutes investment or financial advice.")
                    riskCard("You are solely responsible",
                        "All trading decisions, their execution, and any resulting losses or gains are your responsibility alone.")
                    riskCard("Only trade what you can lose",
                        "Never use funds you cannot afford to lose. Algorithmic trading amplifies both gains and losses.")
                }
                .padding(.horizontal, 20)

                // Acknowledgment toggle
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { riskAccepted.toggle() }
                } label: {
                    HStack(alignment: .top, spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 7)
                                .fill(riskAccepted ? Color.teal : Color.white.opacity(0.10))
                                .frame(width: 28, height: 28)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7)
                                        .strokeBorder(riskAccepted ? Color.clear : Color.white.opacity(0.22), lineWidth: 1.5)
                                )
                            if riskAccepted {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .padding(.top, 1)

                        Text("I have read and understood the risks above. I accept full responsibility for all trading decisions made through AetherTrade.")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.88))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                    }
                    .padding(16)
                    .background(Color.white.opacity(riskAccepted ? 0.09 : 0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(riskAccepted ? Color.teal.opacity(0.5) : Color.white.opacity(0.10), lineWidth: 1.5)
                    )
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 20)

                Spacer().frame(height: 190)
            }
        }
    }

    private func riskCard(_ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.subheadline)
                .foregroundStyle(.red.opacity(0.75))
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                Text(body).font(.caption).foregroundStyle(.white.opacity(0.58))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .background(Color.red.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.red.opacity(0.18), lineWidth: 1))
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - PAGE 5: Risk Quiz
    // ─────────────────────────────────────────────────────────────

    private var quizPage: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 24) {
                pageHeader(
                    icon: "checkmark.seal.fill", color: .teal,
                    title: "Quick Knowledge Check",
                    subtitle: "Answer these 3 questions correctly to confirm you understand how AetherTrade works and its risks."
                )

                VStack(spacing: 16) {
                    ForEach(Array(questions.enumerated()), id: \.offset) { i, q in
                        quizCard(index: i, question: q)
                    }
                }
                .padding(.horizontal, 20)

                if quizChecked {
                    quizResultBanner
                        .padding(.horizontal, 20)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                Spacer().frame(height: 190)
            }
        }
        .animation(.spring(duration: 0.4), value: quizChecked)
    }

    private func quizCard(index: Int, question: Question) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Text("Q\(index + 1)")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.teal)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Color.teal.opacity(0.15))
                    .clipShape(Capsule())
                Text(question.text)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 7) {
                ForEach(Array(question.options.enumerated()), id: \.offset) { j, option in
                    let selected   = answers[index] == j
                    let isCorrect  = j == question.correct
                    Button {
                        if !quizChecked { answers[index] = j }
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(optionCircleFill(selected: selected, isCorrect: isCorrect))
                                    .frame(width: 28, height: 28)
                                if quizChecked && isCorrect {
                                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                                } else if quizChecked && selected && !isCorrect {
                                    Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                                } else {
                                    Text(["A","B","C"][j])
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(selected ? .white : .white.opacity(0.45))
                                }
                            }
                            Text(option)
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(selected ? 1.0 : 0.68))
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                        }
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background(optionRowFill(selected: selected, isCorrect: isCorrect))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(optionBorder(selected: selected, isCorrect: isCorrect), lineWidth: 1.5)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(quizChecked)
                    .animation(.easeInOut(duration: 0.18), value: answers[index])
                }
            }

            if quizChecked {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: answers[index] == question.correct ? "checkmark.circle.fill" : "info.circle.fill")
                        .font(.caption)
                        .foregroundStyle(answers[index] == question.correct ? .teal : .orange)
                    Text(question.explanation)
                        .font(.caption)
                        .foregroundStyle(answers[index] == question.correct ? Color.teal.opacity(0.9) : Color.orange.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(16)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(
                    quizChecked
                        ? (answers[index] == questions[index].correct ? Color.teal.opacity(0.45) : Color.red.opacity(0.4))
                        : Color.white.opacity(0.08),
                    lineWidth: 1
                )
        )
        .animation(.easeInOut(duration: 0.28), value: quizChecked)
    }

    private var quizResultBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: allCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.title3)
                .foregroundStyle(allCorrect ? .teal : .red)
            VStack(alignment: .leading, spacing: 3) {
                Text(allCorrect ? "All 3 correct — you're ready!" : "Some answers were incorrect.")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                Text(allCorrect
                     ? "Tap \"Begin Trading\" below to enter the app."
                     : "Review the explanations above, then tap \"Try Again\".")
                    .font(.caption).foregroundStyle(.white.opacity(0.62))
            }
            Spacer()
        }
        .padding(16)
        .background(allCorrect ? Color.teal.opacity(0.14) : Color.red.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(allCorrect ? Color.teal.opacity(0.4) : Color.red.opacity(0.28), lineWidth: 1)
        )
    }

    // MARK: - Quiz colour helpers

    private func optionCircleFill(selected: Bool, isCorrect: Bool) -> Color {
        guard quizChecked else { return selected ? .teal : Color.white.opacity(0.12) }
        if isCorrect  { return .teal }
        if selected   { return .red }
        return Color.white.opacity(0.10)
    }

    private func optionRowFill(selected: Bool, isCorrect: Bool) -> Color {
        guard quizChecked else { return selected ? Color.teal.opacity(0.12) : Color.white.opacity(0.04) }
        if isCorrect  { return Color.teal.opacity(0.14) }
        if selected   { return Color.red.opacity(0.12) }
        return Color.white.opacity(0.03)
    }

    private func optionBorder(selected: Bool, isCorrect: Bool) -> Color {
        guard quizChecked else { return selected ? Color.teal.opacity(0.5) : Color.white.opacity(0.08) }
        if isCorrect  { return Color.teal.opacity(0.45) }
        if selected   { return Color.red.opacity(0.38) }
        return Color.white.opacity(0.06)
    }

    // ─────────────────────────────────────────────────────────────
    // MARK: - Shared helpers
    // ─────────────────────────────────────────────────────────────

    private func pageHeader(icon: String, color: Color, title: String, subtitle: String) -> some View {
        VStack(spacing: 18) {
            ZStack {
                Circle().fill(color.opacity(0.07)).frame(width: 170, height: 170)
                Circle().fill(color.opacity(0.12)).frame(width: 120, height: 120)
                ZStack {
                    Circle()
                        .fill(LinearGradient(
                            colors: [color, color.opacity(0.65)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        ))
                        .frame(width: 78, height: 78)
                    Image(systemName: icon)
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
            .padding(.top, 56)

            VStack(spacing: 10) {
                Text(title)
                    .font(.system(size: 28, weight: .heavy))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.62))
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .padding(.horizontal, 14)
            }
        }
        .padding(.horizontal, 24)
    }

    private func infoNote(icon: String, color: Color, text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.subheadline.weight(.semibold)).foregroundStyle(color)
            Text(text).font(.caption).foregroundStyle(.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(color.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(color.opacity(0.24), lineWidth: 1))
    }
}

// MARK: - Previews

#Preview("Welcome") { OnboardingView() }

#Preview("Dark") {
    OnboardingView()
        .preferredColorScheme(.dark)
}
