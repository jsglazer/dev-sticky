import Foundation
import WebKit

/// Serves the editor page and its scripts, styles and fonts from the app bundle through
/// `sticky-app://editor/…` (decision D11). Only files inside the bundle's Editor folder are served;
/// anything else is a 404. With the CSP's `'self'` this is the only place the page can load from.
@MainActor
final class EditorSchemeHandler: NSObject, WKURLSchemeHandler {
    private let root: URL?

    init(root: URL?) {
        self.root = root?.standardizedFileURL
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        guard let requestURL = urlSchemeTask.request.url, let fileURL = resolve(requestURL),
              let data = try? Data(contentsOf: fileURL) else {
            urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let response = HTTPURLResponse(
            url: requestURL,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: [
                "Content-Type": EditorResources.mimeType(for: fileURL),
                "Content-Length": String(data.count),
                "Cache-Control": "no-cache"
            ]
        ) ?? URLResponse(url: requestURL, mimeType: EditorResources.mimeType(for: fileURL), expectedContentLength: data.count, textEncodingName: nil)
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {}

    /// The bundle file for a request, or nil when it would fall outside the Editor folder.
    private func resolve(_ url: URL) -> URL? {
        guard let root, url.scheme == EditorResources.scheme, url.host == EditorResources.host else { return nil }
        let relative = url.path.hasPrefix("/") ? String(url.path.dropFirst()) : url.path
        guard relative.isEmpty == false else { return nil }
        let candidate = root.appendingPathComponent(relative).standardizedFileURL
        guard candidate.path.hasPrefix(root.path + "/") else { return nil }
        return candidate
    }
}
