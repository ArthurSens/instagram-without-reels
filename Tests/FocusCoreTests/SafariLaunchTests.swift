import FocusCore
import XCTest

final class SafariLaunchTests: XCTestCase {
    func testOnlyTheFirstAppearanceOpensDirect() {
        var launch = SafariLaunch()
        XCTAssertEqual(launch.takeInitialDestination(when: .enabled), .inbox)
        XCTAssertNil(launch.takeInitialDestination(when: .enabled), "Closing Safari must leave the shortcuts accessible")
        XCTAssertNil(launch.takeInitialDestination(when: .enabled), "Returning to the foreground must not reset a conversation")
    }

    func testEachNewSceneHasItsOwnInitialDestination() {
        var first = SafariLaunch()
        _ = first.takeInitialDestination(when: .enabled)
        var second = SafariLaunch()
        XCTAssertEqual(second.takeInitialDestination(when: .enabled), .inbox)
        XCTAssertNil(first.takeInitialDestination(when: .enabled))
    }

    func testNewWindowsWaitForSuccessfulRuleLoading() {
        for status in FilterStatus.allCases where status != .enabled {
            var launch = SafariLaunch()
            XCTAssertFalse(status.canOpenSafari)
            XCTAssertNil(launch.takeInitialDestination(when: status))
            XCTAssertEqual(launch.takeInitialDestination(when: .enabled), .inbox)
            XCTAssertNil(launch.takeInitialDestination(when: status))
            XCTAssertNil(launch.takeInitialDestination(when: .enabled))
        }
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
