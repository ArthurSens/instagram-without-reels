import Foundation
import XCTest
import FocusCore

final class NavigationPolicyTests: XCTestCase {
    func testEntryPoints() {
        XCTAssertEqual(NavigationPolicy.home.absoluteString, "https://www.instagram.com/")
        XCTAssertEqual(NavigationPolicy.inbox.absoluteString, "https://www.instagram.com/direct/inbox/")
        XCTAssertEqual(NavigationPolicy.decision(for: NavigationPolicy.home), .allow)
        XCTAssertEqual(NavigationPolicy.decision(for: NavigationPolicy.inbox), .allow)
    }

    func testBlocksDirectProfileAndShareRoutes() throws {
        try expect(.blockReel, [
            "https://instagram.com/reels",
            "https://www.instagram.com/reel/Abc123/?igsh=123",
            "https://www.instagram.com/reel/Abc123/embed/",
            "https://www.instagram.com/reels/audio/456/",
            "https://m.instagram.com/alice/reels/",
            "https://www.instagram.com/alice/reel/Abc/",
            "https://www.instagram.com/share/reel/abc",
            "https://www.instagram.com/explore/reels/"
        ])
    }

    func testNormalizesPathSegmentsBeforeMatching() throws {
        try expect(.blockReel, [
            "https://WWW.INSTAGRAM.COM:443//ReELs/#more",
            "https://instagram.com/%72eel/123",
            "https://instagram.com/alice%2Freels%2F123",
            "https://instagram.com/direct/inbox/../../reels/",
            "https://instagram.com/stories/%2E%2E/reel/123/",
            "https://instagram.com/./%5Creels/123/"
        ])
    }

    func testPreservesSocialRoutesAndLogin() throws {
        try expect(.allow, [
            "https://www.instagram.com/direct/t/123/?q=/reels/123",
            "https://www.instagram.com/direct/t/reels/",
            "https://www.instagram.com/stories/reels/123/",
            "https://www.instagram.com/stories/highlights/123/",
            "https://www.instagram.com/p/Reels/",
            "https://www.instagram.com/reels_amigos/",
            "https://www.instagram.com/alice/tagged/",
            "https://instagram.com/explore/tags/reels/",
            "https://m.instagram.com/accounts/login/?next=%2Fdirect%2Finbox%2F",
            "https://www.instagram.com/challenge/123/",
            "https://www.instagram.com:443/#reels",
            "https://www.instagram.com/reels/../direct/inbox/"
        ])
    }

    func testRejectsInvalidOrUntrustedAppOrigins() throws {
        try expect(.block, [
            "http://www.instagram.com/",
            "https://www.instagram.com:444/",
            "https://www.instagram.com./",
            "https://untrusted.instagram.com/",
            "https://instagram.com@example.org/",
            "https://user:password@instagram.com/",
            "javascript:void(0)",
            "instagram://reels/",
            "data:text/plain,hi",
            "file:///tmp/test.html",
            "/direct/inbox/"
        ])
        try expect(.external, [
            "https://www.instagram.com.example.org/",
            "https://notinstagram.com/",
            "https://example.org/reels/",
            "http://example.org/"
        ])
    }

    func testRedirectsDoNotBypassTheFilter() throws {
        try expect(.blockReel, [
            "https://l.instagram.com/?u=https%3A%2F%2Fwww.instagram.com%2Freel%2FAbc",
            "https://lm.instagram.com/?u=https%3A%2F%2Fl.instagram.com%2F%3Fu%3Dhttps%253A%252F%252Finstagram.com%252Freels"
        ])
        try expect(.block, [
            "https://l.instagram.com/",
            "https://lm.instagram.com/?u=javascript%3Avoid%280%29",
            "https://l.instagram.com/?u=https://l.instagram.com/?u=https://l.instagram.com/?u=https://example.org/"
        ])
    }

