import SwiftUI
import WebKit

@MainActor
final class YouTubeController: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    @Published private(set) var blockShorts: Bool
    @Published private(set) var blockRecommendations: Bool
    @Published private(set) var errorMessage: String?
    @Published private(set) var isLoading = false
    @Published var notice: String?

    let webView: WKWebView
    private let script: String?
    private var observation: NSKeyValueObservation?
    private let home = URL(string: "https://m.youtube.com/")!
    private let hosts: Set<String> = ["youtube.com", "www.youtube.com", "m.youtube.com", "accounts.google.com"]

    private var needsReload = true

    init(loadImmediately: Bool = true) {
        let prefs = UserDefaults.standard
        blockShorts = prefs.object(forKey: "quietInbox.youtube.blockShorts") as? Bool ?? true
        blockRecommendations = prefs.object(forKey: "quietInbox.youtube.blockRecommendations") as? Bool ?? true
        script = Bundle.main.url(forResource: "youtube-filter", withExtension: "js").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.allowsInlineMediaPlayback = true
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.allowsBackForwardNavigationGestures = true
        webView.navigationDelegate = self
        webView.uiDelegate = self
        #if DEBUG
        webView.isInspectable = true
        #endif
        observation = webView.observe(\.isLoading, options: [.new]) { [weak self] _, change in
            let value = change.newValue ?? false
            Task { @MainActor [weak self] in self?.isLoading = value }
        }
        configure()
        if loadImmediately { openHome() }
    }

    func prepareToOpen() {
        if needsReload || webView.url == nil { openHome() }
    }

    func resetSession() {
        webView.stopLoading()
        needsReload = true
    }

    private func configure() {
        let controller = webView.configuration.userContentController
        controller.removeAllUserScripts()
        guard let script else { return }
        let source = "window.__quietYouTube = {shorts: \(blockShorts), recommendations: \(blockRecommendations)};\n" + script
        controller.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    }

    func setFilters(shorts: Bool, recommendations: Bool) {
        blockShorts = shorts
        blockRecommendations = recommendations
        UserDefaults.standard.set(shorts, forKey: "quietInbox.youtube.blockShorts")
        UserDefaults.standard.set(recommendations, forKey: "quietInbox.youtube.blockRecommendations")
        configure()
        needsReload = true
    }

    func openHome() {
        guard script != nil else { errorMessage = "The bundled YouTube filter is missing."; return }
        needsReload = false
        errorMessage = nil
        notice = nil
        webView.load(URLRequest(url: home))
    }

    func search(_ query: String) {
        guard script != nil, !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        var components = URLComponents(string: "https://m.youtube.com/results")!
        components.queryItems = [URLQueryItem(name: "search_query", value: query)]
        if let url = components.url { errorMessage = nil; notice = nil; webView.load(URLRequest(url: url)) }
    }

    func back() { if webView.canGoBack { webView.goBack() } else { openHome() } }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let frame = action.targetFrame, !frame.isMainFrame { decisionHandler(.allow); return }
        guard let url = action.request.url, url.scheme == "https",
              let host = url.host?.lowercased(), hosts.contains(host),
              url.user == nil, url.password == nil, url.port == nil || url.port == 443 else {
            decisionHandler(.cancel); notice = "External navigation is blocked."; return
        }
        let path = (url.path.removingPercentEncoding ?? url.path).lowercased()
        if blockShorts && (path == "/shorts" || path.hasPrefix("/shorts/")) && host != "accounts.google.com" {
            decisionHandler(.cancel); notice = "Shorts are blocked."; return
        }
        if action.targetFrame == nil { decisionHandler(.cancel); webView.load(action.request) }
        else { decisionHandler(.allow) }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { errorMessage = nil }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { handle(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { handle(error) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { errorMessage = "The browser stopped. Try again." }
    private func handle(_ error: Error) {
        let error = error as NSError
        guard error.domain != NSURLErrorDomain || error.code != NSURLErrorCancelled else { return }
        errorMessage = "Unable to load YouTube. Check your connection and try again."
    }
}
