import Foundation

/// Entry points only. Safari owns all subsequent navigation, including login.
public enum SafariDestination: CaseIterable, Sendable {
    case inbox
    case home
    case login

    public var url: URL {
        let origin = URL(string: "https://www.instagram.com/")!
        switch self {
        case .inbox: return origin.appendingPathComponent("direct/inbox/")
        case .home: return origin
        case .login: return origin.appendingPathComponent("accounts/login/")
        }
    }
}

/// One per scene. Becoming active again or closing Safari must not start a
/// new navigation. A fresh launch should open Direct even after an app update.
public struct SafariLaunch: Sendable {
    private var initialDestination: SafariDestination? = .inbox

    public init() {}

    public mutating func takeInitialDestination() -> SafariDestination? {
        defer { initialDestination = nil }
        return initialDestination
    }
}
