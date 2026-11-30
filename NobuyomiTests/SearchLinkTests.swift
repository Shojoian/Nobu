import Testing
@testable import Nobuyomi

struct SearchLinkTests {
    @Test func onlyWebAddressesAreLinks() {
        #expect(SearchLink(query: "  https://shelf.example/title/abc  ")?.url == "https://shelf.example/title/abc")
        #expect(SearchLink(query: "HTTP://Example.org/x") != nil)
        for query in [
            "One Piece", "shelf.example/title/abc", "ftp://shelf.example/a", "nobusrc://repo/add",
            "https://", "https://shelf.example/a b", "https://shelf.example/a https://b.to"
        ] {
            #expect(SearchLink(query: query) == nil, "\(query)")
        }
    }

    @Test func aLinkBelongsToItsSiteAndSubdomainsOnly() throws {
        let site = "https://shelf.example"
        for query in [
            "https://shelf.example/title/abc", "https://www.shelf.example/title/abc",
            "https://Shelf.EXAMPLE./title/abc", "http://m.shelf.example/title/abc",
            "https://shelf.example:8443/title/abc"
        ] {
            #expect(try #require(SearchLink(query: query)).belongs(toSite: site), "\(query)")
        }
        for query in [
            "https://notshelf.example/title/abc", "https://shelf.example.evil.example/title/abc",
            "https://evil.example/https://shelf.example/title/abc", "https://user@evil.example/shelf.example"
        ] {
            #expect(try !#require(SearchLink(query: query)).belongs(toSite: site), "\(query)")
        }
    }

    @Test func aSourceWithoutAUsableWebsiteOwnsNoLinks() throws {
        let link = try #require(SearchLink(query: "https://shelf.example/title/abc"))
        #expect(!link.belongs(toSite: nil))
        #expect(!link.belongs(toSite: ""))
        #expect(!link.belongs(toSite: "shelf.example"))
        #expect(link.belongs(toSite: "https://www.shelf.example/"))
    }
}
