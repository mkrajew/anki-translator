import Foundation
import Synchronization
import Testing
@testable import AnkiCore

enum Fixture {
    static func data(_ name: String, extension ext: String = "bin") throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    /// A recorded event stream, as `URLSession` delivers it (no blank lines).
    static func sseLines(_ name: String) throws -> [String] {
        String(decoding: try data(name, extension: "sse"), as: UTF8.self).split(separator: "\n").map(String.init)
    }
}

/// Records requests and answers them with a handler; no network.
actor FakeTransport: HTTPTransport {
    typealias Handler = @Sendable (HTTPRequest, _ index: Int) throws -> HTTPResponse

    private let handler: Handler
    private(set) var requests: [HTTPRequest] = []

    init(handler: @escaping Handler) {
        self.handler = handler
    }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        requests.append(request)
        return try handler(request, requests.count - 1)
    }

    func paths() -> [String] {
        requests.map { "\($0.url.host() ?? "")\($0.url.path())" }
    }
}

extension HTTPResponse {
    static func ok(_ body: Data = Data(), cookies: [HTTPCookieValue] = []) -> HTTPResponse {
        HTTPResponse(statusCode: 200, cookies: cookies, body: body)
    }
}

/// Builds protobuf bytes in tests.
func proto(_ build: (inout ProtoWriter) -> Void) -> Data {
    var writer = ProtoWriter()
    build(&writer)
    return writer.data
}

/// A fake AnkiWeb that handles login and delegates `/svc/*` calls.
struct FakeAnkiWeb {
    static let loginToken = "tok+en/1"

    static func loginResponse(status: UInt64 = 1) -> Data {
        proto {
            $0.varint(1, status)
            if status == 1 { $0.string(2, loginToken) }
        }
    }

    /// Handles both login steps (with a redirect on step 2); everything else goes to `svc`.
    static func handler(
        svc: @escaping @Sendable (HTTPRequest) throws -> HTTPResponse
    ) -> FakeTransport.Handler {
        { request, _ in
            switch (request.url.host(), request.url.path()) {
            case ("ankiweb.net", "/svc/account/login"):
                return .ok(loginResponse(), cookies: [HTTPCookieValue(name: "ankiweb", value: "web-jwt", domain: "ankiweb.net")])
            case ("ankiuser.net", "/account/ankiuser-login"):
                return HTTPResponse(
                    statusCode: 302,
                    headers: ["Location": "/decks"],
                    cookies: [HTTPCookieValue(name: "ankiweb", value: "user-jwt", domain: ".ankiuser.net")]
                )
            case ("ankiuser.net", "/decks"):
                return .ok()
            default:
                return try svc(request)
            }
        }
    }
}

/// Collects `onSessionChange` notifications.
final class SessionRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [AnkiWebSession] = []

    var sessions: [AnkiWebSession] { lock.withLock { recorded } }
    func record(_ session: AnkiWebSession) { lock.withLock { recorded.append(session) } }
}

extension AnkiWebSession {
    /// A session with an `ankiweb` cookie on both hosts.
    static func fake(web: String, user: String) -> AnkiWebSession {
        var session = AnkiWebSession()
        session.store([HTTPCookieValue(name: "ankiweb", value: web, domain: "ankiweb.net"),
                       HTTPCookieValue(name: "ankiweb", value: user, domain: "ankiuser.net")],
                      from: URL(string: "https://ankiweb.net")!)
        return session
    }
}

/// Builds Responses API server-sent events (shape as recorded from the API) for stream tests.
enum SSE {
    static func event(_ type: String, _ fields: [String: Any] = [:]) -> [String] {
        var object = fields
        object["type"] = type
        let data = try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        return ["event: \(type)", "data: \(String(decoding: data, as: UTF8.self))", ""]
    }

    static func delta(_ text: String) -> [String] {
        event("response.output_text.delta", ["delta": text, "item_id": "msg_x", "output_index": 0, "content_index": 0])
    }

    static func completed(_ text: String, status: String = "completed") -> [String] {
        event("response.completed", ["response": [
            "id": "resp_x", "status": status,
            "output": [["type": "message", "content": [["type": "output_text", "text": text]]]],
        ]])
    }

    /// created → deltas of `size` characters → done → completed.
    static func stream(_ json: String, chunk size: Int = 6) -> [String] {
        var lines = event("response.created", ["response": ["id": "resp_x", "status": "in_progress"]])
        var rest = Substring(json)
        while !rest.isEmpty {
            lines += delta(String(rest.prefix(size)))
            rest = rest.dropFirst(size)
        }
        lines += event("response.output_text.done", ["text": json])
        lines += completed(json)
        return lines
    }

    static func body(_ lines: [String]) -> Data {
        Data(lines.joined(separator: "\n").utf8)
    }
}

/// Streams `lines`, then fails (connection lost mid-stream).
struct DroppingTransport: HTTPTransport {
    var lines: [String]
    var error: URLError

    func send(_ request: HTTPRequest) async throws -> HTTPResponse { throw error }

    func stream(_ request: HTTPRequest) async throws -> HTTPStreamResponse {
        let lines = lines, error = error
        return HTTPStreamResponse(statusCode: 200, lines: AsyncThrowingStream { continuation in
            for line in lines { continuation.yield(line) }
            continuation.finish(throwing: error)
        })
    }
}

/// Streams `lines`, then stays open until the reader goes away; records that the line stream was terminated.
final class HangingTransport: HTTPTransport, Sendable {
    let lines: [String]
    private let terminated = Mutex(false)

    init(lines: [String]) {
        self.lines = lines
    }

    var wasTerminated: Bool { terminated.withLock { $0 } }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse { throw URLError(.unsupportedURL) }

    func stream(_ request: HTTPRequest) async throws -> HTTPStreamResponse {
        let lines = lines
        return HTTPStreamResponse(statusCode: 200, lines: AsyncThrowingStream { continuation in
            for line in lines { continuation.yield(line) }
            continuation.onTermination = { _ in self.terminated.withLock { $0 = true } }
        })
    }
}
