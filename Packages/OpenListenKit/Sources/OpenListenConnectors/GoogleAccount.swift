import CryptoKit
import Foundation
import OpenListenAI

/// A Google OAuth client for an installed app: authorization code + PKCE, no client secret.
/// Create an **iOS** OAuth client in Google Cloud Console (APIs & Services → Credentials) with the app's
/// bundle id, and enable the Gmail API. The redirect is the reversed client id, which needs no
/// Info.plist entry when sign-in goes through ASWebAuthenticationSession.
public struct GoogleOAuthConfig: Sendable, Hashable {
    public var clientID: String
    public var scopes: [String]

    public static let gmailScopes = [
        "https://www.googleapis.com/auth/gmail.readonly",
        "https://www.googleapis.com/auth/gmail.compose",
    ]

    public init(clientID: String, scopes: [String] = GoogleOAuthConfig.gmailScopes) {
        self.clientID = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        self.scopes = scopes
    }

    /// `123-abc.apps.googleusercontent.com` → `com.googleusercontent.apps.123-abc`.
    public var redirectScheme: String {
        clientID.split(separator: ".").reversed().joined(separator: ".")
    }

    public var redirectURI: String { "\(redirectScheme):/oauth2redirect" }

    public var isValid: Bool { clientID.hasSuffix(".apps.googleusercontent.com") && clientID.count > 30 }
}

public struct GoogleTokens: Sendable, Codable, Hashable {
    public var accessToken: String
    public var refreshToken: String?
    public var expiresAt: Date
    public var email: String?

    public init(accessToken: String, refreshToken: String?, expiresAt: Date, email: String? = nil) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.email = email
    }
}

public enum GoogleOAuth {
    static let authorizeURL = URL(string: "https://accounts.google.com/o/oauth2/v2/auth")!
    static let tokenURL = URL(string: "https://oauth2.googleapis.com/token")!

    /// A PKCE code verifier: 64 random bytes, base64url.
    public static func makeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 48)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64URL(Data(bytes))
    }

    public static func challenge(for verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    public static func authorizationURL(_ config: GoogleOAuthConfig, verifier: String, state: String) -> URL {
        var components = URLComponents(url: authorizeURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            .init(name: "client_id", value: config.clientID),
            .init(name: "redirect_uri", value: config.redirectURI),
            .init(name: "response_type", value: "code"),
            .init(name: "scope", value: config.scopes.joined(separator: " ")),
            .init(name: "code_challenge", value: challenge(for: verifier)),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "state", value: state),
            .init(name: "access_type", value: "offline"),
            .init(name: "prompt", value: "consent"),
        ]
        return components.url!
    }

    /// The code from the redirect, after checking the state matches. Throws Google's error if it sent one.
    public static func code(from callback: URL, state: String) throws -> String {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        if let error = value("error") { throw ProviderError.notAllowed("Google sign-in: \(error)") }
        guard value("state") == state else { throw ProviderError.notAllowed("Google sign-in answered for a different request.") }
        guard let code = value("code"), !code.isEmpty else { throw ProviderError.badResponse("no code in Google's answer") }
        return code
    }

    public static func exchange(code: String, verifier: String, config: GoogleOAuthConfig, http: HTTPClient = HTTPClient()) async throws -> GoogleTokens {
        let json = try await http.sendForm(tokenURL, fields: [
            "client_id": config.clientID,
            "code": code,
            "code_verifier": verifier,
            "grant_type": "authorization_code",
            "redirect_uri": config.redirectURI,
        ])
        return try tokens(from: json, keepingRefresh: nil)
    }

    public static func refresh(_ refreshToken: String, config: GoogleOAuthConfig, http: HTTPClient = HTTPClient()) async throws -> GoogleTokens {
        let json = try await http.sendForm(tokenURL, fields: [
            "client_id": config.clientID,
            "refresh_token": refreshToken,
            "grant_type": "refresh_token",
        ])
        return try tokens(from: json, keepingRefresh: refreshToken)
    }

    static func tokens(from json: JSONValue, keepingRefresh refresh: String?) throws -> GoogleTokens {
        guard let access = json["access_token"]?.string else { throw ProviderError.badResponse("no access token from Google") }
        let lifetime = Double(json["expires_in"]?.int ?? 3600)
        return GoogleTokens(accessToken: access, refreshToken: json["refresh_token"]?.string ?? refresh,
                            expiresAt: Date.now.addingTimeInterval(lifetime))
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// A signed-in Google account as an `AccessTokenProvider`: hands out the access token and refreshes it
/// shortly before it expires. Storage is the app's (the Keychain), passed in as closures.
public actor GoogleAccount: AccessTokenProvider {
    public let config: GoogleOAuthConfig
    private let load: @Sendable () -> GoogleTokens?
    private let save: @Sendable (GoogleTokens?) -> Void
    private let http: HTTPClient
    private var refreshing: Task<GoogleTokens, Error>?

    public init(config: GoogleOAuthConfig, http: HTTPClient = HTTPClient(),
                load: @escaping @Sendable () -> GoogleTokens?, save: @escaping @Sendable (GoogleTokens?) -> Void) {
        self.config = config
        self.http = http
        self.load = load
        self.save = save
    }

    public var email: String? { load()?.email }
    public var isSignedIn: Bool { load() != nil }

    public func signedIn(_ tokens: GoogleTokens) {
        save(tokens)
    }

    public func signOut() {
        save(nil)
    }

    public func accessToken() async throws -> String {
        guard let tokens = load() else { throw ProviderError.notAllowed("Gmail isn't connected. Sign in with Google in Settings → Assistant.") }
        if tokens.expiresAt.timeIntervalSinceNow > 60 { return tokens.accessToken }
        guard let refreshToken = tokens.refreshToken else {
            throw ProviderError.notAllowed("Google sign-in expired. Sign in again in Settings → Assistant.")
        }
        if let refreshing { return try await refreshing.value.accessToken }
        let config = config, http = http
        let task = Task { try await GoogleOAuth.refresh(refreshToken, config: config, http: http) }
        refreshing = task
        defer { refreshing = nil }
        do {
            var fresh = try await task.value
            fresh.email = tokens.email
            save(fresh)
            return fresh.accessToken
        } catch ProviderError.http(let status, let body) where status == 400 && body.contains("invalid_grant") {
            // Revoked, or a Testing-mode consent that lapsed after 7 days.
            save(nil)
            throw ProviderError.notAllowed("Google sign-in expired. Sign in again in Settings → Assistant.")
        }
    }
}
