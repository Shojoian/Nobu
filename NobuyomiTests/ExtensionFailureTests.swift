import XCTest
@testable import Nobuyomi

@MainActor
final class ExtensionFailureTests: XCTestCase {
    func testReadsTheStatusFromCommonMessages() {
        XCTAssertEqual(ExtensionFailure.status(in: "HTTP error 400"), 400)
        XCTAssertEqual(ExtensionFailure.status(in: "HTTP 503 for https://example.org/a"), 503)
        XCTAssertEqual(ExtensionFailure.status(in: "Unexpected status code: 404"), 404)
        XCTAssertEqual(ExtensionFailure.status(in: "Response code: 429"), 429)
        XCTAssertNil(ExtensionFailure.status(in: "HTTP 200"))
        XCTAssertNil(ExtensionFailure.status(in: "Chapter 400 has no pages"))
    }

    func testSortsOutWhatWentWrong() {
        XCTAssertEqual(ExtensionFailure(message: "HTTP error 400", type: "eu.kanade.tachiyomi.network.HttpException"), .http(400))
        XCTAssertEqual(ExtensionFailure(message: "timeout", type: "java.net.SocketTimeoutException"), .timedOut)
        XCTAssertEqual(ExtensionFailure(message: "Unable to resolve host \"example.org\"", type: nil), .unreachable)
        XCTAssertEqual(ExtensionFailure(message: "handshake failed", type: "javax.net.ssl.SSLHandshakeException"), .insecureConnection)
        XCTAssertEqual(ExtensionFailure(message: "No results", type: "java.lang.Exception"), .other)
    }

    func testOnlyBusyOrBrieflyDownSitesAreAskedAgain() {
        XCTAssertTrue(ExtensionFailure.http(429).isTransient)
        XCTAssertTrue(ExtensionFailure.http(503).isTransient)
        XCTAssertTrue(ExtensionFailure.timedOut.isTransient)
        XCTAssertFalse(ExtensionFailure.http(400).isTransient)
        XCTAssertFalse(ExtensionFailure.http(404).isTransient)
        XCTAssertFalse(ExtensionFailure.http(501).isTransient)
        XCTAssertFalse(ExtensionFailure.other.isTransient)
    }

    func testABareStatusBecomesAPlainSentence() {
        let text = ExtensionFailure.describe(message: "HTTP error 400", type: nil)
        XCTAssertTrue(text.contains("HTTP 400"))
        XCTAssertFalse(text.contains("HTTP error 400"))
    }

    func testTheExtensionsOwnWordsStayWhenTheySayMore() {
        let text = ExtensionFailure.describe(message: "HTTP 403 for https://example.org/watch", type: nil)
        XCTAssertTrue(text.contains("HTTP 403"))
        XCTAssertTrue(text.hasSuffix("HTTP 403 for https://example.org/watch"))
    }

    func testOtherMessagesAreLeftAlone() {
        XCTAssertEqual(ExtensionFailure.describe(message: "Log in on the website first", type: nil), "Log in on the website first")
    }

    func testTheRuntimeErrorExplainsItself() {
        let error = ExtensionRuntime.RuntimeError.host(message: "HTTP error 429", type: "HttpException")
        XCTAssertTrue(error.localizedDescription.contains("HTTP 429"))
    }

    func testAnimeHasComments() {
        let anime = ExtensionSource(
            id: "1", name: "Site", lang: "en", kind: .anime, packageName: "example.anime", supportsLatest: true, baseUrl: nil
        )
        let target = CommentsTarget(source: anime, entry: Self.entry)
        XCTAssertNotNil(target)
        XCTAssertEqual(target?.isAnime, true)
        XCTAssertEqual(target?.hasSitePage, true)
    }

    func testAStremioAddonHasOnlyAniListComments() {
        let addon = ExtensionSource(
            id: "2", name: "Addon", lang: "en", kind: .anime, packageName: StremioAddons.prefix + "addon",
            supportsLatest: true, baseUrl: nil
        )
        XCTAssertEqual(CommentsTarget(source: addon, entry: Self.entry)?.hasSitePage, false)
    }

    private static let entry = ExtensionEntry(
        url: "/a", title: "A", thumbnailUrl: nil, author: nil, artist: nil, description: nil, genres: [], status: 0,
        initialized: true, memo: nil
    )
}
