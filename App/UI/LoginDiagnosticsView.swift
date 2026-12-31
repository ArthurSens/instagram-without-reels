#if DEBUG
import FocusCore
import SwiftUI
import WebKit

/// An opt-in comparison for debug builds. Merely opening the panel never
/// sends a request. The user starts and ends each comparison explicitly.
@MainActor
struct LoginDiagnosticsView: View {
    @ObservedObject var model: BrowserModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var test = LoginWindow()
    @State private var showingTrace = false

    var body: some View {
        NavigationStack {
            Group {
                if let main = test.main {
                    VStack(spacing: 0) {
                        HStack {
                            Text(test.trace.events.last?.rawValue ?? "Abrindo Instagram…")
                                .font(.footnote)
                            Spacer()
                            Button("Eventos") { showingTrace = true }
                        }
                        .padding(.horizontal)
                        .padding(.vertical, 8)
                        ZStack {
                            WebSurface(view: main)
                                .accessibilityHidden(test.popup != nil)
                            if let popup = test.popup {
                                WebSurface(view: popup)
                                    .background(Color(uiColor: .systemBackground))
                            }
                        }
                        if test.popup != nil {
                            Button("Fechar janela secundária") { test.closePopup() }
                                .padding(10)
                        } else {
                            Button("Voltar ao Direct com esta sessão") {
                                test.stop()
                                dismiss()
                                model.openInbox()
                            }
                            .padding(10)
                        }
                    }
                } else {
                    List {
                        Section("Navegação no Intervalo") {
                            eventList(model.loginTrace)
                        }
                        Section {
                            Text("O teste abre a página do Instagram sem o filtro e aceita uma janela secundária do próprio Instagram. Usa a mesma sessão do app.")
                            Text("A chave de acesso pode não funcionar aqui. Use outro método somente se o Instagram oferecer essa opção. Nunca aprove um número que você não viu.")
                            Button("Testar login sem filtro") { test.start() }
                        } footer: {
                            Text("A lista contém apenas categorias de navegação na memória. Não registra códigos, endereços, senhas ou conteúdo da página. Alterações dentro da mesma página podem não aparecer.")
                        }
                    }
                }
            }
            .navigationTitle(test.main == nil ? "Diagnóstico de login" : "instagram.com")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fechar") { test.stop(); dismiss() }
                }
            }
            .sheet(isPresented: $showingTrace) {
                NavigationStack {
                    List {
                        Section("Sem filtro") { eventList(test.trace) }
                        Section("Intervalo") { eventList(model.loginTrace) }
                    }
                    .navigationTitle("Eventos locais")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("OK") { showingTrace = false }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func eventList(_ trace: LoginTrace) -> some View {
        if trace.events.isEmpty {
            Text("Nenhum evento observado").foregroundStyle(.secondary)
        } else {
            ForEach(Array(trace.events.enumerated()), id: \.offset) { _, entry in
                Text(entry.rawValue)
            }
        }
    }
}

@MainActor
private final class LoginWindow: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    @Published private(set) var main: WKWebView?
    @Published private(set) var popup: WKWebView?
    @Published private(set) var trace = LoginTrace()
    private var observations: [ObjectIdentifier: NSKeyValueObservation] = [:]

    func start() {
        guard main == nil else { return }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        let view = makeView(configuration)
        main = view
        view.load(URLRequest(url: NavigationPolicy.home.appendingPathComponent("accounts/login/")))
    }

    private func makeView(_ config: WKWebViewConfiguration) -> WKWebView {
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = self
        view.uiDelegate = self
        view.allowsLinkPreview = false
        observations[ObjectIdentifier(view)] = view.observe(\.url, options: [.new]) { [weak self] view, _ in
            Task { @MainActor [weak self, weak view] in
                guard let self, let view, let url = view.url, url.absoluteString != "about:blank",
                      self.main === view || self.popup === view else { return }
                self.trace.record(.page(url))
                if NavigationPolicy.isReel(url) { self.stop() }
            }
        }
        return view
    }

    private func detach(_ view: WKWebView?) {
        guard let view else { return }
        observations.removeValue(forKey: ObjectIdentifier(view))
        view.navigationDelegate = nil
        view.uiDelegate = nil
        view.stopLoading()
    }

    func closePopup() {
        guard popup != nil else { return }
        detach(popup)
        popup = nil
        trace.record(.popupClosed)
    }

    func stop() {
        closePopup()
        detach(main)
        main = nil
    }

    // Never turn a form POST or a window.open request into a fresh GET.
    // Let WebKit create the child with its own supplied configuration.
    private func acceptsPopup(_ action: WKNavigationAction, in view: WKWebView) -> Bool {
        guard view === main, popup == nil, action.sourceFrame.isMainFrame,
              let source = view.url, NavigationPolicy.decision(for: source) == .allow,
              let target = action.request.url else { return false }
        return target.absoluteString == "about:blank" || NavigationPolicy.decision(for: target) == .allow
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard acceptsPopup(action, in: webView) else {
            trace.record(.popupCancelled)
            return nil
        }
        let child = makeView(configuration)
        popup = child
        trace.record(.popup)
        return child
    }

    func webViewDidClose(_ webView: WKWebView) {
        if webView === popup { closePopup() }
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url else { return .cancel }
        if action.targetFrame?.isMainFrame == false {
            return NavigationPolicy.isReel(url) ? .cancel : .allow
        }
        if action.targetFrame == nil {
            if acceptsPopup(action, in: webView) { return .allow }
            trace.record(.popupCancelled)
            if NavigationPolicy.decision(for: url) != .allow { trace.record(.denied(url)) }
            return .cancel
        }
        if webView === popup && url.absoluteString == "about:blank" { return .allow }
        guard NavigationPolicy.decision(for: url) == .allow else {
            trace.record(.denied(url))
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        guard let url = response.response.url else { return .cancel }
        if !response.isForMainFrame { return NavigationPolicy.isReel(url) ? .cancel : .allow }
        if webView === popup && url.absoluteString == "about:blank" { return .allow }
        guard NavigationPolicy.decision(for: url) == .allow else {
            trace.record(.denied(url))
            return .cancel
        }
        return .allow
    }

    private func failure(_ error: Error) {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled { return }
        if nsError.domain == WKErrorDomain && nsError.code == 102 { return }
        trace.record(.failed)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        failure(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) { failure(error) }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { trace.record(.processEnded) }
}
#endif
