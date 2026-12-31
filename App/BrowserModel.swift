import FocusCore
import SwiftUI
import WebKit

@MainActor
struct BrowserView: View {
    @ObservedObject var model: BrowserModel

    var body: some View {
        if let view = model.webView {
            WebSurface(view: view).id(ObjectIdentifier(view))
        } else if model.isLoading {
            ProgressView("Limpando sessão…")
        }
    }
}

struct WebSurface: UIViewRepresentable {
    let view: WKWebView

    func makeUIView(context: Context) -> WKWebView { view }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

// WebKit holds the handler strongly for the lifetime of its content controller.
@MainActor
private final class FilterBridge: NSObject, WKScriptMessageHandler {
    weak var owner: BrowserModel?

    func userContentController(_ controller: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let view = message.webView,
              let owner, view === owner.webView,
              let url = message.frameInfo.request.url,
              [NavigationDecision.allow, .blockReel].contains(NavigationPolicy.decision(for: url)),
              let event = message.body as? String else { return }

        switch event {
        case "blocked": owner.recoverFromReel()
        case "attempt": owner.showReelNotice()
        default: break
        }
    }
}

@MainActor
final class BrowserModel: NSObject, ObservableObject, WKNavigationDelegate {
    @Published private(set) var webView: WKWebView?
    @Published private(set) var canGoBack = false
    @Published private(set) var isLoading = false
    @Published private(set) var progress = 0.0
    @Published private(set) var errorMessage: String?
    @Published private(set) var externalURL: URL?
    @Published var blockedNotice: String?
    @Published var sharedReel: SharedReel?
    #if DEBUG
    @Published var loginTrace = LoginTrace()
    private var lastObservedPage: LoginEvent?
    #endif

    private var observations: [NSKeyValueObservation] = []
    private var lastRequested = NavigationPolicy.inbox
    private var isRecovering = false
    private var isClearing = false

    override init() {
        super.init()
        startSession()
    }

