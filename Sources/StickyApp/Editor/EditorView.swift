import SwiftUI
import WebKit

/// Hosts a note's editor web view in SwiftUI. The web view belongs to the `EditorController` (which
/// creates and releases it); this view only places it.
#if os(macOS)
struct EditorView: NSViewRepresentable {
    let controller: EditorController

    func makeNSView(context: Context) -> NSView {
        let container = NSView()
        place(in: container)
        return container
    }

    func updateNSView(_ container: NSView, context: Context) {
        place(in: container)
    }

    private func place(in container: NSView) {
        let webView = controller.attach()
        guard webView.superview !== container else { return }
        webView.removeFromSuperview()
        webView.frame = container.bounds
        webView.autoresizingMask = [.width, .height]
        container.addSubview(webView)
    }
}
#else
struct EditorView: UIViewRepresentable {
    let controller: EditorController

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .clear
        place(in: container)
        return container
    }

    func updateUIView(_ container: UIView, context: Context) {
        place(in: container)
    }

    private func place(in container: UIView) {
        let webView = controller.attach()
        guard webView.superview !== container else { return }
        webView.removeFromSuperview()
        webView.frame = container.bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(webView)
    }
}
#endif
