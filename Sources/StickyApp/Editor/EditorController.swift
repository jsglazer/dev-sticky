import Foundation
import os
import StickyCore
import StickySession
import WebKit
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// The editor of one open note: owns its WKWebView while the note is expanded and on screen, and
/// releases it when the sticky collapses or hides (decision D4). Swift keeps the text: the session
/// is the source of truth, so a released or crashed web view loses nothing (decision D5).
///
/// JS -> Swift messages: `ready`, `change {text}`, `remoteRejected`.
/// Swift -> JS calls go through `callAsyncJavaScript` with arguments (never string-built scripts)
/// and are fire-and-forget: no save path waits on them.
@MainActor
final class EditorController: NSObject, NoteEditorSink, WKNavigationDelegate {
    let session: NoteSession
    private let environment: EditorEnvironment
    private let styles: () -> [StyleSheet]

    private static let logger = Logger(subsystem: "com.jsglazer.devsticky", category: "editor-page")

    private(set) var webView: WKWebView?
    private var isReady = false
    /// Changes whenever a release in progress no longer applies.
    private var releases = 0
    private static let releaseTimeout: TimeInterval = 1

    init(session: NoteSession, environment: EditorEnvironment, styles: @escaping () -> [StyleSheet]) {
        self.session = session
        self.environment = environment
        self.styles = styles
        super.init()
        session.editor = self
    }

    // MARK: - Web view lifetime

    /// The web view to show, created on first use.
    func attach() -> WKWebView {
        releases += 1
        if let webView { return webView }
        let webView = WKWebView(frame: .zero, configuration: environment.configuration)
        webView.navigationDelegate = self
        webView.allowsBackForwardNavigationGestures = false
        #if os(macOS)
        webView.setValue(false, forKey: "drawsBackground")
        webView.allowsMagnification = false
        #else
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.keyboardDismissMode = .interactive
        #endif
        environment.register(self, for: webView)
        self.webView = webView
        isReady = false
        if let url = EditorResources.pageURL { webView.load(URLRequest(url: url)) }
        return webView
    }

    /// Releases the web view once the page has handed over its last keystrokes, which it otherwise
    /// posts up to 150 ms after they were typed. A page that does not answer is released after
    /// `releaseTimeout`. `attach()` before then keeps the web view.
    func release(whenDone: (@MainActor () -> Void)? = nil) {
        guard let webView, isReady else {
            detach()
            whenDone?()
            return
        }
        releases += 1
        let release = releases
        let finish: @MainActor () -> Void = { [self] in
            guard release == releases else { return }
            detach()
            whenDone?()
        }
        // The page posts its text before the call returns, and WebKit delivers both in that order.
        webView.callAsyncJavaScript("window.stickyEditor.flush()", arguments: [:], in: nil, in: .page) { _ in finish() }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.releaseTimeout) { finish() }
    }

    /// Releases the web view now. Text that the page has not posted yet is dropped.
    func detach() {
        releases += 1
        guard let webView else { return }
        environment.unregister(webView)
        webView.navigationDelegate = nil
        webView.stopLoading()
        webView.removeFromSuperview()
        self.webView = nil
        isReady = false
    }

    func focus() {
        call("window.stickyEditor.focus()")
    }

    /// Asks the page to post any unsent text now (on blur of the window). Saves never wait on it.
    func requestFlush() {
        call("window.stickyEditor.flush()")
    }

    // MARK: - Messages from the page

    func handle(_ body: Any) {
        guard let message = body as? [String: Any], let type = message["type"] as? String else { return }
        switch type {
        case "ready":
            isReady = true
            loadDocument()
        case "change":
            if let text = message["text"] as? String { session.editorChanged(body: text) }
        case "remoteRejected":
            session.editorRejectedRemote()
        case "log":
            // errors from the page (it has no visible console in the app)
            Self.logger.error("\(message["message"] as? String ?? "", privacy: .public)")
        default:
            break
        }
    }

    private func loadDocument() {
        refreshStyles()
        call("window.stickyEditor.load(args)", arguments: ["args": ["text": session.body, "editable": true]])
    }

    // MARK: - NoteEditorSink

    func applyRemoteEdit(_ edit: TextEdit, baseText: String) {
        // before `ready` the page loads the session's current body anyway
        guard isReady else { return }
        call("window.stickyEditor.applyRemote(edit)", arguments: [
            "edit": ["from": edit.from, "to": edit.to, "insert": edit.insert, "baseText": baseText]
        ])
    }

    func reload(body: String) {
        guard isReady else { return }
        call("window.stickyEditor.load(args)", arguments: ["args": ["text": body, "editable": true]])
    }

    func attributesChanged(_ attributes: NoteAttributes) {
        refreshStyles()
    }

    /// Re-sends the cascade (profile, global CSS, this note's CSS) and the note colour.
    func refreshStyles() {
        guard isReady else { return }
        let sheets = styles().map { ["id": $0.id, "css": $0.css] }
        call("window.stickyEditor.setStyles(args)", arguments: ["args": ["sheets": sheets]])
        call("window.stickyEditor.setNoteColor(args)", arguments: ["args": ["color": session.attributes.effectiveColor.rawValue]])
    }

    private func call(_ script: String, arguments: [String: Any] = [:]) {
        guard let webView else { return }
        webView.callAsyncJavaScript(script, arguments: arguments, in: nil, in: .page, completionHandler: nil)
    }

    // MARK: - Navigation (decision D11)

    /// Only the editor page itself may load. Every other navigation (a link click) is cancelled, and
    /// web and mail links open in the default browser or mail app.
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.cancel)
            return
        }
        if url.scheme == EditorResources.scheme, url.host == EditorResources.host, navigationAction.navigationType == .other,
           navigationAction.targetFrame?.isMainFrame ?? false, url.path == "/editor.html" {
            decisionHandler(.allow)
            return
        }
        decisionHandler(.cancel)
        if let scheme = url.scheme?.lowercased(), ["http", "https", "mailto"].contains(scheme) {
            Self.openExternally(url)
        }
    }

    /// The web content process died (memory pressure): reload the page; the text comes from Swift.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        isReady = false
        if let url = EditorResources.pageURL { webView.load(URLRequest(url: url)) }
    }

    static func openExternally(_ url: URL) {
        #if os(macOS)
        NSWorkspace.shared.open(url)
        #else
        UIApplication.shared.open(url)
        #endif
    }
}