    private func startSession() {
        guard let scriptURL = Bundle.main.url(forResource: "Filter", withExtension: "js"),
              let script = try? String(contentsOf: scriptURL, encoding: .utf8), !script.isEmpty else {
            isLoading = false
            errorMessage = "O filtro de Reels não foi encontrado. Reinstale o Intervalo."
            return
        }

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.allowsInlineMediaPlayback = true
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        let controller = configuration.userContentController
        let bridge = FilterBridge()
        bridge.owner = self
        let world = WKContentWorld.world(name: "Intervalo")
        controller.add(bridge, contentWorld: world, name: "intervalo")
        controller.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart,
                                              forMainFrameOnly: true, in: world))

        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = self
        view.allowsLinkPreview = false
        view.allowsBackForwardNavigationGestures = false
        webView = view
        observations = [
            observe(view, \.estimatedProgress), observe(view, \.isLoading),
            observe(view, \.canGoBack), observe(view, \.url)
        ]
        openInbox()
    }

    private func observe<Value>(_ view: WKWebView, _ key: KeyPath<WKWebView, Value>) -> NSKeyValueObservation {
        view.observe(key, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in self?.syncState() }
        }
    }

    private var previousPage: WKBackForwardListItem? {
        webView?.backForwardList.backList.last { NavigationPolicy.decision(for: $0.url) == .allow }
    }

    private func syncState() {
        guard let view = webView else { return }
        isLoading = view.isLoading
        progress = view.estimatedProgress
        canGoBack = previousPage != nil
        // SPA history changes do not always call the navigation delegate.
        if let url = view.url {
            #if DEBUG
            if NavigationPolicy.decision(for: url) == .allow {
                let page = LoginEvent.page(url)
                if lastObservedPage != page {
                    lastObservedPage = page
                    loginTrace.record(page)
                }
            }
            #endif
            if NavigationPolicy.isReel(url) {
                recoverFromReel()
            } else if NavigationPolicy.decision(for: url) == .allow {
                isRecovering = false
            }
        }
    }

    func openHome() { load(NavigationPolicy.home) }
    func openInbox() { load(NavigationPolicy.inbox) }
    func openSearch() { load(NavigationPolicy.home.appendingPathComponent("explore/search/")) }

    private func load(_ url: URL) {
        guard let view = webView, NavigationPolicy.decision(for: url) == .allow else { return }
        errorMessage = nil
        lastRequested = url
        view.load(URLRequest(url: url))
    }

    func goBack() {
        guard let previousPage else { return }
        errorMessage = nil
        webView?.go(to: previousPage)
    }

    func reload() {
        guard !isClearing else { return }
        if webView == nil { startSession(); return }
        if errorMessage != nil || webView?.url == nil {
            load(lastRequested)
        } else if let url = webView?.url, NavigationPolicy.decision(for: url) == .allow {
            webView?.reload()
        } else {
            openInbox()
        }
    }

    func clearSession() {
        guard !isClearing else { return }
        #if DEBUG
        loginTrace = LoginTrace()
        lastObservedPage = nil
        #endif
        isClearing = true
        sharedReel = nil
        externalURL = nil
        blockedNotice = nil
        errorMessage = nil
        observations.removeAll()
        webView?.navigationDelegate = nil
        webView?.stopLoading()
        webView = nil
        canGoBack = false
        progress = 0
        isLoading = true
        isRecovering = false
        lastRequested = NavigationPolicy.inbox

        let store = WKWebsiteDataStore.default()
        store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                         modifiedSince: .distantPast) { [weak self] in
            Task { @MainActor [weak self] in
                self?.isClearing = false
                self?.startSession()
            }
        }
    }

    func cancelExternal() { externalURL = nil }

    func openExternal() {
        guard let url = externalURL, NavigationPolicy.decision(for: url) == .external else { return }
        externalURL = nil
        UIApplication.shared.open(url)
    }

    fileprivate func showReelNotice() { blockedNotice = "Reel bloqueado" }

    fileprivate func recoverFromReel() {
        guard let view = webView, let url = view.url, NavigationPolicy.isReel(url),
              !isRecovering else { return }
        isRecovering = true
        showReelNotice()
        view.stopLoading()
        if previousPage != nil { goBack() }
        else { openInbox() }
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard webView === self.webView else { return .cancel }
        guard let url = navigationAction.request.url else { return .cancel }
        // Permit embedded login challenges, but never an embedded Reel.
        if navigationAction.targetFrame?.isMainFrame == false {
            return NavigationPolicy.isReel(url) ? .cancel : .allow
        }
        let tapped = navigationAction.navigationType == .linkActivated
        switch NavigationPolicy.decision(for: url) {
        case .allow:
            if navigationAction.targetFrame == nil {
                #if DEBUG
                loginTrace.record(tapped ? .popupAsLink : .popupCancelled)
                #endif
                if tapped { load(url) }
                return .cancel
            }
            errorMessage = nil
            if navigationAction.request.httpMethod == "GET" { lastRequested = url }
            return .allow
        case .blockReel:
            if navigationAction.sourceFrame.isMainFrame, let source = webView.url,
               let reel = SharedReel(from: source, to: url, activatedByUser: tapped) {
                blockedNotice = nil
                sharedReel = reel
            } else {
                showReelNotice()
            }
        case .redirected(let target):
            if tapped && NavigationPolicy.decision(for: target) == .allow {
                load(target)
            } else if tapped && externalURL == nil && NavigationPolicy.decision(for: target) == .external {
                externalURL = target
            } else if !tapped {
                blockedNotice = "Redirecionamento bloqueado"
            }
        case .external:
            #if DEBUG
            if !tapped { loginTrace.record(.denied(url)) }
            #endif
            if tapped && externalURL == nil {
                externalURL = url
            } else if !tapped {
                blockedNotice = "Redirecionamento externo bloqueado"
            }
        case .block:
            #if DEBUG
            loginTrace.record(.denied(url))
            #endif
            if tapped { blockedNotice = "Este link não pode ser aberto aqui." }
        }
        return .cancel
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if !navigationResponse.isForMainFrame {
            if let url = navigationResponse.response.url, NavigationPolicy.isReel(url) { return .cancel }
            return .allow
        }
        guard let url = navigationResponse.response.url,
              NavigationPolicy.decision(for: url) == .allow else {
            #if DEBUG
            if let url = navigationResponse.response.url { loginTrace.record(.denied(url)) }
            #endif
            if let url = navigationResponse.response.url, NavigationPolicy.isReel(url) {
                showReelNotice()
            } else {
                blockedNotice = "Destino fora do Instagram bloqueado"
            }
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        syncState()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) { handleFailure(error) }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!,
                 withError error: Error) { handleFailure(error) }

    private func handleFailure(_ error: Error) {
        let issue = error as NSError
        if issue.domain == NSURLErrorDomain && issue.code == NSURLErrorCancelled { return }
        // WebKit also reports intentionally cancelled policy decisions as 102.
        if issue.domain == WKErrorDomain && issue.code == 102 { return }
        #if DEBUG
        loginTrace.record(.failed)
        #endif
        isRecovering = false
        isLoading = false
        errorMessage = "Confira sua conexão e tente carregar o Instagram novamente."
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        #if DEBUG
        loginTrace.record(.processEnded)
        #endif
        isRecovering = false
        isLoading = false
        errorMessage = "O conteúdo foi interrompido. Recarregue para continuar."
    }
}

