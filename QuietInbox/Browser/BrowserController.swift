import SwiftUI
import WebKit

@MainActor
final class BrowserController: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    @Published private(set) var isLoading = false
    @Published private(set) var progress = 0.0
    @Published private(set) var errorMessage: String?
    @Published private(set) var protectionEnabled = false
    @Published private(set) var isSwitchingMode = false
    @Published var notice: String?
    @Published private(set) var allowedFeatures: Set<String> = []
    static let featureKeys: Set<String> = ["homePosts", "stories", "reels", "explore", "profiles"]
    private let featuresKey = "quietInbox.allowedFeatures.v3"


    let webView: WKWebView
    private let policy: RoutePolicy?
    private let filterSource: String?
    private var observations: [NSKeyValueObservation] = []
    private var clearing = false
    private var recoveryAttempted = false
    private let preferenceKey = "quietInbox.messagingProtection.v2"

    private var needsReload = true

    init(loadImmediately: Bool = true) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        var loadedPolicy: RoutePolicy?
        var source: String?
        do {
            let (rules, json) = try RoutePolicy.load()
            guard let scriptURL = Bundle.main.url(forResource: "filter", withExtension: "js") else {
                throw CocoaError(.fileNoSuchFile)
            }
            let engine = try String(contentsOf: scriptURL, encoding: .utf8)
            loadedPolicy = rules
            source = "window.__quietInboxPolicy = \(json);\n" + engine
        } catch {
            // Do not silently browse if required filtering resources are missing.
        }

        policy = loadedPolicy
        filterSource = source
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()

        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = false
        #if DEBUG
        webView.isInspectable = true
        #endif
        observations = [
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] _, change in
                let value = change.newValue ?? 0
                Task { @MainActor [weak self] in self?.progress = value }
            },
            webView.observe(\.isLoading, options: [.new]) { [weak self] _, change in
                let value = change.newValue ?? false
                Task { @MainActor [weak self] in self?.isLoading = value }
            }
        ]
        guard policy != nil, filterSource != nil else {
            errorMessage = "The bundled filtering rules could not be loaded."
            return
        }
        allowedFeatures = Set(UserDefaults.standard.stringArray(forKey: featuresKey) ?? []).intersection(Self.featureKeys)
        updateProtection(UserDefaults.standard.bool(forKey: preferenceKey))
        if loadImmediately { openHome() }
    }

    func prepareToOpen() {
        if needsReload || webView.url == nil { openHome() }
    }

    func resetSession() {
        webView.stopLoading()
        updateProtection(false)
        needsReload = true
    }

    private func updateProtection(_ enabled: Bool) {
        let controller = webView.configuration.userContentController
        controller.removeAllUserScripts()
        if enabled, let filterSource {
            // Serialize only known feature identifiers; no user content is injected.
            let data = (try? JSONEncoder().encode(allowedFeatures.sorted())) ?? Data("[]".utf8)
            let featureJSON = String(decoding: data, as: UTF8.self)
            let configuredSource = "window.__quietInboxFeatures = \(featureJSON);\n" + filterSource
            controller.addUserScript(WKUserScript(
                source: configuredSource, injectionTime: .atDocumentStart, forMainFrameOnly: true
            ))
            protectionEnabled = true
        } else {
            protectionEnabled = false
            isSwitchingMode = false
        }
        UserDefaults.standard.set(protectionEnabled, forKey: preferenceKey)
    }

    func applyFeatures(_ selected: Set<String>) {
        guard !clearing else { return }
        let sanitized = selected.intersection(Self.featureKeys)
        guard sanitized != allowedFeatures else { return }
        allowedFeatures = sanitized
        UserDefaults.standard.set(sanitized.sorted(), forKey: featuresKey)
        if protectionEnabled {
            updateProtection(true)
            needsReload = true
        }
    }

    // Explicit confirmation avoids guessing whether a login challenge has completed.
    func enableMessagingMode() {
        guard !clearing, policy != nil, filterSource != nil else { return }
        updateProtection(true)
        needsReload = true
    }

    func signInMode() {
        guard !clearing, policy != nil else { return }
        updateProtection(false)
        needsReload = true
    }

    func openHome() {
        guard let policy else { return }
        openDestination(policy.home)
    }

    func openInbox() {
        guard let policy else { return }
        openDestination(policy.inbox)
    }

    private func openDestination(_ url: URL) {
        guard !clearing else { return }
        needsReload = false
        recoveryAttempted = false
        errorMessage = nil
        notice = nil
        isSwitchingMode = protectionEnabled
        webView.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData))
    }

    private func recoverHome() {
        guard let policy else { return }
        if recoveryAttempted {
            errorMessage = "Instagram could not open Home. Return to sign-in mode if necessary, then retry."
            isSwitchingMode = false
            return
        }
        recoveryAttempted = true
        webView.load(URLRequest(url: policy.home, cachePolicy: .reloadIgnoringLocalCacheData))
    }

    func openFeature(_ feature: String, username: String = "") {
        guard !clearing, protectionEnabled, let policy else { return }
        let path: String
        switch feature {
        case "homePosts", "stories": path = "/"
        case "reels": path = "/reels/"
        case "explore": path = "/explore/"
        case "profiles":
            let name = username.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "^@", with: "", options: .regularExpression)
            guard name.range(of: #"^[A-Za-z0-9._]{1,30}$"#, options: .regularExpression) != nil,
                  !policy.reservedProfiles.contains(name.lowercased()), name != ".", name != ".." else {
                notice = "Enter a valid Instagram username."
                return
            }
            path = "/" + name + "/"
        default: return
        }
        guard allowedFeatures.contains(feature),
              let url = URL(string: "https://www.instagram.com" + path),
              policy.decision(for: url, features: allowedFeatures) == .content else { return }
        errorMessage = nil
        notice = nil
        webView.load(URLRequest(url: url))
    }

    func reload() {
        guard !clearing, policy != nil else { return }
        errorMessage = nil
        if webView.url == nil { openHome() } else { webView.reload() }
    }

    func clearWebsiteData() {
        guard !clearing, policy != nil else { return }
        clearing = true
        updateProtection(false)
        webView.stopLoading()
        webView.configuration.websiteDataStore.removeData(
            ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast
        ) { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.clearing = false
                self.openHome()
            }
        }
    }

    private func trusted(_ url: URL, _ policy: RoutePolicy) -> Bool {
        url.scheme?.lowercased() == "https" &&
        url.host.map { policy.hosts.contains($0.lowercased()) } == true &&
        url.user == nil && url.password == nil &&
        (url.port == nil || url.port == 443)
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard !clearing, let policy, let url = action.request.url else {
            decisionHandler(.cancel)
            return
        }
        if let frame = action.targetFrame, !frame.isMainFrame {
            decisionHandler(.allow)
            return
        }
        guard trusted(url, policy) else {
            decisionHandler(.cancel)
            notice = "External navigation is blocked."
            return
        }

        if protectionEnabled {
            switch policy.decision(for: url, features: allowedFeatures) {
            case .authentication:
                // Removing injected scripts affects the next document, not the current one.
                // Permit the authentication load without filtering it.
                updateProtection(false)
                notice = "Sign in, then enable filters in Blocking."
            case .messaging, .content:
                break
            case .restricted:
                decisionHandler(.cancel)
                notice = "This feature is blocked by your filters."
                // A blocked landing must never strand the user on a feed.
                if webView.url.map({ policy.decision(for: $0, features: allowedFeatures) == .restricted }) ?? true {
                    recoverHome()
                }
                return
            }
        }

        if action.targetFrame == nil {
            decisionHandler(.cancel)
            webView.load(action.request)
        } else {
            decisionHandler(.allow)
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        errorMessage = nil
        if protectionEnabled, let policy, let url = webView.url {
            switch policy.decision(for: url, features: allowedFeatures) {
            case .authentication:
                updateProtection(false)
                webView.reload()
            case .restricted:
                recoverHome()
            case .messaging, .content:
                isSwitchingMode = false
                recoveryAttempted = false
            }
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) { handle(error) }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!,
                 withError error: Error) { handle(error) }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        errorMessage = "The browser process stopped. Reopen Instagram to continue."
    }

    private func handle(_ error: Error) {
        let nsError = error as NSError
        guard !clearing else { return }
        if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorCancelled { return }
        #if DEBUG
        print("[Browser] Error: \(nsError.domain) \(nsError.code)")
        #endif
        errorMessage = "Check your connection and try again. Error code: \(nsError.code)."
    }
}
