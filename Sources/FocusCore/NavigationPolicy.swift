import Foundation

public enum NavigationDecision: Equatable, Sendable {
    case allow
    case blockReel
    /// Follow a validated Instagram link shim only after a user gesture.
    case redirected(URL)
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
            let result = classify(target, redirectsLeft: redirectsLeft - 1)
            switch result {
            case .allow, .external: return .redirected(target)
            case .blockReel, .block, .redirected: return result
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

/// A single post selected in a Direct conversation. The main web view never
/// receives an exception to the normal Reels policy.
public struct SharedReel: Identifiable, Equatable, Sendable {
    public let id: URL
    private let code: String
    private let isShareLink: Bool

    public init?(from source: URL, to link: URL, activatedByUser: Bool) {
        let path = source.path.split(separator: "/")
        guard activatedByUser, NavigationPolicy.decision(for: source) == .allow,
              path.count >= 3, path[0] == "direct", path[1] == "t",
              let destination = Self.unwrap(link),
              let post = Self.post(destination, allowPhotoAlias: false) else { return nil }
        self = post
    }

    private init(url: URL, code: String, share: Bool) {
        self.id = url
        self.code = code
        self.isShareLink = share
    }

    private static func unwrap(_ link: URL) -> URL? {
        guard NavigationPolicy.isReel(link) else { return nil }
        var target = link
        for _ in 0..<2 {
            guard let host = target.host?.lowercased(),
                  ["l.instagram.com", "lm.instagram.com"].contains(host) else { break }
            guard let value = URLComponents(url: target, resolvingAgainstBaseURL: false)?
                    .queryItems?.first(where: { $0.name == "u" })?.value,
                  let next = URL(string: value) else { return nil }
            target = next
        }
        return target
    }

    private static func post(_ url: URL, allowPhotoAlias: Bool) -> Self? {
        let decision = NavigationPolicy.decision(for: url)
        guard decision == .blockReel || (allowPhotoAlias && decision == .allow),
              let host = url.host?.lowercased(),
              ["instagram.com", "m.instagram.com", "www.instagram.com"].contains(host) else { return nil }
        let parts = url.path.split(separator: "/")
        guard parts.count == 2 || parts.count == 3 else { return nil }
        let share = parts.count == 3 && parts[0] == "share"
        let kind = parts[parts.count - 2].lowercased()
        guard kind == "reel" || kind == "reels" || (allowPhotoAlias && kind == "p"),
              let last = parts.last, last.count <= 128,
              last.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") }),
              !["audio", "topics", "create", "trending", "reels", "reel"].contains(last.lowercased())
        else { return nil }
        let path = share ? "share/reel/\(last)/" : "reel/\(last)/"
        return Self(url: NavigationPolicy.home.appendingPathComponent(path),
                    code: String(last), share: share)
    }

    /// A /share/reel/ token can redirect to a different shortcode once.
    /// Pin the response to that post for the rest of the sheet's lifetime.
    public func resolving(_ url: URL) -> Self? {
        guard let next = Self.post(url, allowPhotoAlias: true) else { return nil }
        if isShareLink && !next.isShareLink { return next }
        guard next.code == code && next.isShareLink == isShareLink else { return nil }
        return self
    }
}
