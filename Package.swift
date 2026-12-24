// swift-tools-version: 6.0
// dev-sticky — Markdown stickies with inline math for macOS, iPhone and iPad.
// Targeted toolchain: Swift 6.4.2 / Xcode 27.2; deployment targets macOS 14, iOS 17 (decision D14).
import PackageDescription

let package = Package(
    name: "DevSticky",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        // Pure core: note model, frontmatter, merge, window geometry, style cascade. No AppKit, UIKit,
        // SwiftUI, WebKit or CloudKit, and no file or network I/O.
        .library(name: "StickyCore", targets: ["StickyCore"]),
        // Foundation-only data path: the coordinated file store, per-note sessions, layout store and
        // style sync. Tested on temp folders with injected fakes.
        .library(name: "StickySession", targets: ["StickySession"]),
        // The OS shell (SwiftUI + AppKit/UIKit + WebKit). The Xcode project (project.yml) builds the
        // macOS and iOS apps from these sources; `swift build` compiles it for macOS.
        .executable(name: "StickyApp", targets: ["StickyApp"])
    ],
    dependencies: [
        // DevStyle (https://github.com/jsglazer/devstyle) is the only external Swift dependency (D12).
        .package(url: "https://github.com/jsglazer/devstyle", exact: "1.0.10")
    ],
    targets: [
        .target(
            name: "StickyCore",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "StickySession",
            dependencies: ["StickyCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .executableTarget(
            name: "StickyApp",
            dependencies: [
                "StickyCore",
                "StickySession",
                .product(name: "DevStyleKit", package: "devstyle")
            ],
            exclude: ["Assets.xcassets"], // the app icon: only the Xcode apps use it
            resources: [
                // The editor page, its bundle and KaTeX, copied with their folder structure.
                .copy("Resources/Editor")
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "StickyCoreTests",
            dependencies: ["StickyCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "StickySessionTests",
            dependencies: ["StickySession", "StickyCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
