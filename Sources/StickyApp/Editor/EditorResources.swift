import Foundation

/// Where the editor page (editor.html, the CodeMirror/KaTeX bundle, KaTeX fonts) lives. The files
/// are built by `editor-src` (`npm run build`) and committed; Xcode and SwiftPM only copy them.
enum EditorResources {
    static let scheme = "sticky-app"
    static let host = "editor"
    static let pageURL = URL(string: "\(scheme)://\(host)/editor.html")

    static var directory: URL? {
        #if SWIFT_PACKAGE
        Bundle.module.url(forResource: "Editor", withExtension: nil)
        #else
        Bundle.main.url(forResource: "Editor", withExtension: nil)
        #endif
    }

    static func mimeType(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "html": "text/html"
        case "js": "text/javascript"
        case "css": "text/css"
        case "woff2": "font/woff2"
        case "woff": "font/woff"
        case "ttf": "font/ttf"
        case "svg": "image/svg+xml"
        case "png": "image/png"
        default: "application/octet-stream"
        }
    }
}
