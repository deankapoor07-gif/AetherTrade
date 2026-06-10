//
//  APIService.swift
//  AetherTrade
//
//  Central HTTP client for all backend API calls.
//
//  SECURITY MODEL
//  ─────────────────────────────────────────────────────────────
//  The Alpaca API keys never leave your server — this file never
//  touches them. The only credentials here are:
//
//  • backendURL  — the IP/domain of your FastAPI server (UserDefaults,
//                  OK to store unencrypted — it's not a secret)
//  • apiKey      — the secret key that proves this app is allowed to
//                  talk to YOUR server (Keychain — encrypted by the OS)
//
//  Every request automatically includes the API key as a Bearer token:
//      Authorization: Bearer <your-api-key>
//
//  If the server returns 401 (Unauthorized) it means the key is wrong
//  or missing. The error surfaces in the UI so you can fix it in Settings.
//
//  HOW TO GET YOUR API KEY
//  ─────────────────────────────────────────────────────────────
//  On your VPS, run once:
//      python3 -c "import secrets; print(secrets.token_urlsafe(32))"
//  Copy the output. Set IOS_APP_API_KEY=<output> in your backend .env.
//  Paste the same value into Settings → Security in the iOS app.
//

import Foundation

// MARK: - UserDefaults keys

enum AppStorageKeys {
    static let backendURL      = "backendURL"
    static let refreshInterval = "refreshInterval"
    // NOTE: the API key is NOT stored here — it lives in the Keychain.
}

// MARK: - Error types

enum APIError: LocalizedError {
    case backendNotConfigured
    case invalidURL
    case networkError(String)
    case httpError(statusCode: Int, message: String)
    case decodingError(String)
    case unauthorized   // 401 — API key missing or wrong

    var errorDescription: String? {
        switch self {
        case .backendNotConfigured:
            return "Backend URL is not set. Open Settings and enter your server address."
        case .invalidURL:
            return "Invalid URL format. Check your backend address in Settings."
        case .networkError(let msg):
            return "Network error: \(msg)"
        case .httpError(let code, let msg):
            return "Server error \(code): \(msg)"
        case .decodingError(let msg):
            return "Unexpected data format from server: \(msg)"
        case .unauthorized:
            return "Access denied (401). Check your API key in Settings → Security."
        }
    }
}

// Used to extract error messages from FastAPI's default error body: {"detail": "..."}
private struct ServerErrorBody: Decodable {
    let detail: String?
}

// MARK: - APIService

final class APIService {

    // One shared instance used across the whole app
    static let shared = APIService()

    private let session: URLSession

    // Decoder shared by all responses:
    //  - convertFromSnakeCase: JSON "total_value" → Swift "totalValue"
    //  - iso8601: parses date strings like "2025-06-08T14:30:00Z"
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy  = .convertFromSnakeCase
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest  = 15
        config.timeoutIntervalForResource = 30
        session = URLSession(configuration: config)
    }

    private static let defaultBackendURL = "http://127.0.0.1:8000"

    // Reads the URL the user entered in Settings; falls back to localhost so the
    // app works out of the box when running the backend on the same machine.
    private var baseURL: String {
        let saved = (UserDefaults.standard.string(forKey: AppStorageKeys.backendURL) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return saved.isEmpty ? Self.defaultBackendURL : saved
    }

    /// Always true — the app defaults to localhost when no URL has been saved.
    var isConfigured: Bool { true }

    // Reads the API key the user saved in Settings → Security.
    // Loaded from the Keychain on every request so it's always current.
    private var apiKey: String? {
        KeychainService.load(for: .apiKey)
    }

    // MARK: - Public methods

    /// GET request — decodes the JSON response body into type T
    func get<T: Decodable>(_ endpoint: String) async throws -> T {
        let request = try buildRequest(endpoint, method: "GET")
        let data    = try await execute(request)
        return try decode(T.self, from: data)
    }

    /// POST request with optional JSON body — decodes the JSON response into type T
    func post<T: Decodable>(_ endpoint: String, body: [String: Any]? = nil) async throws -> T {
        var request = try buildRequest(endpoint, method: "POST")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let data = try await execute(request)
        return try decode(T.self, from: data)
    }

    /// PUT request with optional JSON body — decodes the JSON response into type T
    func put<T: Decodable>(_ endpoint: String, body: [String: Any]? = nil) async throws -> T {
        var request = try buildRequest(endpoint, method: "PUT")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let data = try await execute(request)
        return try decode(T.self, from: data)
    }

    /// Quick health check — returns true if the backend responds with 200 OK on /status
    func ping() async -> Bool {
        let (online, _) = await pingURL(baseURL)
        return online
    }

    /// Pings an arbitrary URL string and returns (online, latency in ms).
    /// Used by Settings to test a *draft* URL before saving it to UserDefaults.
    /// The URL is normalised (trailing slash stripped, /status appended) before
    /// the request is sent, so the caller doesn't need to worry about formatting.
    func pingURL(_ urlString: String) async -> (online: Bool, latencyMs: Int?) {
        let clean = urlString
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !clean.isEmpty, let url = URL(string: clean + "/status") else {
            return (false, nil)
        }
        let start = Date()
        do {
            let (_, response) = try await session.data(from: url)
            let latency = Int(Date().timeIntervalSince(start) * 1_000)
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            return (ok, ok ? latency : nil)
        } catch {
            return (false, nil)
        }
    }

    // MARK: - Private helpers

    /// Builds a URLRequest and injects the Authorization header if an API key is set.
    private func buildRequest(_ endpoint: String, method: String) throws -> URLRequest {
        guard !baseURL.isEmpty else { throw APIError.backendNotConfigured }
        let path = baseURL + (endpoint.hasPrefix("/") ? endpoint : "/\(endpoint)")
        guard let url = URL(string: path) else { throw APIError.invalidURL }

        var request        = URLRequest(url: url)
        request.httpMethod = method

        // ── Authentication ──────────────────────────────────────────────────
        // If the user has saved an API key, attach it to every request.
        // The server checks this header and returns 401 if it's missing/wrong.
        if let key = apiKey, !key.isEmpty {
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }

        return request
    }

    private func execute(_ request: URLRequest) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError.networkError(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else { return data }

        // ── 401 Unauthorized ─────────────────────────────────────────────────
        // The API key is missing or wrong. Surface a clear error so the user
        // knows to check Settings → Security.
        if http.statusCode == 401 {
            throw APIError.unauthorized
        }

        // ── Other non-2xx errors ─────────────────────────────────────────────
        if !(200...299).contains(http.statusCode) {
            let message = (try? decoder.decode(ServerErrorBody.self, from: data))?.detail
                ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            throw APIError.httpError(statusCode: http.statusCode, message: message)
        }

        return data
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw APIError.decodingError(error.localizedDescription)
        }
    }
}
