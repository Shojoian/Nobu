import Foundation
import Testing
@testable import Nobuyomi

@MainActor
@Suite struct DatabaseRecoveryTests {
    @Test func openingAgainReturnsTheSameDatabase() throws {
        let first = try AppDatabase.open().get()
        let second = try AppDatabase.open().get()
        #expect(first === second)
        #expect(AppDatabase.isOpen)
    }

    @Test func theOpenDatabaseIsNotSetAside() throws {
        _ = try AppDatabase.open().get()
        #expect(throws: (any Error).self) {
            try AppDatabase.setAside()
        }
    }

    @Test func theGateIsOpenWhenTheDatabaseOpens() {
        let gate = DatabaseGate()
        #expect(gate.isOpen)
        #expect(gate.failure == nil)
    }

    @Test func theAppOpensTheDatabaseBeforeTheBootstrap() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let app = try String(contentsOf: root.appendingPathComponent("Nobuyomi/NobuyomiApp.swift"), encoding: .utf8)
        let database = try #require(app.range(of: "database.isOpen"))
        let bootstrap = try #require(app.range(of: "DurableStateBootstrap.shared"))
        #expect(database.lowerBound < bootstrap.lowerBound)
        #expect(!app.contains("@StateObject private var bootstrap"))
    }
}
