#if DEBUG
import Foundation

/// Only these fixed categories can reach the UI. Never retain the request,
/// an arbitrary host, a URL, an error description or the document contents.
public enum LoginEvent: String, Equatable, Sendable {
    case signIn = "Página de login"
    case challenge = "Página de verificação"
    case otherPage = "Outra página do Instagram"
    case direct = "Página do Direct"
    case popup = "Janela do Instagram aberta"
    case popupClosed = "Janela fechada"
    case popupCancelled = "Nova janela cancelada"
    case popupAsLink = "Janela convertida em link"
    case blockedAccounts = "Central de Contas bloqueada"
    case blockedSubdomain = "Outro subdomínio do Instagram bloqueado"
    case blockedExternal = "Navegação externa bloqueada"
    case blockedScheme = "Protocolo ou destino não permitido"
    case blockedReel = "Reel bloqueado"
    case failed = "Falha de carregamento"
    case processEnded = "Processo da página encerrado"

    public static func page(_ url: URL) -> Self {
        guard NavigationPolicy.decision(for: url) == .allow else { return denied(url) }
        let parts = url.path.lowercased().split(separator: "/")
        if parts.first == "direct" { return .direct }
        if ["challenge", "checkpoint", "two_factor", "two_factor_login", "auth_platform",
            "verification", "confirm_identity"].contains(where: { parts.contains(Substring($0)) }) {
            return .challenge
        }
        if parts.starts(with: ["accounts", "login"]) { return .signIn }
        return .otherPage
    }

    public static func denied(_ url: URL) -> Self {
        guard let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = url.host?.lowercased() else { return .blockedScheme }
        if NavigationPolicy.isReel(url) { return .blockedReel }
        if ["accountscenter.instagram.com", "accountscenter.facebook.com"].contains(host) {
            return .blockedAccounts
        }
        if host.hasSuffix(".instagram.com") { return .blockedSubdomain }
        return .blockedExternal
    }
}

public struct LoginTrace: Sendable {
    public private(set) var events: [LoginEvent] = []
    public init() {}

    public mutating func record(_ event: LoginEvent) {
        guard events.last != event else { return }
        events.append(event)
        if events.count > 12 { events.removeFirst() }
    }
}
#endif
