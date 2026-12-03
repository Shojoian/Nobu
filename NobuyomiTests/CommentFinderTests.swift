import WebKit
import XCTest
@testable import Nobuyomi

/// Comments are read out of pages whatever the comment system calls its parts.
@MainActor
final class CommentFinderTests: XCTestCase {
    private var window: UIWindow?

    override func tearDown() async throws {
        window?.isHidden = true
        window = nil
    }

    private func page(_ body: String) -> String {
        "<!doctype html><html><head><meta name=viewport content='width=device-width'></head><body>\(body)</body></html>"
    }

    private func open(_ html: String) async throws -> SourceBrowserModel {
        let model = SourceBrowserModel(script: CommentFinder.script, message: CommentFinder.message)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        model.webView.frame = CGRect(x: 0, y: 0, width: 390, height: 800)
        window.addSubview(model.webView)
        window.isHidden = false
        self.window = window
        let loaded = expectation(description: "page began")
        loaded.assertForOverFulfill = false
        model.onCommit = { loaded.fulfill() }
        model.webView.loadHTMLString(html, baseURL: URL(string: "https://reader.example/title/1"))
        await fulfillment(of: [loaded], timeout: 20)
        return model
    }

    private func read(_ model: SourceBrowserModel) async throws -> SiteComment.Page {
        for _ in 0..<40 {
            try await Task.sleep(for: .milliseconds(250))
            let state = try? await model.webView.evaluateJavaScript("window.nobuComments ? window.nobuComments.look() : 'none'") as? String
            guard state == "found" else { continue }
            let json = try await model.webView.evaluateJavaScript("window.nobuComments.read()") as? String
            return try JSONDecoder().decode(SiteComment.Page.self, from: Data(XCTUnwrap(json).utf8))
        }
        throw XCTSkip("The comment section wasn't found")
    }

    private func found(_ body: String) async throws -> SiteComment.Page {
        let model = try await open(page(body))
        do {
            return try await read(model)
        } catch is XCTSkip {
            XCTFail("The comment section wasn't found")
            return SiteComment.Page(comments: [], more: false)
        }
    }

    func testNestedRepliesOfASingleColumnSite() async throws {
        func comment(_ name: String, _ time: String, _ text: String, likes: Int, replies: String = "") -> String {
            """
            <li class="cm-item"><div class="cm-main"><a class="cm-avatar" href="/u/\(name)"><span class="uavatar">\(name.prefix(1))</span></a>
            <div class="cm-detail"><span class="cm-user"><a href="/u/\(name)">\(name)</a></span><span class="cm-time">\(time)</span>
            <div class="cm-content">\(text)</div>
            <div class="cm-ctrls"><button class="ctrl ctrl--like" aria-label="Like"><span>\(likes)</span></button>
            <button class="ctrl ctrl--dislike" aria-label="Dislike"><span>3</span></button><button>More</button></div></div></div>
            <ul class="replies" style="padding-left:30px">\(replies)</ul></li>
            """
        }
        let list = comment("Amy", "9mos ago", "First<br>line two", likes: 789, replies:
            comment("Ben", "8mos ago", "A reply with a <span class='spoiler'>secret</span>", likes: 12, replies:
                comment("Cy", "7mos ago", "Deeper", likes: 0)))
            + comment("Dee", "1w ago", "Last one, quite a bit longer than the others so the section has some weight to it. "
                + String(repeating: "More words. ", count: 20), likes: 4)
        let result = try await found("""
            <main><div style="height:900px">Pages</div><section class="cm-widget"><h3 class="cm-head">110 comments</h3>
            <form><textarea placeholder="Share your thoughts"></textarea></form><ul>\(list)</ul>
            <button>Load more comments</button></section></main>
            """)
        XCTAssertEqual(result.comments.map(\.author), ["Amy", "Ben", "Cy", "Dee"])
        XCTAssertEqual(result.comments.map(\.depth), [0, 1, 2, 0])
        XCTAssertEqual(result.comments.map(\.time).first, "9mos ago")
        XCTAssertEqual(result.comments.first?.text, "First\nline two")
        XCTAssertEqual(result.comments.first?.likes, "789")
        XCTAssertEqual(AniListDiscussions.parts(result.comments[1].text).map(\.isSpoiler), [false, true])
        XCTAssertTrue(result.more)
    }