    func testRedirectsPreserveTheActualDestination() throws {
        let photo = try XCTUnwrap(URL(string: "https://www.instagram.com/p/X/"))
        try expect(.redirected(photo), [
            "https://l.instagram.com/?u=https%3A%2F%2Fwww.instagram.com%2Fp%2FX%2F",
            "https://lm.instagram.com/?u=https%3A%2F%2Fl.instagram.com%2F%3Fu%3Dhttps%253A%252F%252Fwww.instagram.com%252Fp%252FX%252F"
        ])
        XCTAssertEqual(NavigationPolicy.decision(for: photo), .allow)
        let site = try XCTUnwrap(URL(string: "https://example.org/"))
        try expect(.redirected(site), ["https://l.instagram.com/?u=https%3A%2F%2Fexample.org%2F"])
        XCTAssertEqual(NavigationPolicy.decision(for: site), .external)
    }

    private func expect(
        _ expected: NavigationDecision, _ inputs: [String],
        file: StaticString = #filePath, line: UInt = #line
    ) throws {
        for input in inputs {
            let url = try XCTUnwrap(URL(string: input), input, file: file, line: line)
            XCTAssertEqual(NavigationPolicy.decision(for: url), expected, input, file: file, line: line)
            XCTAssertEqual(NavigationPolicy.isReel(url), expected == .blockReel, input, file: file, line: line)
        }
    }
}

extension NavigationPolicyTests {
    func testExplicitDirectSelectionOnly() throws {
        let thread = try XCTUnwrap(URL(string: "https://www.instagram.com/direct/t/42/"))
        let reel = try XCTUnwrap(URL(string: "https://instagram.com/ana/reel/AbC_9-/?igsh=secret"))
        XCTAssertNil(SharedReel(from: thread, to: reel, activatedByUser: false))
        for path in ["", "stories/ana/1", "direct/inbox/", "direct/t/", "ana/", "explore/"] {
            let source = NavigationPolicy.home.appendingPathComponent(path)
            XCTAssertNil(SharedReel(from: source, to: reel, activatedByUser: true))
        }
        let selection = try XCTUnwrap(SharedReel(from: thread, to: reel, activatedByUser: true))
        XCTAssertEqual(selection.id.absoluteString, "https://www.instagram.com/reel/AbC_9-/")
        XCTAssertEqual(NavigationPolicy.decision(for: reel), .blockReel)
        for path in ["reels/", "reels/audio/", "ana/reels/", "reel/new/", "reel/abc_9-/", "p/other/"] {
            XCTAssertNil(selection.resolving(NavigationPolicy.home.appendingPathComponent(path)))
        }
        for path in ["reels/", "ana/reels/", "reels/audio/", "p/AbC_9-/", "reel/AbC_9-/embed/"] {
            XCTAssertNil(SharedReel(from: thread, to: NavigationPolicy.home.appendingPathComponent(path),
                                    activatedByUser: true))
        }
        XCTAssertNotNil(selection.resolving(NavigationPolicy.home.appendingPathComponent("p/AbC_9-/")))
        XCTAssertNotNil(selection.resolving(NavigationPolicy.home.appendingPathComponent("reels/AbC_9-/")))
        let foreign = try XCTUnwrap(URL(string: "https://example.org/reel/AbC_9-/"))
        XCTAssertNil(selection.resolving(foreign))
        XCTAssertNil(SharedReel(from: thread, to: foreign, activatedByUser: true))
    }

    func testDirectShareRedirectPinsFinalPost() throws {
        let thread = NavigationPolicy.home.appendingPathComponent("direct/t/54/")
        let link = try XCTUnwrap(URL(string: "https://l.instagram.com/?u=https%3A%2F%2Finstagram.com%2Fshare%2Freel%2FTOKEN%2F"))
        let first = try XCTUnwrap(SharedReel(from: thread, to: link, activatedByUser: true))
        XCTAssertEqual(first.id.absoluteString, "https://www.instagram.com/share/reel/TOKEN/")
        let post = NavigationPolicy.home.appendingPathComponent("reel/actual/")
        let pinned = try XCTUnwrap(first.resolving(post))
        XCTAssertEqual(pinned.id, post)
        XCTAssertNil(pinned.resolving(NavigationPolicy.home.appendingPathComponent("reel/next/")))
        XCTAssertNil(pinned.resolving(first.id))
        XCTAssertNil(first.resolving(NavigationPolicy.home))
    }
}
