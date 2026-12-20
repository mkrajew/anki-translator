import Foundation

/// Client for the unofficial AnkiWeb `/svc/*` API (protobuf over HTTP POST).
/// Protocol: `docs/PROJECT.md` §4.2, verified behaviour: `docs/ANKIWEB.md`.
/// Ported from `tools/ankiweb/anki.py` (MIT).
public actor AnkiWebClient {
    enum Host {
        case web, user

        var baseURL: URL {
            switch self {
            case .web: URL(string: "https://ankiweb.net")!
            case .user: URL(string: "https://ankiuser.net")!
            }
        }
    }

    static let sessionCookie = "ankiweb"
    // The browser User-Agent the protocol was verified with in phase 1 (`anki.py`).
    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/148.0.0.0 Safari/537.36"
    private static let maxRedirects = 5

    private let transport: any HTTPTransport
    private var credentials: AnkiWebCredentials
    private var currentSession: AnkiWebSession
    private let onSessionChange: (@Sendable (AnkiWebSession) -> Void)?
    private var loginTask: Task<Void, any Error>?
    /// Bumped on credential changes; a login started with older credentials is discarded.
    private var credentialsGeneration = 0

    /// - Parameters:
    ///   - session: A previously persisted session; with cookies for both hosts no login request is made.
    ///   - onSessionChange: Called with the new cookies after every login and every cookie change
    ///     (the caller persists them; this module knows nothing about the Keychain).
    public init(
        credentials: AnkiWebCredentials,
        session: AnkiWebSession = AnkiWebSession(),
        transport: any HTTPTransport = URLSessionTransport(),
        onSessionChange: (@Sendable (AnkiWebSession) -> Void)? = nil
    ) {
        self.credentials = credentials
        self.currentSession = session
        self.transport = transport
        self.onSessionChange = onSessionChange
    }

    /// Current cookies; persist after calls to reuse the session across launches.
    public var session: AnkiWebSession { currentSession }

    /// Both hosts have a session cookie (it may still be expired server-side).
    public var hasSession: Bool {
        currentSession.hasCookie(named: Self.sessionCookie, for: Host.web.baseURL)
            && currentSession.hasCookie(named: Self.sessionCookie, for: Host.user.baseURL)
    }

    public func updateCredentials(_ credentials: AnkiWebCredentials) {
        self.credentials = credentials
        credentialsGeneration += 1
        currentSession = AnkiWebSession()
        loginTask?.cancel()
        loginTask = nil
    }

    // MARK: - Login

    /// Two-step login; concurrent callers share one attempt.
    public func login() async throws {
        if let loginTask {
            return try await loginTask.value
        }
        let task = Task { try await performLogin() }
        loginTask = task
        defer { loginTask = nil }
        try await task.value
    }

    private func performLogin() async throws {
        let generation = credentialsGeneration
        let credentials = self.credentials
        var newSession = AnkiWebSession()

        // Step 1: ankiweb.net → {1: status, 2: token}, sets the ankiweb.net cookie.
        var body = ProtoWriter()
        body.string(1, credentials.username)
        body.string(2, credentials.password)
        let loginPath = "/svc/account/login"
        let loginURL = Host.web.baseURL.appending(path: loginPath)
        let response = try await transport.send(HTTPRequest(
            method: "POST",
            url: loginURL,
            headers: Self.headers(host: .web, referer: "/account/login", session: newSession, url: loginURL),
            body: body.data
        ))
        newSession.store(response.cookies, from: loginURL)
        guard response.statusCode == 200 else {
            throw AnkiWebError.http(status: response.statusCode, path: loginPath)
        }
        let message = try Self.decode(response.body, path: loginPath)
        switch message.varint(1) ?? 0 {
        case 1: break
        case 2, 3: throw AnkiWebError.invalidCredentials
        case let status: throw AnkiWebError.loginFailed(status: status)
        }
        guard let token = message.string(2), !token.isEmpty else {
            throw AnkiWebError.malformedResponse("login: missing token")
        }

        // Step 2: redeem the token on ankiuser.net (following redirects manually to keep every Set-Cookie).
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        let encodedToken = token.addingPercentEncoding(withAllowedCharacters: allowed) ?? token
        guard var url = URL(string: "https://ankiuser.net/account/ankiuser-login?t=\(encodedToken)") else {
            throw AnkiWebError.malformedResponse("login: invalid token")
        }
        var redirects = 0
        while true {
            let response = try await transport.send(HTTPRequest(
                url: url,
                headers: Self.headers(host: .user, referer: nil, session: newSession, url: url)
            ))
            newSession.store(response.cookies, from: url)
            if (300..<400).contains(response.statusCode),
               let location = response.header("Location"),
               let next = URL(string: location, relativeTo: url)?.absoluteURL,
               redirects < Self.maxRedirects {
                redirects += 1
                url = next
                continue
            }
            guard (200..<400).contains(response.statusCode) else {
                throw AnkiWebError.http(status: response.statusCode, path: "/account/ankiuser-login")
            }
            break
        }

        guard newSession.hasCookie(named: Self.sessionCookie, for: Host.web.baseURL),
              newSession.hasCookie(named: Self.sessionCookie, for: Host.user.baseURL) else {
            throw AnkiWebError.missingSessionCookie
        }
        guard generation == credentialsGeneration else { throw CancellationError() }
        currentSession = newSession
        onSessionChange?(newSession)
    }

    // MARK: - Endpoints

    public func getInfoForAdding() async throws -> AddingInfo {
        let path = "/svc/editor/get-info-for-adding"
        let message = try Self.decode(try await call(.user, path), path: path)
        return try Self.parsing(path) { AddingInfo(
            notetypes: try message.messages(1).map { AnkiNotetype(id: $0.int64(1) ?? 0, name: $0.string(2) ?? "") },
            decks: try message.messages(2).map { AnkiDeck(id: $0.int64(1) ?? 0, name: $0.string(2) ?? "") },
            currentDeckID: message.int64(3),
            currentNotetypeID: message.int64(4),
            currentFields: try Self.fieldNames(message.messages(5))
        ) }
    }

    /// Field names of a note type, in order.
    public func notetypeFields(notetypeID: Int64) async throws -> [String] {
        let path = "/svc/editor/get-notetype-fields"
        var body = ProtoWriter()
        body.int64(1, notetypeID)
        let message = try Self.decode(try await call(.user, path, body: body.data), path: path)
        return try Self.parsing(path) { try Self.fieldNames(message.messages(1)) }
    }

    /// Adds a note (`add-or-update` in add mode). The response is empty: no note ID (`docs/ANKIWEB.md` W11).
    public func addNote(_ note: NewNote) async throws {
        guard note.fields.contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            throw AnkiWebError.emptyNote
        }
        var body = ProtoWriter()
        for field in note.fields {
            body.string(1, AnkiFieldText.fieldHTML(fromPlainText: field))
        }
        let tags = note.tags.filter { !$0.isEmpty }.joined(separator: " ")
        if !tags.isEmpty {
            body.string(2, tags)
        }
        var target = ProtoWriter()
        target.int64(1, note.notetypeID)
        target.int64(2, note.deckID)
        body.message(3, target)
        _ = try await call(.user, "/svc/editor/add-or-update", body: body.data)
    }

    /// Creates a deck (`create-deck` on ankiweb.net; `::` nests it). The response is empty, so the new deck's ID
    /// comes from the deck list afterwards. An existing name returns that deck.
    public func createDeck(name: String) async throws -> AnkiDeck {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw AnkiWebError.invalidDeckName }
        var body = ProtoWriter()
        body.string(1, name)
        _ = try await call(.web, "/svc/decks/create-deck", body: body.data)
        let decks = try await getInfoForAdding().decks
        guard let deck = decks.first(where: { $0.name == name }) ?? decks.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
            throw AnkiWebError.deckNotCreated(name)
        }
        return deck
    }

    /// Anki search syntax query. Returns at most 100 notes (`docs/ANKIWEB.md` W1).
    public func search(_ query: String) async throws -> [SearchHit] {
        let path = "/svc/search/search"
        var body = ProtoWriter()
        body.string(1, query)
        let message = try Self.decode(try await call(.web, path, body: body.data), path: path)
        if let error = message.string(2), !error.isEmpty {
            throw AnkiWebError.searchFailed(error)
        }
        return try Self.parsing(path) {
            try message.messages(1).map { SearchHit(id: $0.int64(1) ?? 0, joinedFields: $0.string(2) ?? "") }
        }
    }

    public func noteInfo(noteID: Int64) async throws -> NoteInfo {
        let path = "/svc/editor/get-note-info"
        var body = ProtoWriter()
        body.int64(1, noteID)
        let message = try Self.decode(try await call(.user, path, body: body.data), path: path)
        let names = try Self.parsing(path) { try Self.fieldNames(message.messages(2)) }
        guard !names.isEmpty else { throw AnkiWebError.noteNotFound(noteID) }
        return NoteInfo(fieldNames: names, values: message.strings(1), tags: message.string(3) ?? "")
    }

    /// Searches `deck` for notes whose `fields` match `text` after normalization (`DuplicateDetector`).
    public func findDuplicates(of text: String, deck: String, fields: [String]) async throws -> [SearchHit] {
        guard let query = DuplicateDetector.searchQuery(for: text, deck: deck, fields: fields) else { return [] }
        return DuplicateDetector.duplicates(of: text, in: try await search(query))
    }

    // MARK: - Transport

    /// POST with session cookies; logs in when needed and retries once after 403.
    private func call(_ host: Host, _ path: String, body: Data = Data()) async throws -> Data {
        if !hasSession {
            try await login()
        }
        var response = try await post(host, path, body: body)
        if response.statusCode == 403 {
            try await login()
            response = try await post(host, path, body: body)
            if response.statusCode == 403 { throw AnkiWebError.sessionExpired }
        }
        if response.statusCode == 429 { throw AnkiWebError.rateLimited }
        guard response.statusCode == 200 else {
            throw AnkiWebError.http(status: response.statusCode, path: path)
        }
        return response.body
    }

    private func post(_ host: Host, _ path: String, body: Data) async throws -> HTTPResponse {
        let url = host.baseURL.appending(path: path)
        let response = try await transport.send(HTTPRequest(
            method: "POST",
            url: url,
            headers: Self.headers(host: host, referer: "/", session: currentSession, url: url),
            body: body
        ))
        let before = currentSession
        currentSession.store(response.cookies, from: url)
        if currentSession != before {
            onSessionChange?(currentSession)
        }
        return response
    }

    private static func headers(host: Host, referer: String?, session: AnkiWebSession, url: URL) -> [String: String] {
        var headers = ["User-Agent": userAgent]
        if let referer {
            let origin = host.baseURL.absoluteString
            headers["Content-Type"] = "application/octet-stream"
            headers["Origin"] = origin
            headers["Referer"] = origin + referer
        }
        if let cookie = session.cookieHeader(for: url) {
            headers["Cookie"] = cookie
        }
        return headers
    }

    private static func decode(_ data: Data, path: String) throws -> ProtoMessage {
        try parsing(path) { try ProtoMessage(decoding: data) }
    }

    /// Maps wire-format errors (also from nested messages) to `AnkiWebError.malformedResponse`.
    private static func parsing<T>(_ path: String, _ parse: () throws -> T) throws -> T {
        do {
            return try parse()
        } catch let error as ProtoWireError {
            throw AnkiWebError.malformedResponse("\(path): \(error)")
        }
    }

    /// Each entry is a field message; its name is field 2.
    private static func fieldNames(_ entries: [ProtoMessage]) -> [String] {
        entries.map { $0.string(2) ?? "" }
    }
}
