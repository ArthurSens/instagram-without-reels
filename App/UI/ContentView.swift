import FocusCore
import SwiftUI
import UIKit

@MainActor
struct ContentView: View {
    @StateObject private var launcher = SafariLauncher()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        SafariPresenter(launcher: launcher)
            .onChange(of: phase, initial: true) { _, newPhase in
                launcher.sceneChanged(to: newPhase)
            }
    }
}

@MainActor
struct ShortcutsView: View {
    @ObservedObject var launcher: SafariLauncher
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if launcher.shortcutsReady {
                GeometryReader { geometry in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 30) {
                            Label("Intervalo", systemImage: "pause.circle.fill")
                                .font(.system(.largeTitle, design: .serif, weight: .semibold))
                                .foregroundStyle(Self.accent)
                                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                                .accessibilityAddTraits(.isHeader)

                            filterStatus

                            VStack(spacing: 10) {
                                shortcut("Conversas", icon: "bubble.left.and.bubble.right.fill",
                                         destination: .inbox, id: "safari.inbox", primary: true)
                                shortcut("Feed e Stories", icon: "house",
                                         destination: .home, id: "safari.home")
                                shortcut("Entrar", icon: "person.crop.circle",
                                         destination: .login, id: "safari.login")
                            }
                        }
                        .frame(maxWidth: 460, alignment: .leading)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 32)
                        .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                    }
                }
            } else {
                VStack(spacing: 18) {
                    Image(systemName: "pause.circle.fill")
                        .font(.system(size: 54))
                        .foregroundStyle(Self.accent)
                        .accessibilityHidden(true)
                    ProgressView()
                        .accessibilityLabel("Preparando o filtro de Reels")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color(uiColor: .systemBackground))
        .tint(Self.accent)
        .alert("Não foi possível abrir o Safari", isPresented: $launcher.presentationFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Tente novamente pelo atalho Conversas.")
        }
    }

    private func shortcut(_ name: String, icon: String, destination: SafariDestination,
                          id: String, primary: Bool = false) -> some View {
        Button {
            launcher.open(destination)
        } label: {
            HStack(spacing: 14) {
                if !typeSize.isAccessibilitySize {
                    Image(systemName: icon)
                        .frame(width: 26)
                        .accessibilityHidden(true)
                }
                Text(name)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if !typeSize.isAccessibilitySize {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.bold))
                        .accessibilityHidden(true)
                }
            }
            .font(.headline)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 17)
            .foregroundStyle(primary ? Color(uiColor: .systemBackground) : Self.accent)
            .background(primary ? Self.accent : Self.accent.opacity(0.09),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private var filterStatus: some View {
        VStack(alignment: .leading, spacing: 8) {
            Group {
                switch launcher.filter {
                case .checking:
                    ProgressView("Verificando filtro de Reels…")
                case .updating:
                    ProgressView("Atualizando filtro de Reels…")
                case .enabled:
                    Label("Filtro de Reels ativo", systemImage: "checkmark.shield.fill")
                case .disabled:
                    Label("Filtro de Reels desativado", systemImage: "shield.slash")
                case .unknown:
                    Label("Não foi possível verificar o filtro", systemImage: "questionmark.circle")
                case .updateFailed:
                    Label("Filtro ativo, mas a atualização falhou", systemImage: "exclamationmark.triangle")
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            .accessibilityIdentifier("safari.filter")

            if launcher.filter == .disabled || launcher.filter == .unknown || launcher.filter == .updateFailed {
                if #available(iOS 18, *) {
                    Text("Abra Ajustes → Apps → Safari → Extensões e confira se Intervalo está ativado.")
                } else {
                    Text("Abra Ajustes → Safari → Extensões e confira se Intervalo está ativado.")
                }
                Text("Você pode continuar pelos atalhos, mas poderá ver Reels.")
            } else if launcher.filter == .enabled {
                Text("O filtro também vale para o Instagram no app Safari. Alguns Reels ainda podem aparecer.")
            }
            if launcher.filter == .unknown || launcher.filter == .updateFailed {
                Button("Tentar novamente", action: launcher.refreshFilter)
                    .font(.body.weight(.medium))
                    .frame(minHeight: 44)
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    private static let accent = Color(uiColor: UIColor { traits in
        if traits.userInterfaceStyle == .dark {
            return UIColor(red: 0.51, green: 0.89, blue: 0.78, alpha: 1)
        }
        return UIColor(red: 0.02, green: 0.38, blue: 0.33, alpha: 1)
    })
}
