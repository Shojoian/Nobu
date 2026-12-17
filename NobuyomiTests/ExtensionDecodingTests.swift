import Foundation
import Testing
@testable import Nobuyomi

struct ExtensionDecodingTests {
    private let good = #"{"url":"/a","title":"Fine 😀","genres":[],"status":1,"initialized":false}"#

    @Test("A page keeps the entries it can read and leaves out the one it can't")
    func pageSkipsABadEntry() throws {
        let json = #"{"entries":[\#(good),{"url":"/b","title":"Broken","genres":[],"status":"ongoing","initialized":false},\#(good)],"hasNextPage":true}"#
        let page = try JSONDecoder().decode(ExtensionEntriesPage.self, from: Data(json.utf8))
        #expect(page.entries.count == 2)
        #expect(page.entries.first?.title == "Fine 😀")
        #expect(page.hasNextPage)
    }

    @Test("A decoding error names the field that was wrong")
    func describeNamesTheField() {
        let json = #"{"url":"/a","title":"T","genres":[],"status":"ongoing","initialized":false}"#
        do {
            _ = try JSONDecoder().decode(ExtensionEntry.self, from: Data(json.utf8))
            Issue.record("The entry shouldn't decode")
        } catch {
            #expect(ExtensionRuntime.describe(error).contains("status"))
        }
    }
}
