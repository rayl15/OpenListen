import Foundation
import Testing
import OpenListenAI
@testable import OpenListenConnectors

@Suite struct GoogleOAuthTests {
    let config = GoogleOAuthConfig(clientID: "1234-abcdef.apps.googleusercontent.com")

    @Test func redirectIsTheReversedClientID() {
        #expect(config.isValid)
        #expect(config.redirectScheme == "com.googleusercontent.apps.1234-abcdef")
        #expect(config.redirectURI == "com.googleusercontent.apps.1234-abcdef:/oauth2redirect")
        #expect(!GoogleOAuthConfig(clientID: "nonsense").isValid)
    }

    @Test func authorizationURLUsesPKCE() throws {
        let verifier = GoogleOAuth.makeVerifier()
        #expect(verifier.count >= 43)
        let url = GoogleOAuth.authorizationURL(config, verifier: verifier, state: "s1")
        let items = Dictionary(uniqueKeysWithValues: (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(items["code_challenge_method"] == "S256")
        #expect(items["code_challenge"] == GoogleOAuth.challenge(for: verifier))
        #expect(items["scope"]?.contains("gmail.compose") == true)
        #expect(items["redirect_uri"] == config.redirectURI)
        // RFC 7636 appendix B example.
        #expect(GoogleOAuth.challenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk") == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    @Test func checksTheStateOnTheWayBack() throws {
        let ok = URL(string: "com.googleusercontent.apps.1234-abcdef:/oauth2redirect?state=s1&code=4/xyz")!
        #expect(try GoogleOAuth.code(from: ok, state: "s1") == "4/xyz")
        #expect(throws: ProviderError.self) { try GoogleOAuth.code(from: ok, state: "other") }
        let denied = URL(string: "com.googleusercontent.apps.1234-abcdef:/oauth2redirect?error=access_denied&state=s1")!
        #expect(throws: ProviderError.self) { try GoogleOAuth.code(from: denied, state: "s1") }
    }

    @Test func exchangesTheCodeAndRefreshesWhenDue() async throws {
        let session = MockURLProtocol.session { request in
            let form = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
            #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/x-www-form-urlencoded")
            if form.contains("grant_type=authorization_code") {
                #expect(form.contains("code_verifier=v1"))
                #expect(form.contains("redirect_uri=com.googleusercontent.apps.1234-abcdef%3A%2Foauth2redirect"))
                return (200, [:], json(["access_token": "a1", "refresh_token": "r1", "expires_in": 3600]))
            }
            #expect(form.contains("grant_type=refresh_token"))
            #expect(form.contains("refresh_token=r1"))
            return (200, [:], json(["access_token": "a2", "expires_in": 3600]))
        }
        let http = HTTPClient(session: session)
        var tokens = try await GoogleOAuth.exchange(code: "c", verifier: "v1", config: config, http: http)
        #expect(tokens.accessToken == "a1")
        #expect(tokens.refreshToken == "r1")

        let box = TokenBox()
        tokens.expiresAt = .now.addingTimeInterval(10) // about to expire
        tokens.email = "me@example.com"
        box.tokens = tokens
        let account = GoogleAccount(config: config, http: http, load: { box.tokens }, save: { box.tokens = $0 })
        #expect(try await account.accessToken() == "a2")
        #expect(box.tokens?.refreshToken == "r1") // Google doesn't resend it; keep the old one
        #expect(box.tokens?.email == "me@example.com")
        #expect(try await account.accessToken() == "a2") // fresh now, no second refresh
    }

    @Test func aRevokedGrantSignsOut() async throws {
        let session = MockURLProtocol.session { _ in (400, [:], json(["error": "invalid_grant"])) }
        let box = TokenBox()
        box.tokens = GoogleTokens(accessToken: "old", refreshToken: "r", expiresAt: .distantPast)
        let account = GoogleAccount(config: config, http: HTTPClient(session: session), load: { box.tokens }, save: { box.tokens = $0 })
        await #expect(throws: ProviderError.self) { try await account.accessToken() }
        #expect(box.tokens == nil)
    }
}

@Suite struct GmailTrimmingTests {
    @Test func dropsTheQuotedThread() {
        let body = "Sounds good, Friday works.\n\nOn Tue, Dec 22, 2026 at 9:00 AM Priya <p@example.com> wrote:\n> Lunch Friday?\n> P"
        #expect(GmailConnector.withoutQuotes(body) == "Sounds good, Friday works.")
    }

    @Test func cutsLongBodiesForSmallModels() {
        let message = GmailConnector.Message(id: "m", threadID: "t", from: "a", to: "b", subject: "s", date: "d",
                                             messageID: "", references: "", snippet: "", body: String(repeating: "x", count: 5_000))
        let text = message.text(limit: 1_000)
        #expect(text.hasSuffix("[…cut]"))
        #expect(text.count < 1_200)
    }
}

final class TokenBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value: GoogleTokens?
    var tokens: GoogleTokens? {
        get { lock.withLock { value } }
        set { lock.withLock { value = newValue } }
    }
}

@Suite struct GmailQueryTests {
    @Test func dropsPlaceholderSenders() {
        #expect(GmailConnector.cleanQuery("from:user newer_than:1d") == "newer_than:1d")
        #expect(GmailConnector.cleanQuery("from:me") == "in:inbox")
        #expect(GmailConnector.cleanQuery("") == "in:inbox")
        #expect(GmailConnector.cleanQuery("from:<their name>") == "in:inbox")
        #expect(GmailConnector.cleanQuery("my last email") == "in:inbox")
        #expect(GmailConnector.cleanQuery("latest email from:sam") == "from:sam")
        #expect(GmailConnector.cleanQuery("invoice") == "invoice")
        #expect(GmailConnector.cleanQuery("from:priya subject:lunch") == "from:priya subject:lunch")
    }
}
