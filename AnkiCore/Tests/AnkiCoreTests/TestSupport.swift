import Foundation
import Testing
@testable import AnkiCore

enum Fixture {
    static func data(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "bin", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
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
