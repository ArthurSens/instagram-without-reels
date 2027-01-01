import FocusCore
import XCTest

final class SafariLaunchTests: XCTestCase {
    func testOnlyTheFirstAppearanceOpensDirect() {
        var launch = SafariLaunch()
        XCTAssertEqual(launch.takeInitialDestination(), .inbox)
        XCTAssertNil(launch.takeInitialDestination(), "Closing Safari must leave the shortcuts accessible")
        XCTAssertNil(launch.takeInitialDestination(), "Returning to the foreground must not reset a conversation")
    }

    func testEachNewSceneHasItsOwnInitialDestination() {
        var first = SafariLaunch()
        _ = first.takeInitialDestination()
        var second = SafariLaunch()
        XCTAssertEqual(second.takeInitialDestination(), .inbox)
        XCTAssertNil(first.takeInitialDestination())
    }

    func testEntryPointsAreFixedHTTPSLinksWithoutTrackingOrSessionParameters() {
        XCTAssertEqual(SafariDestination.inbox.url.absoluteString, "https://www.instagram.com/direct/inbox/")
        XCTAssertEqual(SafariDestination.home.url.absoluteString, "https://www.instagram.com/")
        XCTAssertEqual(SafariDestination.login.url.absoluteString, "https://www.instagram.com/accounts/login/")
        for destination in SafariDestination.allCases {
            XCTAssertEqual(destination.url.host, "www.instagram.com")
            XCTAssertEqual(destination.url.scheme, "https")
            XCTAssertNil(destination.url.query)
            XCTAssertNil(destination.url.fragment)
            XCTAssertNil(destination.url.user)
            XCTAssertNil(destination.url.password)
        }
    }
}
