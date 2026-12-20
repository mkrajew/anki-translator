import Foundation

public struct AnkiWebCredentials: Sendable, Equatable {
    public var username: String
    public var password: String

    public init(username: String, password: String) {
        self.username = username
        self.password = password
    }
}

public struct AnkiDeck: Sendable, Hashable, Identifiable {
    public var id: Int64
    public var name: String

    public init(id: Int64, name: String) {
        self.id = id
        self.name = name
    }
}

public struct AnkiNotetype: Sendable, Hashable, Identifiable {
    public var id: Int64
    public var name: String

    public init(id: Int64, name: String) {
        self.id = id
        self.name = name
    }
}

/// `get-info-for-adding`: decks, note types, and the last used deck/note type with its fields.
public struct AddingInfo: Sendable, Equatable {
    public var notetypes: [AnkiNotetype]
    public var decks: [AnkiDeck]
    public var currentDeckID: Int64?
    public var currentNotetypeID: Int64?
    public var currentFields: [String]

    public init(
        notetypes: [AnkiNotetype],
        decks: [AnkiDeck],
        currentDeckID: Int64? = nil,
        currentNotetypeID: Int64? = nil,
        currentFields: [String] = []
    ) {
        self.notetypes = notetypes
        self.decks = decks
        self.currentDeckID = currentDeckID
        self.currentNotetypeID = currentNotetypeID
        self.currentFields = currentFields
    }
}

/// One `search` result. `joinedFields`: fields separated by `" / "`, HTML stripped (preview only).
public struct SearchHit: Sendable, Equatable, Identifiable {
    public var id: Int64
    public var joinedFields: String

    public init(id: Int64, joinedFields: String) {
        self.id = id
        self.joinedFields = joinedFields
    }

    /// Best-effort split into fields (wrong if a field itself contains `" / "`).
    public var fields: [String] {
        joinedFields.components(separatedBy: " / ")
    }
}

/// `get-note-info`: raw field values (may contain HTML) and space-separated tags.
public struct NoteInfo: Sendable, Equatable {
    public var fieldNames: [String]
    public var values: [String]
    public var tags: String
}

/// A note to add. `fields` are plain text in note type field order; HTML is escaped on send.
public struct NewNote: Sendable, Equatable {
    public var notetypeID: Int64
    public var deckID: Int64
    public var fields: [String]
    public var tags: [String]

    public init(notetypeID: Int64, deckID: Int64, fields: [String], tags: [String] = []) {
        self.notetypeID = notetypeID
        self.deckID = deckID
        self.fields = fields
        self.tags = tags
    }
}

public enum AnkiWebError: Error, Equatable, Sendable {
    case invalidCredentials
    case loginFailed(status: UInt64)
    case missingSessionCookie
    case sessionExpired
    /// HTTP 429: AnkiWeb throttles bursts (~17 searches/min in a live test).
    case rateLimited
    case http(status: Int, path: String)
    case searchFailed(String)
    case noteNotFound(Int64)
    case emptyNote
    /// Empty or whitespace-only deck name.
    case invalidDeckName
    /// `create-deck` answered, but the deck is not in the list afterwards.
    case deckNotCreated(String)
    case malformedResponse(String)
}

/// Session cookies per host; persist it (Keychain) to skip logging in on every launch.
public struct AnkiWebSession: Sendable, Equatable, Codable {
    /// Cookie domain (lowercased, no leading dot) → cookie name → value.
    var cookies: [String: [String: String]] = [:]

    public init() {}

    mutating func store(_ newCookies: [HTTPCookieValue], from url: URL) {
        for cookie in newCookies {
            var domain = cookie.domain.isEmpty ? (url.host() ?? "") : cookie.domain
            domain = domain.lowercased()
            if domain.hasPrefix(".") { domain.removeFirst() }
            if cookie.value.isEmpty {
                cookies[domain]?[cookie.name] = nil
            } else {
                cookies[domain, default: [:]][cookie.name] = cookie.value
            }
        }
    }

    func cookies(for url: URL) -> [String: String] {
        guard let host = url.host()?.lowercased() else { return [:] }
        var result: [String: String] = [:]
        for (domain, values) in cookies where host == domain || host.hasSuffix("." + domain) {
            result.merge(values) { current, _ in current }
        }
        return result
    }

    func cookieHeader(for url: URL) -> String? {
        let values = cookies(for: url)
        guard !values.isEmpty else { return nil }
        return values.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
    }

    func hasCookie(named name: String, for url: URL) -> Bool {
        cookies(for: url)[name] != nil
    }
}
