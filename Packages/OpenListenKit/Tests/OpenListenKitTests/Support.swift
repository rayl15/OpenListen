import Foundation
import OpenListenAI
import OpenListenAgent

/// A model that answers from a script and records what it was asked.
final class ScriptedProvider: LanguageModelProvider, @unchecked Sendable {
    let id = "scripted"
    let displayName = "Scripted"
    let locality: ModelLocality
    let supportsNativeTools: Bool
    let contextTokens: Int
    private let lock = NSLock()
    private var replies: [ChatMessage]
    private(set) var requests: [ChatRequest] = []

    init(_ replies: [ChatMessage], locality: ModelLocality = .onDevice, nativeTools: Bool = true, contextTokens: Int = 32_000) {
        self.replies = replies
        self.locality = locality
        self.supportsNativeTools = nativeTools
        self.contextTokens = contextTokens
    }

    func respond(to request: ChatRequest) async throws -> ChatResponse {
        lock.withLock {
            requests.append(request)
            return ChatResponse(message: replies.isEmpty ? .assistant("(script ended)") : replies.removeFirst())
        }
    }
}

/// Answers every confirmation the same way and remembers what it was shown.
final class RecordingConfirmations: ConfirmationHandler, @unchecked Sendable {
    let decision: ConfirmationDecision
    private let lock = NSLock()
    private(set) var shown: [ActionPreview] = []

    init(_ decision: ConfirmationDecision) {
        self.decision = decision
    }

    func confirm(_ preview: ActionPreview) async -> ConfirmationDecision {
        lock.withLock { shown.append(preview) }
        return decision
    }
}

/// Fakes the network for one URLSession. Each test gets its own session and handler.
final class MockURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) throws -> (Int, [String: String], Data)
    nonisolated(unsafe) static var handlers: [String: Handler] = [:]
    static let lock = NSLock()

    static func session(_ handler: @escaping Handler) -> URLSession {
        let token = UUID().uuidString
        lock.withLock { handlers[token] = handler }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        configuration.httpAdditionalHeaders = ["X-Mock": token]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let token = request.value(forHTTPHeaderField: "X-Mock") ?? ""
        guard let handler = Self.lock.withLock({ Self.handlers[token] }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        var request = request
        if request.httpBody == nil, let stream = request.httpBodyStream {
            stream.open()
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                data.append(buffer, count: count)
            }
            stream.close()
            request.httpBody = data
        }
        do {
            let (status, headers, body) = try handler(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

func json(_ value: JSONValue) -> Data { Data(value.jsonString.utf8) }

func body(of request: URLRequest) -> JSONValue {
    (try? JSONValue.parse(request.httpBody ?? Data())) ?? .null
}
