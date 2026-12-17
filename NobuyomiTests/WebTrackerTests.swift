import Foundation
import Testing
@testable import Nobuyomi

struct WebTrackerTests {
    @Test func formEncodingPercentEncodesLettersOutsideASCII() {
        let body = WebTracker.formEncoded(["password": "café ü", "username": "a+b@c.d"])
        #expect(body == "password=caf%C3%A9%20%C3%BC&username=a%2Bb%40c.d")
    }

    @Test func formEncodingKeepsUnreservedCharactersAndSortsPairs() {
        let body = WebTracker.formEncoded(["b": "A-z_0.9~", "a": "1"])
        #expect(body == "a=1&b=A-z_0.9~")
    }

    @Test func renewedTokenWithoutExpiryDropsTheOldExpiry() throws {
        let old = WebTrackerCredentials(
            accessToken: "old",
            refreshToken: "refresh",
            expiresAt: Date(timeIntervalSince1970: 0)
        )
        let renewed = try WebTracker.credentials(fromToken: ["access_token": "new"], keeping: old)
        #expect(renewed.accessToken == "new")
        #expect(renewed.refreshToken == "refresh")
        #expect(renewed.expiresAt == nil)
    }

    @Test func renewedTokenWithExpiryGetsANewOne() throws {
        let old = WebTrackerCredentials(accessToken: "old", expiresAt: Date(timeIntervalSince1970: 0))
        let renewed = try WebTracker.credentials(
            fromToken: ["access_token": "new", "expires_in": NSNumber(value: 3_600)] as [String: Any],
            keeping: old
        )
        let expiry = try #require(renewed.expiresAt)
        #expect(expiry > Date().addingTimeInterval(3_500))
    }

    @Test func trackerErrorMessagesAreReadableOffTheMainActor() async {
        let message = await Task.detached { WebTrackerError.notSignedIn.errorDescription }.value
        #expect(message == WebTrackerError.notSignedIn.userMessage)
    }
}
