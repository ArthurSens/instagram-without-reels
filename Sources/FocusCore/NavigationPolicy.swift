import Foundation

public enum NavigationDecision: Equatable, Sendable {
    case allow
    case blockReel
    /// May be offered to the system browser after an explicit user action.
    case external
    case block
}

/// Top-level document and popup policy. Subresources are handled by WebKit.
public enum NavigationPolicy {
    public static let home = URL(string: "https://www.instagram.com/")!
    public static let inbox = URL(string: "https://www.instagram.com/direct/inbox/")!

    private static let webHosts: Set<String> = [
        "instagram.com", "www.instagram.com", "m.instagram.com"
    ]
    private static let linkHosts: Set<String> = ["l.instagram.com", "lm.instagram.com"]

    public static func decision(for url: URL) -> NavigationDecision {
        classify(url, redirectsLeft: 2)
    }

    public static func isReel(_ url: URL) -> Bool {
        decision(for: url) == .blockReel
    }

    private static func classify(_ url: URL, redirectsLeft: Int) -> NavigationDecision {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = parts.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = parts.host?.lowercased(), !host.isEmpty,
              parts.user == nil, parts.password == nil else {
            return .block
        }

        guard webHosts.contains(host) || linkHosts.contains(host) else {
            if host.hasSuffix(".instagram.com") || host.hasSuffix(".") { return .block }
            return .external
        }
        guard scheme == "https", parts.port == nil || parts.port == 443 else { return .block }

        // The link shim is not an app origin. Check the target before offering
        // an external browser so a shared Reel can't escape through the shim.
        if linkHosts.contains(host) {
            guard redirectsLeft > 0,
                  let value = parts.queryItems?.first(where: { $0.name == "u" })?.value,
                  let target = URL(string: value) else { return .block }
            switch classify(target, redirectsLeft: redirectsLeft - 1) {
            case .blockReel: return .blockReel
            case .block: return .block
            case .allow, .external: return .external
            }
        }

        guard let path = parts.percentEncodedPath.removingPercentEncoding else { return .block }
        return hasReelRoute(path) ? .blockReel : .allow
    }

    private static func hasReelRoute(_ path: String) -> Bool {
        var segments: [Substring] = []
        let normalized = path.lowercased().replacingOccurrences(of: "\\", with: "/")
        for segment in normalized.split(separator: "/") {
            switch segment {
            case ".": continue
            case "..": _ = segments.popLast()
            default: segments.append(segment)
            }
        }

        guard let first = segments.first else { return false }
        if first == "reel" || first == "reels" { return true }
        // The second component may be a username, shortcode or thread ID.
        switch first {
        case "stories", "direct", "p", "tv", "accounts", "tags": return false
        default:
            guard segments.count > 1 else { return false }
            return segments[1] == "reel" || segments[1] == "reels"
        }
    }
}
