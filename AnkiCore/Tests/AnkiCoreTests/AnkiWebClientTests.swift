import Foundation
import Testing
@testable import AnkiCore

struct AnkiWebClientTests {
    let credentials = AnkiWebCredentials(username: "user@example.com", password: "secret")

    @Test func loginUsesTwoHostsAndSeparateCookies() async throws {
        let transport = FakeTransport(handler: FakeAnkiWeb.handler { _ in .ok() })
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        try await client.login()

        let requests = await transport.requests
        #expect(await transport.paths() == ["ankiweb.net/svc/account/login", "ankiuser.net/account/ankiuser-login", "ankiuser.net/decks"])

        let login = try ProtoMessage(decoding: try #require(requests[0].body))
        #expect(login.string(1) == "user@example.com")
        #expect(login.string(2) == "secret")
        #expect(requests[0].method == "POST")
        #expect(requests[0].headers["Content-Type"] == "application/octet-stream")
        #expect(requests[0].headers["Cookie"] == nil)

        #expect(requests[1].url.query() == "t=tok%2Ben%2F1")
        #expect(requests[1].headers["Cookie"] == nil)
        #expect(requests[2].headers["Cookie"] == "ankiweb=user-jwt")

        #expect(await client.hasSession)
        let session = await client.session
        #expect(session.cookieHeader(for: URL(string: "https://ankiweb.net/svc/search/search")!) == "ankiweb=web-jwt")
        #expect(session.cookieHeader(for: URL(string: "https://ankiuser.net/svc/editor/x")!) == "ankiweb=user-jwt")
    }

    @Test(arguments: [UInt64(2), 3])
    func invalidCredentials(status: UInt64) async {
        let transport = FakeTransport { _, _ in .ok(FakeAnkiWeb.loginResponse(status: status)) }
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        await #expect(throws: AnkiWebError.invalidCredentials) { try await client.login() }
        #expect(await !client.hasSession)
    }

    @Test func loginWithoutUserCookieFails() async {
        let transport = FakeTransport { request, _ in
            request.url.host() == "ankiweb.net"
                ? .ok(FakeAnkiWeb.loginResponse(), cookies: [HTTPCookieValue(name: "ankiweb", value: "w", domain: "ankiweb.net")])
                : .ok()
        }
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        await #expect(throws: AnkiWebError.missingSessionCookie) { try await client.login() }
    }

    @Test func getInfoForAddingParsesFixture() async throws {
        let fixture = try Fixture.data("get-info-for-adding")
        let transport = FakeTransport(handler: FakeAnkiWeb.handler { request in
            #expect(request.url.absoluteString == "https://ankiuser.net/svc/editor/get-info-for-adding")
            #expect(request.headers["Cookie"] == "ankiweb=user-jwt")
            return .ok(fixture)
        })
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        let info = try await client.getInfoForAdding()

        #expect(info.notetypes.count == 10)
        #expect(info.notetypes.contains(AnkiNotetype(id: 1_758_517_532_785, name: "Language")))
        #expect(info.decks == [
            AnkiDeck(id: 1, name: "Default"),
            AnkiDeck(id: 1_774_196_664_267, name: "English"),
            AnkiDeck(id: 1_758_469_697_454, name: "Русский"),
        ])
        #expect(info.currentDeckID == 1_758_469_697_454)
        #expect(info.currentNotetypeID == 1_758_517_532_785)
        #expect(info.currentFields == ["Foreign", "Polish"])
    }

    @Test func notetypeFieldsParsesFixture() async throws {
        let fixture = try Fixture.data("get-notetype-fields")
        let transport = FakeTransport(handler: FakeAnkiWeb.handler { request in
            let body = try ProtoMessage(decoding: request.body ?? Data())
            #expect(body.int64(1) == 1_758_517_532_785)
            return .ok(fixture)
        })
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        #expect(try await client.notetypeFields(notetypeID: 1_758_517_532_785) == ["Foreign", "Polish"])
    }

    @Test func addNoteEncodesEscapedFieldsTagsAndTarget() async throws {
        let response = try Fixture.data("add-or-update-response")
        let transport = FakeTransport(handler: FakeAnkiWeb.handler { _ in .ok(response) })
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        try await client.addNote(NewNote(
            notetypeID: 1_758_517_532_785,
            deckID: 1_758_469_697_454,
            fields: ["a < b & c", "x>y\nz"],
            tags: ["anki-translator", ""]
        ))

        let request = try #require(await transport.requests.last)
        #expect(request.url.absoluteString == "https://ankiuser.net/svc/editor/add-or-update")
        let body = try ProtoMessage(decoding: try #require(request.body))
        #expect(body.strings(1) == ["a &lt; b &amp; c", "x&gt;y<br>z"])
        #expect(body.string(2) == "anki-translator")
        let target = try #require(try body.message(3))
        #expect(target.int64(1) == 1_758_517_532_785)
        #expect(target.int64(2) == 1_758_469_697_454)
        #expect(body.fields[4] == nil) // add mode, not edit
    }

    @Test func createDeckPostsNameToWebHostAndResolvesIDFromTheList() async throws {
        let info = try Fixture.data("get-info-for-adding")
        let transport = FakeTransport(handler: FakeAnkiWeb.handler { request in
            request.url.path().hasSuffix("create-deck") ? .ok() : .ok(info)
        })
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        let existing = try await client.getInfoForAdding().decks[0]
        let deck = try await client.createDeck(name: "  \(existing.name) ")
        #expect(deck == existing)
        let create = try #require(await transport.requests.first { $0.url.path.hasSuffix("create-deck") })
        #expect(create.url.absoluteString == "https://ankiweb.net/svc/decks/create-deck")
        #expect(try ProtoMessage(decoding: try #require(create.body)).string(1) == existing.name)
    }

    @Test func createDeckMissingFromListIsReported() async throws {
        let info = try Fixture.data("get-info-for-adding")
        let transport = FakeTransport(handler: FakeAnkiWeb.handler { request in
            request.url.path().hasSuffix("create-deck") ? .ok() : .ok(info)
        })
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        await #expect(throws: AnkiWebError.deckNotCreated("Nieistniejąca")) {
            try await client.createDeck(name: "Nieistniejąca")
        }
    }

    @Test func createDeckRejectsEmptyName() async {
        let transport = FakeTransport { _, _ in Issue.record("no request expected"); return .ok() }
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        await #expect(throws: AnkiWebError.invalidDeckName) {
            try await client.createDeck(name: "  ")
        }
    }

    @Test func addNoteRejectsEmptyNote() async {
        let transport = FakeTransport { _, _ in Issue.record("no request expected"); return .ok() }
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        await #expect(throws: AnkiWebError.emptyNote) {
            try await client.addNote(NewNote(notetypeID: 1, deckID: 1, fields: [" ", ""]))
        }
    }

    @Test func searchParsesFixtureOnWebHost() async throws {
        let fixture = try Fixture.data("search-tmp-deck")
        let transport = FakeTransport(handler: FakeAnkiWeb.handler { request in
            #expect(request.url.absoluteString == "https://ankiweb.net/svc/search/search")
            #expect(request.headers["Cookie"] == "ankiweb=web-jwt")
            let body = try ProtoMessage(decoding: request.body ?? Data())
            #expect(body.string(1) == "deck:_tmp_test")
            return .ok(fixture)
        })
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        let hits = try await client.search("deck:_tmp_test")
        #expect(hits.count == 3)
        #expect(hits[0] == SearchHit(id: 1_797_710_571_480, joinedFields: "Привет, как дела? / Cześć, co słychać?"))
        #expect(hits[1].fields == ["ёлка", "choinka"])
    }

    @Test func searchErrorFieldThrows() async {
        let transport = FakeTransport(handler: FakeAnkiWeb.handler { _ in .ok(proto { $0.string(2, "invalid search") }) })
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        await #expect(throws: AnkiWebError.searchFailed("invalid search")) { try await client.search("(") }
    }

    @Test func noteInfoParsesValuesNamesAndTags() async throws {
        let response = proto {
            $0.string(1, "<div>ёлка</div>")
            $0.string(1, "choinka&nbsp;")
            $0.message(2, { var f = ProtoWriter(); f.string(2, "Foreign"); return f }())
            $0.message(2, { var f = ProtoWriter(); f.string(2, "Polish"); return f }())
            $0.string(3, "a b")
        }
        let transport = FakeTransport(handler: FakeAnkiWeb.handler { request in
            let body = try ProtoMessage(decoding: request.body ?? Data())
            #expect(body.int64(1) == 42)
            return .ok(response)
        })
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        let info = try await client.noteInfo(noteID: 42)
        #expect(info == NoteInfo(fieldNames: ["Foreign", "Polish"], values: ["<div>ёлка</div>", "choinka&nbsp;"], tags: "a b"))
    }

    @Test func noteInfoWithoutFieldsIsNotFound() async {
        let transport = FakeTransport(handler: FakeAnkiWeb.handler { _ in .ok() })
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        await #expect(throws: AnkiWebError.noteNotFound(7)) { try await client.noteInfo(noteID: 7) }
    }

    @Test func reloginOnceAfter403() async throws {
        let fixture = try Fixture.data("search-tmp-deck")
        let ankiWeb = FakeAnkiWeb.handler { _ in .ok(fixture) }
        let transport = FakeTransport { request, index in
            request.headers["Cookie"] == "ankiweb=old" ? HTTPResponse(statusCode: 403) : try ankiWeb(request, index)
        }
        // Stale session restored from storage → first call gets 403.
        var stale = AnkiWebSession()
        stale.store([HTTPCookieValue(name: "ankiweb", value: "old", domain: "ankiweb.net"),
                     HTTPCookieValue(name: "ankiweb", value: "old", domain: "ankiuser.net")],
                    from: URL(string: "https://ankiweb.net")!)
        let client = AnkiWebClient(credentials: credentials, session: stale, transport: transport)
        let hits = try await client.search("deck:x")
        #expect(hits.count == 3)
        #expect(await transport.paths() == [
            "ankiweb.net/svc/search/search",
            "ankiweb.net/svc/account/login", "ankiuser.net/account/ankiuser-login", "ankiuser.net/decks",
            "ankiweb.net/svc/search/search",
        ])
    }

    @Test func savedSessionSkipsLoginAndDoesNotNotify() async throws {
        let fixture = try Fixture.data("search-tmp-deck")
        let transport = FakeTransport(handler: FakeAnkiWeb.handler { request in
            #expect(request.headers["Cookie"] == "ankiweb=saved-web")
            return .ok(fixture)
        })
        let recorder = SessionRecorder()
        let client = AnkiWebClient(
            credentials: credentials,
            session: .fake(web: "saved-web", user: "saved-user"),
            transport: transport,
            onSessionChange: { recorder.record($0) }
        )
        #expect(await client.hasSession)
        _ = try await client.search("deck:x")
        #expect(await transport.paths() == ["ankiweb.net/svc/search/search"])
        #expect(recorder.sessions.isEmpty)
    }

    @Test func loginNotifiesWithNewSession() async throws {
        let transport = FakeTransport(handler: FakeAnkiWeb.handler { _ in .ok() })
        let recorder = SessionRecorder()
        let client = AnkiWebClient(credentials: credentials, transport: transport, onSessionChange: { recorder.record($0) })
        try await client.login()
        #expect(recorder.sessions == [.fake(web: "web-jwt", user: "user-jwt")])
        #expect(recorder.sessions.first == (await client.session))
    }

    @Test func expiredSessionLogsInAgainAndNotifiesOnce() async throws {
        let fixture = try Fixture.data("search-tmp-deck")
        let ankiWeb = FakeAnkiWeb.handler { _ in .ok(fixture) }
        let transport = FakeTransport { request, index in
            request.headers["Cookie"] == "ankiweb=old" ? HTTPResponse(statusCode: 403) : try ankiWeb(request, index)
        }
        let recorder = SessionRecorder()
        let client = AnkiWebClient(
            credentials: credentials,
            session: .fake(web: "old", user: "old"),
            transport: transport,
            onSessionChange: { recorder.record($0) }
        )
        _ = try await client.search("deck:x")
        #expect(await transport.paths().filter { $0.hasSuffix("/svc/account/login") }.count == 1)
        #expect(recorder.sessions == [.fake(web: "web-jwt", user: "user-jwt")])
    }

    @Test func refreshedCookieOnCallNotifies() async throws {
        let transport = FakeTransport(handler: FakeAnkiWeb.handler { _ in
            .ok(Data(), cookies: [HTTPCookieValue(name: "ankiweb", value: "refreshed", domain: "ankiweb.net")])
        })
        let recorder = SessionRecorder()
        let client = AnkiWebClient(
            credentials: credentials,
            session: .fake(web: "web", user: "user"),
            transport: transport,
            onSessionChange: { recorder.record($0) }
        )
        _ = try await client.search("x")
        #expect(recorder.sessions == [.fake(web: "refreshed", user: "user")])
    }

    @Test func second403IsSessionExpired() async {
        let transport = FakeTransport(handler: FakeAnkiWeb.handler { _ in HTTPResponse(statusCode: 403) })
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        await #expect(throws: AnkiWebError.sessionExpired) { try await client.search("x") }
    }

    @Test func rateLimitIsReported() async {
        let transport = FakeTransport(handler: FakeAnkiWeb.handler { _ in HTTPResponse(statusCode: 429) })
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        await #expect(throws: AnkiWebError.rateLimited) { try await client.search("x") }
    }

    @Test func otherHTTPErrorsAreReported() async {
        let transport = FakeTransport(handler: FakeAnkiWeb.handler { _ in HTTPResponse(statusCode: 500) })
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        await #expect(throws: AnkiWebError.http(status: 500, path: "/svc/search/search")) { try await client.search("x") }
    }

    @Test func malformedResponseIsReported() async {
        let transport = FakeTransport(handler: FakeAnkiWeb.handler { _ in .ok(Data([0x0A, 0x09])) })
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        await #expect {
            try await client.search("x")
        } throws: { error in
            if case AnkiWebError.malformedResponse = error { true } else { false }
        }
    }

    @Test func loginWithOldCredentialsIsDiscarded() async throws {
        let transport = FakeTransport(handler: FakeAnkiWeb.handler { _ in .ok() })
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        try await client.login()
        await client.updateCredentials(AnkiWebCredentials(username: "other", password: "x"))
        #expect(await !client.hasSession)
    }

    @Test func concurrentCallsShareOneLogin() async throws {
        let fixture = try Fixture.data("search-tmp-deck")
        let transport = FakeTransport(handler: FakeAnkiWeb.handler { _ in .ok(fixture) })
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        async let a = client.search("a")
        async let b = client.search("b")
        _ = try await (a, b)
        let logins = await transport.paths().filter { $0 == "ankiweb.net/svc/account/login" }
        #expect(logins.count == 1)
    }

    @Test func findDuplicatesBuildsQueryAndFiltersLocally() async throws {
        let fixture = try Fixture.data("search-tmp-deck")
        let transport = FakeTransport(handler: FakeAnkiWeb.handler { request in
            let query = try ProtoMessage(decoding: request.body ?? Data()).string(1)
            #expect(query?.replacing(#"\p{M}*"#, with: "") == #"deck:"Русский" ("Foreign:re:(?is)\b[её]лка\b" OR "Polish:re:(?is)\b[её]лка\b")"#)
            return .ok(fixture)
        })
        let client = AnkiWebClient(credentials: credentials, transport: transport)
        let duplicates = try await client.findDuplicates(of: "Елка!", deck: "Русский", fields: ["Foreign", "Polish"])
        #expect(duplicates.map(\.id) == [1_797_710_571_204, 1_797_710_571_768])
    }
}
