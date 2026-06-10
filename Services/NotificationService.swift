//
//  NotificationService.swift
//  AetherTrade
//
//  Local push notifications for trade events.
//  These are LOCAL (on-device) notifications — no push server needed.
//  The app generates them itself when polling detects a new filled
//  trade or when the kill switch is activated.
//

import Foundation
import UserNotifications

final class NotificationService {

    static let shared = NotificationService()
    private init() {}

    // Ask the user for permission to show notifications.
    // Call this once on first launch.
    func requestPermission() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    // Check whether the user has granted notification permission
    func hasPermission() async -> Bool {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus == .authorized
    }

    // Send a notification right now (nil trigger = deliver immediately)
    func send(title: String, body: String, identifier: String = UUID().uuidString) {
        let content     = UNMutableNotificationContent()
        content.title   = title
        content.body    = body
        content.sound   = .default
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    // Called when a trade order is confirmed as filled
    func notifyTradeFilled(symbol: String, side: String, qty: Double, price: Double) {
        let total = String(format: "%.2f", qty * price)
        send(
            title: "Trade Filled: \(side.uppercased()) \(symbol)",
            body:  "\(String(format: "%.0f", qty)) shares @ $\(String(format: "%.2f", price)) · Total $\(total)"
        )
    }

    // Called immediately when the kill switch is activated
    func notifyKillSwitchActivated() {
        send(
            title:      "Kill Switch Activated",
            body:       "All automated trading has been stopped immediately.",
            identifier: "kill-switch-activated"    // fixed ID prevents duplicate alerts
        )
    }
}
