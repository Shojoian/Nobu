import Foundation
import Testing
import UniformTypeIdentifiers
@testable import Nobuyomi

@Suite("Kura logo")
struct KuraLogoTests {
    @Test func theLogoMovesUnlessAskedNotToOrReduceMotionIsOn() {
        #expect(KuraLogo.plays(animated: true, reduceMotion: false))
        #expect(!KuraLogo.plays(animated: false, reduceMotion: false))
        #expect(!KuraLogo.plays(animated: true, reduceMotion: true))
    }

    @Test func theLaunchLogoFollowsItsSettingAndReduceMotion() {
        #expect(LaunchLogoOverlay.shows(enabled: true, reduceMotion: false))
        #expect(!LaunchLogoOverlay.shows(enabled: false, reduceMotion: false))
        #expect(!LaunchLogoOverlay.shows(enabled: true, reduceMotion: true))
    }

    @Test func theLaunchLogoIsBrief() {
        #expect(LaunchLogoOverlay.duration <= .seconds(2))
    }
}

@Suite("Extensions from files, repository switches and incognito")
@MainActor
struct KuraExtensionsTests {
    @Test func installFromAFileTakesAPKFiles() throws {
        let apk = try #require(UTType(filenameExtension: "apk"))
        #expect(ExtensionFileTypes.allowed.contains { apk.conforms(to: $0) })
    }

    @Test func aPickedFileIsCopiedWhereTheRuntimeCanReadIt() throws {
        let source = FileManager.default.temporaryDirectory.appendingPathComponent("kura-test-\(UUID().uuidString).apk")
        try Data("apk".utf8).write(to: source)
        defer { try? FileManager.default.removeItem(at: source) }

        let copy = try ExtensionStore.readableCopy(of: source)
        defer { try? FileManager.default.removeItem(at: copy.deletingLastPathComponent()) }
        #expect(copy != source)
        #expect(copy.lastPathComponent == source.lastPathComponent)
        #expect(try Data(contentsOf: copy) == Data("apk".utf8))
    }

    @Test func anExtensionRecordSaysWhetherItCameFromAFile() throws {
        let fromRepo = #"{"packageName":"a.b","name":"A","kind":"MANGA","versionName":"1.4.1","versionCode":1,"libVersion":1.4,"repoBaseUrl":"https://example.com","nsfw":false}"#
        let fromFile = #"{"packageName":"a.c","name":"C","kind":"ANIME","versionName":"14.1","versionCode":2,"libVersion":14,"repoBaseUrl":null,"nsfw":false,"fromFile":true}"#
        let decoder = JSONDecoder()
        #expect(try decoder.decode(InstalledExtension.self, from: Data(fromRepo.utf8)).fromFile == nil)
        #expect(try decoder.decode(InstalledExtension.self, from: Data(fromFile.utf8)).fromFile == true)
    }

    @Test func aRepositoryCanBeTurnedOffAndOnAgain() {
        let store = ExtensionStore.shared
        let url = "https://example.invalid/kura-test-\(UUID().uuidString)/index.min.json"
        #expect(store.isRepoEnabled(url))
        store.setRepo(url, enabled: false)
        #expect(!store.isRepoEnabled(url))
        #expect(UserDefaults.standard.stringArray(forKey: "kura.disabledRepoURLs")?.contains(url) == true)
        store.setRepo(url, enabled: true)
        #expect(store.isRepoEnabled(url))
        #expect(UserDefaults.standard.stringArray(forKey: "kura.disabledRepoURLs")?.contains(url) != true)
    }

    @Test func automaticUpdatesAreOffUntilTurnedOn() {
        let defaults = UserDefaults.standard
        let before = defaults.object(forKey: ExtensionStore.autoUpdateKey)
        defer { defaults.set(before, forKey: ExtensionStore.autoUpdateKey) }
        defaults.removeObject(forKey: ExtensionStore.autoUpdateKey)
        #expect(!ExtensionStore.shared.updatesAutomatically)
        ExtensionStore.shared.updatesAutomatically = true
        #expect(ExtensionStore.shared.updatesAutomatically)
    }

    @Test func incognitoCoversOneExtensionOrEverything() throws {
        let suite = "KuraExtensionsTests.incognito"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let incognito = ExtensionIncognito(defaults: defaults)
        #expect(!incognito.hides("a.b", everywhere: false))
        #expect(incognito.hides("a.b", everywhere: true))
        incognito.set("a.b", incognito: true)
        #expect(incognito.hides("a.b", everywhere: false))
        #expect(!incognito.hides("a.c", everywhere: false))
        // It is remembered.
        #expect(ExtensionIncognito(defaults: defaults).contains("a.b"))
        incognito.set("a.b", incognito: false)
        #expect(!ExtensionIncognito(defaults: defaults).contains("a.b"))
    }
}
