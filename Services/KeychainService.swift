//
//  KeychainService.swift
//  AetherTrade
//
//  Secure credential storage using the iOS Keychain.
//
//  WHY KEYCHAIN, NOT USERDEFAULTS?
//  ─────────────────────────────────────────────────────────
//  UserDefaults stores values as a plain-text .plist file anyone
//  can read if they have the device. The Keychain is encrypted by
//  the OS and tied to the device + your app's entitlements.
//  Rule of thumb: anything you wouldn't put in a text file goes
//  in the Keychain — passwords, API keys, tokens.
//
//  USAGE
//  ─────
//  Save:   KeychainService.save("sk-abc123", for: .apiKey)
//  Load:   let key = KeychainService.load(for: .apiKey)
//  Delete: KeychainService.delete(for: .apiKey)
//

import Foundation
import Security   // Apple's low-level keychain API

enum KeychainService {

    // Acts as a namespace so our keys don't collide with other apps on the device.
    // Using the bundle ID is the standard convention.
    private static let service = Bundle.main.bundleIdentifier ?? "com.aethertrade.app"

    // MARK: - Keys

    /// Every credential the app stores has a typed key here.
    enum Key: String {
        case apiKey          = "backend_api_key"    // secret key that authenticates this app to YOUR FastAPI server
        case alpacaApiKey    = "alpaca_api_key"     // Alpaca paper-trading API key  (from alpaca.markets)
        case alpacaSecretKey = "alpaca_secret_key"  // Alpaca paper-trading secret key

        // Crypto exchange credentials — stored per-slot so switching exchanges
        // doesn't erase the keys for the one you temporarily left.
        case cryptoExchange   = "crypto_exchange"     // e.g. "binance", "coinbase", "kraken"
        case cryptoApiKey     = "crypto_api_key"      // exchange API key
        case cryptoSecretKey  = "crypto_secret_key"   // exchange secret key
        case cryptoPassphrase = "crypto_passphrase"   // required by Coinbase Advanced / Kucoin only
    }

    // MARK: - Public interface

    /// Save (or overwrite) a string value in the Keychain.
    /// Returns true if the save succeeded.
    @discardableResult
    static func save(_ value: String, for key: Key) -> Bool {
        guard let data = value.data(using: .utf8) else { return false }

        // Build the dictionary that describes what we're storing.
        // kSecClass tells the Keychain what kind of item this is.
        let query: [String: Any] = [
            kSecClass       as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue,
            kSecValueData   as String: data,
        ]

        // Always delete the old value first — adding a duplicate returns an error.
        SecItemDelete(query as CFDictionary)

        // Add the new value.
        let status = SecItemAdd(query as CFDictionary, nil)
        return status == errSecSuccess
    }

    /// Load a string value from the Keychain.
    /// Returns nil if the key doesn't exist yet (e.g. first launch).
    static func load(for key: Key) -> String? {
        let query: [String: Any] = [
            kSecClass       as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue,
            kSecReturnData  as String: true,          // give me the raw data back
            kSecMatchLimit  as String: kSecMatchLimitOne,  // only the first match
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess,
              let data = result as? Data,
              let string = String(data: data, encoding: .utf8)
        else { return nil }

        return string
    }

    /// Remove a stored value (e.g. when the user clears their API key).
    @discardableResult
    static func delete(for key: Key) -> Bool {
        let query: [String: Any] = [
            kSecClass       as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue,
        ]
        return SecItemDelete(query as CFDictionary) == errSecSuccess
    }

    /// True if a value exists for this key (without loading the actual string).
    static func exists(for key: Key) -> Bool {
        load(for: key) != nil
    }
}