/// A separate sheet preserves the conversation and its scroll position.
/// No exception is added to the main browser's history or route policy.
@MainActor
struct SharedReelSheet: View {
    let reel: SharedReel
    @Environment(\.dismiss) private var dismiss
    @State private var failed = false
    @State private var loading = true

    var body: some View {
        NavigationStack {
            ZStack {
                if failed {
                    ContentUnavailableView("Reel indisponível", systemImage: "film",
                        description: Text("Não foi possível abrir este vídeo do Instagram."))
                } else {
                    SinglePostView(reel: reel, loading: $loading, failed: $failed)
                    if loading { ProgressView("Abrindo vídeo…") }
                }
            }
            .navigationTitle("Reel da conversa")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fechar") { dismiss() }
                }
            }
        }
    }
}

@MainActor
private struct SinglePostView: UIViewRepresentable {
    let reel: SharedReel
    @Binding var loading: Bool
    @Binding var failed: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        let view = WKWebView(frame: .zero, configuration: config)
        guard let file = Bundle.main.url(forResource: "Filter", withExtension: "js"),
              let source = try? String(contentsOf: file, encoding: .utf8), !source.isEmpty else {
            Task { @MainActor in failed = true }
            return view
        }
        view.configuration.userContentController.addUserScript(WKUserScript(
            source: "const intervaloSinglePost = true;\n" + source,
            injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .world(name: "Intervalo")
        ))
        view.navigationDelegate = context.coordinator
        view.allowsLinkPreview = false
        view.scrollView.isScrollEnabled = false
        context.coordinator.observeURL(view)
        view.load(URLRequest(url: reel.id))
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        coordinator.observation = nil
        view.navigationDelegate = nil
        view.stopLoading()
        view.pauseAllMediaPlayback(completionHandler: nil)
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        let parent: SinglePostView
        var pinned: SharedReel
        var observation: NSKeyValueObservation?

        init(_ parent: SinglePostView) {
            self.parent = parent
            self.pinned = parent.reel
        }

        func observeURL(_ view: WKWebView) {
            observation = view.observe(\.url, options: [.new]) { [weak self] webView, _ in
                Task { @MainActor [weak self, weak webView] in
                    guard let self, let view = webView, let url = view.url else { return }
                    if let next = self.pinned.resolving(url) {
                        self.pinned = next
                    } else {
                        view.pauseAllMediaPlayback(completionHandler: nil)
                        self.parent.failed = true
                    }
                }
            }
        }

        func webView(_ webView: WKWebView,
                     decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = action.request.url, let frame = action.targetFrame else { return .cancel }
            if !frame.isMainFrame { return NavigationPolicy.isReel(url) ? .cancel : .allow }
            guard pinned.resolving(url) != nil else {
                if parent.loading { parent.failed = true }
                return .cancel
            }
            return .allow
        }

        func webView(_ webView: WKWebView,
                     decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
            guard let url = response.response.url else { return .cancel }
            if !response.isForMainFrame { return NavigationPolicy.isReel(url) ? .cancel : .allow }
            guard let target = pinned.resolving(url) else {
                parent.failed = true
                return .cancel
            }
            pinned = target
            return .allow
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            parent.loading = false
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                     withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { parent.failed = true }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { parent.failed = true }
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { parent.failed = true }
    }
}
