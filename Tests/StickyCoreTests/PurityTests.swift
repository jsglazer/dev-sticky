import Foundation
import Testing

/// Reviewer criterion, checked mechanically too: the pure core imports no AppKit, UIKit, SwiftUI,
/// WebKit or CloudKit, and the session module stays Foundation-only.
@Suite("Module purity")
struct PurityTests {
    static let forbidden = ["AppKit", "UIKit", "SwiftUI", "WebKit", "CloudKit", "Carbon", "DevStyleKit"]

    static func sources(_ module: String) throws -> [URL] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let folder = root.appendingPathComponent("Sources/\(module)")
        let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
        return (enumerator?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "swift" }
    }

    @Test("core and session import none of the UI or cloud frameworks", arguments: ["StickyCore", "StickySession"])
    func imports(module: String) throws {
        let files = try Self.sources(module)
        #expect(files.isEmpty == false)
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for name in Self.forbidden {
                #expect(text.contains("import \(name)") == false, "\(file.lastPathComponent) imports \(name)")
            }
        }
    }
}
