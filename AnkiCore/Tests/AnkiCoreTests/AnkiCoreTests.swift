import Testing
@testable import AnkiCore

@Test func versionIsSet() {
    #expect(!AnkiCore.version.isEmpty)
}