    func testBlogComments() async throws {
        let result = try await found("""
            <div style="height:600px">Chapter</div><div id="comments" class="comments-area"><h2 class="comments-title">2 Comments</h2>
            <ol class="comment-list">
            <li id="comment-1" class="comment"><article class="comment-body"><footer class="comment-meta"><div class="comment-author vcard">
            <img class="avatar" src="https://reader.example/a.png" width=32 height=32><b class="fn">Reader One</b> <span class="says">says:</span></div>
            <div class="comment-metadata"><a href="#"><time datetime="2026-01-02">January 2, 2026 at 10:15 am</time></a></div></footer>
            <div class="comment-content"><p>Thanks for the chapter!</p><p>See you next week.</p></div><div class="reply"><a href="#">Reply</a></div></article>
            <ol class="children" style="padding-left:24px"><li id="comment-2" class="comment"><article class="comment-body"><footer class="comment-meta">
            <div class="comment-author vcard"><b class="fn">Reader Two</b></div><div class="comment-metadata"><a href="#"><time>January 3, 2026 at 9:00 am</time></a></div></footer>
            <div class="comment-content"><p>Same here, this was a really good one and I can hardly wait for what comes next in the story.</p></div></article></li></ol></li></ol>
            <form class="comment-form"><textarea name="comment"></textarea></form></div>
            """)
        XCTAssertEqual(result.comments.map(\.author), ["Reader One", "Reader Two"])
        XCTAssertEqual(result.comments.map(\.depth), [0, 1])
        XCTAssertEqual(result.comments.first?.text, "Thanks for the chapter!\n\nSee you next week.".replacingOccurrences(of: "\n\n", with: "\n"))
        XCTAssertEqual(result.comments.first?.avatar, "https://reader.example/a.png")
        XCTAssertFalse(result.more)
    }

    func testAPageWithoutCommentsHasNone() async throws {
        let model = try await open(page("<main><h1>Title</h1><p>Updated 3 days ago</p><div style='height:1200px'></div></main>"))
        for _ in 0..<4 {
            try await Task.sleep(for: .milliseconds(200))
            let state = try? await model.webView.evaluateJavaScript("window.nobuComments ? window.nobuComments.look() : 'none'") as? String
            XCTAssertEqual(state, "none")
        }
    }

    func testACommentServicesFrameTellsTheApp() async throws {
        let model = SourceBrowserModel(script: CommentFinder.script, message: CommentFinder.message)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        model.webView.frame = CGRect(x: 0, y: 0, width: 390, height: 800)
        window.addSubview(model.webView)
        window.isHidden = false
        self.window = window
        let told = expectation(description: "frame told the app")
        told.assertForOverFulfill = false
        var read: SiteComment.Page?
        var sender: WKFrameInfo?
        model.onMessage = { body, frame in
            read = (body as? String).flatMap { try? JSONDecoder().decode(SiteComment.Page.self, from: Data($0.utf8)) }
            sender = frame
            told.fulfill()
        }
        let inner = "<ul id='post-list'><li class='post'><div class='post-body'><span class='author'><a href='#'>Guest</a></span>"
            + "<a class='time-ago' title='x'>2 years ago</a><div class='post-message'><p>Hello from a frame</p></div>"
            + "<span class='vote-count'>5</span></div></li></ul>"
        model.webView.loadHTMLString(
            page("<div id='disqus_thread'><iframe style='width:100%;height:400px' srcdoc=\"\(inner)\"></iframe></div>"),
            baseURL: URL(string: "https://reader.example/title/1")
        )
        await fulfillment(of: [told], timeout: 20)
        XCTAssertEqual(read?.comments.first?.author, "Guest")
        XCTAssertEqual(read?.comments.first?.text, "Hello from a frame")
        let frame = try XCTUnwrap(sender)
        XCTAssertFalse(frame.isMainFrame)
        let again = try await model.webView.evaluateJavaScript("window.nobuComments.more()", in: frame, contentWorld: .page) as? Bool
        XCTAssertEqual(again, false)
    }
}
