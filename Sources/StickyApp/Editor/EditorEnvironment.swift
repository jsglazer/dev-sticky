import Foundation
import os
import WebKit

/// The one web view configuration every sticky's editor shares (decision D4): one bundled-resource
/// scheme handler, one content rule list blocking all network loads, one message router. Each
/// WKWebView gets a copy of the configuration, and the copies share the user content controller,
/// so the router and rule list are added once.
@MainActor
final class EditorEnvironment {
    static let messageName = "sticky"

    /// Blocks every http(s), ws(s) and ftp load from the editor page (decision D11). The page's CSP
    /// (`default-src 'none'`) blocks them as well; this list also covers anything the CSP misses.
    static let blockNetworkRules = """
    [
      {"trigger": {"url-filter": "^https?:"}, "action": {"type": "block"}},
      {"trigger": {"url-filter": "^wss?:"}, "action": {"type": "block"}},
      {"trigger": {"url-filter": "^ftp:"}, "action": {"type": "block"}}
    ]
    """

    let configuration: WKWebViewConfiguration
    private let router = MessageRouter()
    private let logger = Logger(subsystem: "com.jsglazer.devsticky", category: "editor")
    private(set) var rulesInstalled = false

    init() {
        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(EditorSchemeHandler(root: EditorResources.directory), forURLScheme: EditorResources.scheme)
        configuration.userContentController.add(router, name: Self.messageName)
        configuration.websiteDataStore = .nonPersistent()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        #if os(iOS)
        configuration.dataDetectorTypes = []
        #endif
        self.configuration = configuration
    }

    /// Compiles and installs the network-blocking rule list. Call once at launch, before any
    /// editor loads its page.
    func prepare() async {
        guard rulesInstalled == false else { return }
        do {
            let list = try await WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: "devsticky-block-network",
                encodedContentRuleList: Self.blockNetworkRules
            )
            if let list {
                configuration.userContentController.add(list)
                rulesInstalled = true
            }
        } catch {
            // The CSP still blocks remote loads; record the failure for the build manifest check.
            logger.error("content rule list failed to compile: \(error.localizedDescription, privacy: .public)")
        }
    }

    func register(_ controller: EditorController, for webView: WKWebView) {
        router.controllers[ObjectIdentifier(webView)] = WeakController(controller)
    }

    func unregister(_ webView: WKWebView) {
        router.controllers[ObjectIdentifier(webView)] = nil
    }
}

private struct WeakController {
    weak var value: EditorController?
    init(_ value: EditorController) { self.value = value }
}

/// Routes `window.webkit.messageHandlers.sticky` messages to the editor controller of the web view
/// that sent them. Holds controllers weakly, so the shared content controller never retains one.
@MainActor
private final class MessageRouter: NSObject, WKScriptMessageHandler {
    var controllers: [ObjectIdentifier: WeakController] = [:]

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let webView = message.webView, let controller = controllers[ObjectIdentifier(webView)]?.value else { return }
        controller.handle(message.body)
    }
}
