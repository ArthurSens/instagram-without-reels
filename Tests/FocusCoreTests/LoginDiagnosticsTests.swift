#if DEBUG
import XCTest
import FocusCore

final class LoginDiagnosticsTests: XCTestCase {
    func testClassifiesWithoutPersistingAnyURLData() throws {
        let tests: [(String, LoginEvent)] = [
            ("https://www.instagram.com/accounts/login/?next=/challenge/", .signIn),
            ("https://instagram.com/accounts/login/two_factor/", .challenge),
            ("https://www.instagram.com/challenge/EXAMPLE/?state=EXAMPLE", .challenge),
            ("https://www.instagram.com/auth_platform/code/EXAMPLE", .challenge),
            ("https://www.instagram.com/direct/t/EXAMPLE", .direct),
            ("https://m.instagram.com/", .otherPage),
            ("https://www.instagram.com/reel/EXAMPLE/", .blockedReel),
            ("https://accountscenter.instagram.com/EXAMPLE", .blockedAccounts),
            ("https://unknown.instagram.com/EXAMPLE", .blockedSubdomain),
            ("https://www.instagram.com.example.org/EXAMPLE", .blockedExternal),
            ("instagram://accounts/login", .blockedScheme)
        ]
        var trace = LoginTrace()
        for (string, expected) in tests {
            let url = try XCTUnwrap(URL(string: string))
            let event = LoginEvent.page(url)
            XCTAssertEqual(event, expected)
            trace.record(event)
        }
        XCTAssertFalse(String(describing: trace).contains("EXAMPLE"))
        XCTAssertFalse(String(describing: trace).contains("https://"))
    }

    func testTraceIsBoundedAndKeepsTransitions() {
        var trace = LoginTrace()
        for _ in 0..<20 {
            trace.record(.signIn)
            trace.record(.signIn)
            trace.record(.challenge)
        }
        XCTAssertEqual(trace.events.count, 12)
        XCTAssertEqual(Array(trace.events.suffix(2)), [.signIn, .challenge])
    }
}
#endif
