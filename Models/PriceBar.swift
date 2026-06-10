//
//  PriceBar.swift
//  AetherTrade
//
//  One OHLCV (Open / High / Low / Close / Volume) price bar.
//  Used to draw the price chart. Returned by /price/{symbol}.
//

import Foundation

struct PriceBar: Identifiable, Codable {
    let id: UUID
    let time: Date
    let open: Double
    let high: Double
    let low: Double
    let close: Double
    let volume: Double

    // True if price moved up during this bar (green candle)
    var isBullish: Bool { close >= open }

    // Custom init so `id` defaults to a fresh UUID when created locally
    init(id: UUID = UUID(), time: Date, open: Double, high: Double,
         low: Double, close: Double, volume: Double) {
        self.id     = id
        self.time   = time
        self.open   = open
        self.high   = high
        self.low    = low
        self.close  = close
        self.volume = volume
    }

    // Custom decoder: if the server doesn't send an `id`, generate one
    enum CodingKeys: CodingKey {
        case id, time, open, high, low, close, volume
    }

    init(from decoder: Decoder) throws {
        let c  = try decoder.container(keyedBy: CodingKeys.self)
        id     = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        time   = try c.decode(Date.self,   forKey: .time)
        open   = try c.decode(Double.self, forKey: .open)
        high   = try c.decode(Double.self, forKey: .high)
        low    = try c.decode(Double.self, forKey: .low)
        close  = try c.decode(Double.self, forKey: .close)
        volume = try c.decode(Double.self, forKey: .volume)
    }
}
