import Foundation

public struct HTTPRequest: Sendable, Equatable {
    public var method: String
    public var url: URL
    public var headers: [String: String]
    public var body: Data?

    public init(method: String = "GET", url: URL, headers: [String: String] = [:], body: Data? = nil) {
        self.method = method
        self.url = url
        self.headers = headers
        self.body = body
    }
}

/// A cookie set by a response. `domain` is the cookie's `Domain` attribute, or the request host.
/// An empty `value` means the cookie was deleted (or expired).
public struct HTTPCookieValue: Sendable, Equatable, Codable {
    public var name: String
    public var value: String
    public var domain: String

    public init(name: String, value: String, domain: String) {
        self.name = name
        self.value = value
        self.domain = domain
    }
}

public struct HTTPResponse: Sendable {
    public var statusCode: Int
    public var headers: [String: String]
    public var cookies: [HTTPCookieValue]
    public var body: Data

    public init(statusCode: Int, headers: [String: String] = [:], cookies: [HTTPCookieValue] = [], body: Data = Data()) {
        self.statusCode = statusCode
        self.headers = headers
        self.cookies = cookies
        self.body = body
    }

    /// Case-insensitive header lookup.
    public func header(_ name: String) -> String? {
        headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
    }
}

/// HTTP abstraction injected into the clients so tests run without network.
/// Implementations must **not** follow redirects or manage cookies: callers do both.
public protocol HTTPTransport: Sendable {
    func send(_ request: HTTPRequest) async throws -> HTTPResponse
}

/// Production transport: ephemeral `URLSession`, no cookie storage, no automatic redirects.
public struct URLSessionTransport: HTTPTransport {
    private let session: URLSession

    public init(timeout: TimeInterval = 30) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = timeout
        session = URLSession(configuration: configuration)
    }

    public func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        var urlRequest = URLRequest(url: request.url)
        urlRequest.httpMethod = request.method
        urlRequest.httpBody = request.body
        for (name, value) in request.headers {
            urlRequest.setValue(value, forHTTPHeaderField: name)
        }
        let (data, response) = try await session.data(for: urlRequest, delegate: NoRedirectDelegate.shared)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        var headers: [String: String] = [:]
        for (key, value) in http.allHeaderFields {
            if let key = key as? String, let value = value as? String { headers[key] = value }
        }
        let now = Date.now
        let cookies = HTTPCookie.cookies(withResponseHeaderFields: headers, for: request.url).map { cookie in
            // An expired cookie is a deletion: report it with an empty value.
            let expired = cookie.expiresDate.map { $0 <= now } ?? false
            return HTTPCookieValue(name: cookie.name, value: expired ? "" : cookie.value, domain: cookie.domain)
        }
        return HTTPResponse(statusCode: http.statusCode, headers: headers, cookies: cookies, body: data)
    }
}

private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    static let shared = NoRedirectDelegate()

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        nil
    }
}
