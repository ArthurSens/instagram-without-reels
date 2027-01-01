import SwiftUI
import UIKit

@MainActor
struct ContentView: View {
    @StateObject private var model = BrowserModel()
    @State private var confirmExternalLink = false
    @State private var confirmClearSession = false
    @State private var showSafariMode = false
    #if DEBUG
    @State private var showLoginDiagnostics = false
    #endif

    var body: some View {
        VStack(spacing: 0) {
            toolbar

            // Keep the same web view mounted across retries and keyboard changes.
            BrowserView(model: model)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityHidden(model.errorMessage != nil)
                .overlay {
                    if let message = model.errorMessage {
                        failureView(message)
                    }
                }
                .overlay(alignment: .top) {
                    if let notice = model.blockedNotice {
                        blockedBanner(notice)
                    }
                }
        }
        .sheet(item: $model.sharedReel) { reel in
            SharedReelSheet(reel: reel)
        }
        .fullScreenCover(isPresented: $showSafariMode) {
            SafariModeView(accent: Self.accent)
        }
        #if DEBUG
        .fullScreenCover(isPresented: $showLoginDiagnostics) {
            LoginDiagnosticsView(model: model)
        }
        #endif
        .onChange(of: model.externalURL, initial: true) { _, url in
            confirmExternalLink = url != nil
        }
        .alert("Abrir fora do Intervalo?", isPresented: $confirmExternalLink,
               presenting: model.externalURL) { _ in
            Button("Cancelar", role: .cancel) { model.cancelExternal() }
            Button("Abrir") { model.openExternal() }
        } message: { url in
            let host = url.host(percentEncoded: true) ?? "este destino"
            Text("O filtro de Reels não se aplica ao abrir \(host) em outro app.")
        }
    }

    // A single top bar leaves the bottom of the page free for the message composer.
    private var toolbar: some View {
        HStack(spacing: 0) {
            if model.canGoBack {
                Button(action: model.goBack) {
                    symbol("chevron.left")
                }
                .accessibilityLabel("Voltar")
                .accessibilityIdentifier("browser.back")
            } else {
                Image(systemName: "pause.circle.fill")
                    .font(.system(size: 25, weight: .medium))
                    .frame(width: 44, height: 44)
                    .accessibilityHidden(true)
            }

            Text("Intervalo")
                .font(.system(.title2, design: .serif, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 4)
            Button(action: model.openHome) {
                symbol("house")
            }
            .accessibilityLabel("Início e Stories")
            .accessibilityIdentifier("browser.home")

            Button(action: model.openInbox) {
                symbol("bubble.left.and.bubble.right.fill")
            }
            .accessibilityLabel("Conversas")
            .accessibilityIdentifier("browser.inbox")

            Menu {
                Button(action: model.openSearch) {
                    Label("Buscar", systemImage: "magnifyingglass")
                }
                Button(action: model.reload) {
                    Label("Recarregar", systemImage: "arrow.clockwise")
                }
                Button { showSafariMode = true } label: {
                    Label("Modo Safari", systemImage: "safari")
                }
                .accessibilityIdentifier("browser.safari")
                #if DEBUG
                Button { showLoginDiagnostics = true } label: {
                    Label("Diagnóstico de login", systemImage: "stethoscope")
                }
                #endif
                Divider()
                Button(role: .destructive) {
                    confirmClearSession = true
                } label: {
                    Label("Apagar sessão local", systemImage: "rectangle.portrait.and.arrow.right")
                }
            } label: {
                symbol("ellipsis.circle")
            }
            .accessibilityLabel("Mais opções")
            .accessibilityIdentifier("browser.menu")
            .confirmationDialog("Apagar a sessão local?", isPresented: $confirmClearSession,
                                titleVisibility: .visible) {
                Button("Apagar sessão", role: .destructive) { model.clearSession() }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Você vai sair da conta e apagar os dados do site na janela principal. Sua conta, suas conversas e a sessão do Modo Safari não serão afetadas.")
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .foregroundStyle(Self.accent)
        .tint(Self.accent)
        .background(.bar)
        .overlay(alignment: .bottom) {
            if model.isLoading {
                ProgressView(value: min(max(model.progress, 0), 1))
                    .progressViewStyle(.linear)
                    .tint(Self.accent)
                    .accessibilityLabel("Carregando página")
            } else {
                Divider()
            }
        }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 19, weight: .medium))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    private func failureView(_ message: String) -> some View {
        ContentUnavailableView {
            Label("A página não carregou", systemImage: "exclamationmark.circle")
        } description: {
            Text(message)
        } actions: {
            Button("Tentar novamente", action: model.reload)
                .buttonStyle(.borderedProminent)
                .tint(Self.accent)
                .foregroundStyle(Color(uiColor: .systemBackground))
                .accessibilityIdentifier("browser.retry")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground))
    }

    private func blockedBanner(_ notice: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "pause.circle.fill")
                .foregroundStyle(Self.accent)
                .accessibilityHidden(true)
            Text(notice)
                .font(.subheadline.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
            Button {
                model.blockedNotice = nil
            } label: {
                symbol("xmark")
            }
            .accessibilityLabel("Dispensar aviso")
        }
        .padding(.leading, 16)
        .padding(.vertical, 3)
        .padding(.trailing, 3)
        .tint(Self.accent)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        .padding(12)
        .task(id: notice) {
            UIAccessibility.post(notification: .announcement, argument: notice)
            do {
                try await Task.sleep(for: .seconds(UIAccessibility.isVoiceOverRunning ? 8 : 4))
            } catch {
                return
            }
            if model.blockedNotice == notice { model.blockedNotice = nil }
        }
    }

    private static let accent = Color(uiColor: UIColor { traits in
        if traits.userInterfaceStyle == .dark {
            return UIColor(red: 0.51, green: 0.89, blue: 0.78, alpha: 1)
        }
        return UIColor(red: 0.02, green: 0.38, blue: 0.33, alpha: 1)
    })
}
