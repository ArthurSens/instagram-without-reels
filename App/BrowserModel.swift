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

private struct WebSurface: UIViewRepresentable {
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
              [.allow, .blockReel].contains(NavigationPolicy.decision(for: url)),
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
        isClearing = true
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
        // Leave embedded challenges and other subframes to WebKit.
        if navigationAction.targetFrame?.isMainFrame == false { return .allow }
        guard let url = navigationAction.request.url else { return .cancel }
        let tapped = navigationAction.navigationType == .linkActivated
        switch NavigationPolicy.decision(for: url) {
        case .allow:
            if navigationAction.targetFrame == nil {
                if tapped { load(url) }
                return .cancel
            }
            errorMessage = nil
            if navigationAction.request.httpMethod == "GET" { lastRequested = url }
            return .allow
        case .blockReel:
            showReelNotice()
        case .external:
            if tapped && externalURL == nil {
                externalURL = externalDestination(url)
            } else if !tapped {
                blockedNotice = "Redirecionamento externo bloqueado"
            }
        case .block:
            if tapped { blockedNotice = "Este link não pode ser aberto aqui." }
        }
        return .cancel
    }

    private func externalDestination(_ source: URL) -> URL? {
        var destination = source
        for _ in 0..<2 {
            guard let host = destination.host?.lowercased(),
                  ["l.instagram.com", "lm.instagram.com"].contains(host) else { break }
            guard let parts = URLComponents(url: destination, resolvingAgainstBaseURL: false),
                  let value = parts.queryItems?.first(where: { $0.name == "u" })?.value,
                  let target = URL(string: value) else { return nil }
            destination = target
        }
        return NavigationPolicy.decision(for: destination) == .external ? destination : nil
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        guard navigationResponse.isForMainFrame else { return .allow }
        guard let url = navigationResponse.response.url,
              NavigationPolicy.decision(for: url) == .allow else {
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
        isRecovering = false
        isLoading = false
        errorMessage = "Confira sua conexão e tente carregar o Instagram novamente."
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        isRecovering = false
        isLoading = false
        errorMessage = "O conteúdo foi interrompido. Recarregue para continuar."
    }
}
