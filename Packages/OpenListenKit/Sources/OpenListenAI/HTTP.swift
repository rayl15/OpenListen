import Foundation

/// The one place providers and connectors touch the network, so tests can swap the session.
public struct HTTPClient: Sendable {
    public var session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    /// A form-encoded POST (OAuth token endpoints), JSON back.
    public func sendForm(_ url: URL, fields: [String: String], timeout: TimeInterval = 60) async throws -> JSONValue {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        request.httpBody = Data(fields.sorted { $0.key < $1.key }.map { key, value in
            "\(key)=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value)"
        }.joined(separator: "&").utf8)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ProviderError.badResponse("not HTTP") }
        guard (200..<300).contains(http.statusCode) else {
            throw ProviderError.http(status: http.statusCode, body: String(decoding: data, as: UTF8.self))
        }
        return try JSONValue.parse(data)
    }

    public func send(_ url: URL, method: String = "POST", headers: [String: String] = [:], json body: JSONValue? = nil, timeout: TimeInterval = 120) async throws -> (JSONValue, HTTPURLResponse) {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = method
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data(body.jsonString.utf8)
        }
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ProviderError.badResponse("not HTTP") }
        guard (200..<300).contains(http.statusCode) else {
            throw ProviderError.http(status: http.statusCode, body: String(decoding: data, as: UTF8.self))
        }
        if data.isEmpty { return (.null, http) }
        do {
            return (try JSONValue.parse(data), http)
        } catch {
            throw ProviderError.badResponse(String(decoding: data.prefix(300), as: UTF8.self))
        }
    }
}
