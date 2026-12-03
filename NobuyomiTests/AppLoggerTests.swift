import Foundation
import Testing
@testable import Nobuyomi

/// Debug Logs shows the messages themselves, whatever the system's log can give back.
struct AppLoggerTests {
    private func messages(_ log: (AppLogChannel) -> Void) async throws -> [DebugLogEntry] {
        let channel = AppLogChannel("test-\(UUID().uuidString)")
        log(channel)
        return try await AppDebugLogReader()
            .readEntries(lookback: 60, allowedSubsystems: ["Na.Shojoian.Nobu"])
            .filter { $0.category == channel.category }
    }

    @Test func messagesKeepTheirTextLevelAndOrder() async throws {
        let entries = try await messages {
            $0.debug("First")
            $0.info("Second")
            $0.notice("Third")
            $0.error("Fourth")
            $0.critical("Fifth")
        }
        #expect(entries.map(\.message) == ["First", "Second", "Third", "Fourth", "Fifth"])
        #expect(entries.map(\.level) == [.debug, .info, .notice, .error, .fault])
    }

    @Test func valuesArePrivateUnlessTheyCannotIdentifyAnything() async throws {
        let title = "A secret title"
        let error: any Error = NSError(
            domain: "Test", code: 7,
            userInfo: [NSLocalizedDescriptionKey: "https://reader.example/secret", NSUnderlyingErrorKey: URLError(.timedOut)]
        )
        let entries = try await messages {
            $0.error("title=\(title) kind=\("page", privacy: .public) count=\(3) done=\(true) error=\(error) host=\(Optional<String>.none)")
        }
        let cause = URLError(.timedOut) as NSError
        #expect(entries.map(\.message) == [
            "title=<private> kind=page count=3 done=true error=Test 7 (\(cause.domain) \(cause.code)) host=<private>"
        ])
    }

    @Test func anotherSubsystemReadsNothing() async throws {
        AppLogChannel("test-other").error("Here")
        let entries = try await AppDebugLogReader().readEntries(lookback: 60, allowedSubsystems: ["else"])
        #expect(entries.isEmpty)
    }

    @Test func onlyTheHostsOfAddressesAreKept() {
        #expect(
            AppLogMessage.withoutAddresses("HTTP 403 for https://user:pass@video.example/a/b.m3u8?token=1 (\"http://cdn.example:8080/x\")")
                == "HTTP 403 for video.example (\"cdn.example:8080\")"
        )
    }

    @Test func theOldestMessagesAreDropped() {
        let store = AppLogStore()
        for number in 0..<4_000 {
            store.add(DebugLogEntry(date: Date(), subsystem: "s", category: "c", message: "\(number)", level: .info))
        }
        let kept = store.entries(since: .distantPast).map(\.message)
        #expect(kept.last == "3999")
        #expect(kept.count <= 3_500)
        #expect(!kept.contains("0"))
    }
}
