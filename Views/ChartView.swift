//
//  ChartView.swift
//  AetherTrade
//
//  Price chart with moving average overlays.
//  Uses Apple's Swift Charts framework (requires iOS 16+).
//
//  MA 20 (orange) = 20-bar simple moving average — tracks short-term trend
//  MA 50 (purple) = 50-bar simple moving average — tracks medium-term trend
//  A BUY signal fires when MA 20 crosses above MA 50.
//

import SwiftUI
import Charts

struct ChartView: View {

    @StateObject private var chartVM    = ChartViewModel()
    @State private var symbolInput      = "AAPL"
    @FocusState private var inputFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                symbolBar
                Divider()
                timeframePicker
                chartContent
                Spacer()
            }
            .navigationTitle(chartVM.symbol)
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: - Symbol search bar

    private var symbolBar: some View {
        HStack(spacing: 10) {
            TextField("Symbol (e.g. AAPL)", text: $symbolInput)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .onSubmit { submitSymbol() }
                .focused($inputFocused)
                .padding(10)
                .background(Color(.tertiarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 10))

            Button("Go") { submitSymbol() }
                .buttonStyle(.borderedProminent)
        }
        .padding()
    }

    // MARK: - 1D / 1W / 1M timeframe picker

    private var timeframePicker: some View {
        Picker("Timeframe", selection: $chartVM.selectedTimeframe) {
            ForEach(Timeframe.allCases) { tf in
                Text(tf.rawValue).tag(tf)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal)
        .padding(.vertical, 8)
        .onChange(of: chartVM.selectedTimeframe) { _, newTf in
            chartVM.changeTimeframe(newTf)
        }
    }

    // MARK: - Chart area

    @ViewBuilder
    private var chartContent: some View {
        if chartVM.isLoading {
            Spacer()
            ProgressView("Loading \(chartVM.symbol)…")
            Spacer()

        } else if let error = chartVM.errorMessage {
            Spacer()
            VStack(spacing: 14) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 40))
                    .foregroundStyle(.orange)
                Text(error)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
                Button("Retry") {
                    Task { await chartVM.fetchPriceData() }
                }
                .buttonStyle(.bordered)
            }
            Spacer()

        } else if chartVM.priceBars.isEmpty {
            Spacer()
            VStack(spacing: 14) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.system(size: 40))
                    .foregroundStyle(.secondary)
                Text("No chart data available.")
                    .foregroundStyle(.secondary)
            }
            Spacer()

        } else {
            priceChart
                .padding()
        }
    }

    // MARK: - Swift Charts price chart

    private var priceChart: some View {
        VStack(alignment: .leading, spacing: 8) {

            // Current price and change callout
            if let last = chartVM.priceBars.last {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("$\(String(format: "%.2f", last.close))")
                        .font(.title2.weight(.bold))
                    if let first = chartVM.priceBars.first {
                        let change = last.close - first.close
                        let pct    = (change / first.close) * 100
                        let sign   = change >= 0 ? "+" : ""
                        Text("\(sign)\(String(format: "%.2f", change)) (\(sign)\(String(format: "%.2f", pct))%)")
                            .font(.subheadline)
                            .foregroundStyle(change >= 0 ? .green : .red)
                    }
                }
            }

            // The chart itself
            Chart {
                // Close price line
                ForEach(chartVM.priceBars) { bar in
                    LineMark(
                        x: .value("Time",  bar.time),
                        y: .value("Price", bar.close)
                    )
                    .foregroundStyle(by: .value("Series", "Price"))
                    .interpolationMethod(.catmullRom)
                }

                // MA 20 line (orange)
                ForEach(chartVM.ma20Points) { pt in
                    LineMark(
                        x: .value("Time", pt.time),
                        y: .value("MA20", pt.value)
                    )
                    .foregroundStyle(by: .value("Series", "MA 20"))
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
                }

                // MA 50 line (purple, dashed)
                ForEach(chartVM.ma50Points) { pt in
                    LineMark(
                        x: .value("Time", pt.time),
                        y: .value("MA50", pt.value)
                    )
                    .foregroundStyle(by: .value("Series", "MA 50"))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                }
            }
            .chartYScale(domain: chartVM.priceRange)
            .chartForegroundStyleScale([
                "Price": Color.blue,
                "MA 20": Color.orange,
                "MA 50": Color.purple
            ])
            .chartLegend(position: .top, alignment: .leading)
            .frame(height: 280)
        }
    }

    // MARK: - Helpers

    private func submitSymbol() {
        inputFocused = false
        chartVM.changeSymbol(symbolInput)
    }
}
