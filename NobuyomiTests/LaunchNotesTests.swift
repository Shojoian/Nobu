import Foundation
import Testing
@testable import Nobuyomi

@Suite("Launch screens")
struct LaunchNotesTests {
    @Test func aNewInstallOpensTheWelcome() {
        #expect(LaunchNotes.screen(lastSeen: nil, current: "0.9.2", hasData: false) == .welcome)
    }

    @Test func anUpdateFromAVersionThatDidNotRecordOpensWhatsNew() {
        #expect(LaunchNotes.screen(lastSeen: nil, current: "0.9.2", hasData: true) == .whatsNew)
    }

    @Test func anUpdateOpensWhatsNewOnce() {
        #expect(LaunchNotes.screen(lastSeen: "0.9.1", current: "0.9.2", hasData: true) == .whatsNew)
        #expect(LaunchNotes.screen(lastSeen: "0.9.2", current: "0.9.2", hasData: true) == nil)
    }

    @Test func aDowngradeOrAReleaseWithoutNotesOpensNothing() {
        #expect(LaunchNotes.screen(lastSeen: "0.9.3", current: "0.9.2", hasData: true) == nil)
        #expect(LaunchNotes.screen(lastSeen: "0.9.2", current: "0.9.3", hasData: true) == nil)
    }

    @Test func whatsNewListsEveryReleaseSinceTheLastSeenNewestFirst() {
        let versions = LaunchNotes.releases(after: "0.9.0", upTo: "0.9.2").map(\.version)
        #expect(versions == ["0.9.2", "0.9.1"])
        #expect(LaunchNotes.releases(after: "0.9.1", upTo: "0.9.2").map(\.version) == ["0.9.2"])
    }

    @Test func theRunningVersionHasNotes() {
        #expect(LaunchNotes.all.first?.version == AppVersion.marketing)
    }

    @Test func markingSeenRecordsTheVersion() throws {
        let defaults = try #require(UserDefaults(suiteName: "LaunchNotesTests"))
        defaults.removePersistentDomain(forName: "LaunchNotesTests")
        #expect(LaunchNotes.lastSeenVersion(in: defaults) == nil)
        LaunchNotes.markSeen("0.9.2", in: defaults)
        #expect(LaunchNotes.lastSeenVersion(in: defaults) == "0.9.2")
        defaults.removePersistentDomain(forName: "LaunchNotesTests")
    }
}
