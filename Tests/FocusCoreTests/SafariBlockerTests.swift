#if os(macOS)
import WebKit
import XCTest

final class SafariBlockerTests: XCTestCase {
    // JavaScript's RegExp accepts expressions that WebKit's rule compiler
    // rejects. Compile the exact resource that is shipped in the extension.
    @MainActor
    func testWebKitCompilesSafariRules() async throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let file = root.appendingPathComponent("SafariBlocker/blockerList.json")
        let json = try String(contentsOf: file, encoding: .utf8)
        let store = try XCTUnwrap(WKContentRuleListStore.default())
        let identifier = "IntervaloTests-" + UUID().uuidString
        let rules = try await store.compileContentRuleList(
            forIdentifier: identifier, encodedContentRuleList: json
        )
        XCTAssertNotNil(rules)
        try await store.removeContentRuleList(forIdentifier: identifier)
    }
}
#endif
