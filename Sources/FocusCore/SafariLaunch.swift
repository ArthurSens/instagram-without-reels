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

/// The system can report the extension enabled before its rules are ready.
public enum FilterStatus: CaseIterable, Sendable {
    case checking, updating, enabled, disabled, unknown, updateFailed

    public var canOpenSafari: Bool { self == .enabled }
}

/// One per scene. Permit automatic navigation only on the first successful
/// filter check. Resuming a conversation must not start another navigation.
public struct SafariLaunch: Sendable {
    private var initialDestination: SafariDestination? = .inbox

    public init() {}

    public mutating func takeInitialDestination(when filter: FilterStatus) -> SafariDestination? {
        guard filter.canOpenSafari else { return nil }
        defer { initialDestination = nil }
        return initialDestination
    }
}
