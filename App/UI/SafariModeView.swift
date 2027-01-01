import Combine
import FocusCore
import SafariServices
import SwiftUI
import UIKit

/// Only the options panel is hosted by SwiftUI. Safari owns its modal and session.
@MainActor
struct SafariModeView: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let accent: Color

    func makeUIViewController(context: Context) -> UIViewController {
        let launcher = SafariLauncher()
        let panel = SafariPanel(close: dismiss, open: launcher.open)
        let host = UIHostingController(rootView: panel.tint(accent))
        launcher.host = host
        return host
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}

@MainActor
private final class SafariLauncher {
    weak var host: UIViewController?

    func open(_ url: URL) -> Bool {
        guard let host, host.viewIfLoaded?.window != nil,
              !host.isBeingDismissed, host.presentedViewController == nil else { return false }
        host.present(SFSafariViewController(url: url), animated: true)
        return true
    }
}

@MainActor
private struct SafariPanel: View {
    let close: DismissAction
    let open: (URL) -> Bool

    private enum FilterStatus { case checking, enabled, disabled, unknown }
    @State private var status = FilterStatus.checking
    @State private var lastCheck = UUID()
    @State private var presentationFailed = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Faça login e use o Instagram na janela do Safari. A sessão fica separada da janela principal do Intervalo.")
                    Button {
                        presentationFailed = !open(NavigationPolicy.home.appendingPathComponent("accounts/login/"))
                    } label: {
                        Label("Abrir página de login", systemImage: "person.crop.circle")
                    }
                    .accessibilityIdentifier("safari.login")
                    Button {
                        presentationFailed = !open(NavigationPolicy.inbox)
                    } label: {
                        Label("Abrir conversas", systemImage: "bubble.left.and.bubble.right")
                    }
                    .accessibilityIdentifier("safari.inbox")
                } header: {
                    Text("Acesso experimental")
                }

                Section {
                    filterStatus
                        .accessibilityIdentifier("safari.filter")
                    if status == .disabled || status == .unknown {
                        if #available(iOS 18, *) {
                            Text("Para ativar o filtro, vá a Ajustes → Apps → Safari → Extensões e ative Intervalo.")
                        } else {
                            Text("Para ativar o filtro, vá a Ajustes → Safari → Extensões e ative Intervalo.")
                        }
                    }
                } header: {
                    Text("Filtro opcional de Reels")
                } footer: {
                    Text("Quando ativo, o filtro também se aplica ao Instagram no app Safari. Alguns Reels ainda podem aparecer.")
                }
            }
            .navigationTitle("Modo Safari")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fechar") { close() }
                }
            }
            .alert("Não foi possível abrir o Safari", isPresented: $presentationFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Feche o painel e tente novamente.")
            }
            .onAppear(perform: checkFilter)
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                checkFilter()
            }
        }
    }

    @ViewBuilder
    private var filterStatus: some View {
        switch status {
        case .checking:
            ProgressView("Verificando filtro…")
        case .enabled:
            Label("Filtro ativado", systemImage: "checkmark.shield")
        case .disabled:
            Label("Filtro desativado", systemImage: "exclamationmark.triangle")
        case .unknown:
            Label("Não foi possível verificar o filtro", systemImage: "questionmark.circle")
        }
    }

    private func checkFilter() {
        guard let appID = Bundle.main.bundleIdentifier else { status = .unknown; return }
        let request = UUID()
        lastCheck = request
        status = .checking
        SFContentBlockerManager.getStateOfContentBlocker(withIdentifier: appID + ".Reels") { state, error in
            let enabled = error == nil ? state?.isEnabled : nil
            Task { @MainActor in
                guard lastCheck == request else { return }
                guard let enabled else { status = .unknown; return }
                status = enabled ? .enabled : .disabled
            }
        }
    }
}
