import Foundation
import Testing
@testable import StickyCore

@Suite("Restored window geometry")
struct GeometryTests {
    // AppKit-style coordinates: the main screen at the origin, a second display to its right.
    let main = Rect(x: 0, y: 0, width: 1440, height: 875)
    let external = Rect(x: 1440, y: -200, width: 2560, height: 1415)

    @Test("a frame already on a screen is unchanged")
    func unchanged() {
        let frame = Rect(x: 100, y: 100, width: 260, height: 240)
        #expect(WindowGeometry.fit(frame, screens: [main, external]) == frame)
    }

    @Test("a frame from a disconnected display moves fully onto the main screen")
    func disconnected() {
        let onExternal = Rect(x: 3000, y: 500, width: 300, height: 300)
        let fitted = WindowGeometry.fit(onExternal, screens: [main])
        #expect(main.contains(fitted))
        #expect(fitted.width == 300 && fitted.height == 300)
    }

    @Test("a frame straddling two screens lands fully on the one it overlaps most")
    func straddling() {
        let frame = Rect(x: 1340, y: 300, width: 300, height: 200)
        let fitted = WindowGeometry.fit(frame, screens: [main, external])
        #expect(external.contains(fitted))
    }

    @Test("after a resolution change a large frame shrinks to fit")
    func resolutionChange() {
        let small = Rect(x: 0, y: 0, width: 1024, height: 640)
        let frame = Rect(x: 900, y: 500, width: 1200, height: 900)
        let fitted = WindowGeometry.fit(frame, screens: [small])
        #expect(small.contains(fitted))
        #expect(fitted.width == 1024 && fitted.height == 640)
    }

    @Test("every saved frame lands fully on a visible screen", arguments: [
        Rect(x: -5000, y: -5000, width: 200, height: 200),
        Rect(x: 1430, y: 860, width: 260, height: 240),
        Rect(x: 4000, y: 1300, width: 260, height: 240),
        Rect(x: 0, y: 0, width: 10, height: 10),
        Rect(x: 200, y: 200, width: 99999, height: 99999)
    ])
    func alwaysVisible(frame: Rect) {
        let screens = [main, external]
        let fitted = WindowGeometry.fit(frame, screens: screens)
        #expect(screens.contains { $0.contains(fitted) })
        #expect(fitted.width >= WindowGeometry.minimumSize.width || fitted.width == screens.map(\.width).min())
    }

    @Test("with no screens the frame is returned as is")
    func noScreens() {
        let frame = Rect(x: 1, y: 2, width: 3, height: 4)
        #expect(WindowGeometry.fit(frame, screens: []) == frame)
    }

    @Test("new stickies cascade and stay on screen")
    func cascade() {
        let first = WindowGeometry.cascadeFrame(index: 0, screen: main)
        let second = WindowGeometry.cascadeFrame(index: 1, screen: main)
        #expect(second.x > first.x && second.y < first.y)
        for index in 0 ..< 200 { #expect(main.contains(WindowGeometry.cascadeFrame(index: index, screen: main))) }
    }
}

@Suite("Show/Hide All")
struct VisibilityToggleTests {
    let a = NoteID("a.md"), b = NoteID("b.md"), c = NoteID("c.md")

    @Test("hide all, then show the same stickies")
    func hideThenShow() {
        var toggle = VisibilityToggle()
        #expect(toggle.toggle(visible: [a, b], open: [a, b, c]) == .hide([a, b]))
        #expect(toggle.isHidingAll)
        #expect(toggle.toggle(visible: [], open: [a, b, c]) == .show([a, b]))
        #expect(toggle.isHidingAll == false)
    }

    @Test("a sticky closed while hidden is not shown again")
    func closedWhileHidden() {
        var toggle = VisibilityToggle()
        _ = toggle.toggle(visible: [a, b], open: [a, b])
        #expect(toggle.toggle(visible: [], open: [b]) == .show([b]))
    }

    @Test("hiding again after one sticky was opened keeps the rest remembered")
    func hideAgain() {
        var toggle = VisibilityToggle()
        _ = toggle.toggle(visible: [a, b], open: [a, b, c])
        toggle.didShow(c)
        #expect(toggle.toggle(visible: [c], open: [a, b, c]) == .hide([c]))
        #expect(toggle.toggle(visible: [], open: [a, b, c]) == .show([a, b, c]))
    }

    @Test("with nothing remembered, show all shows every open sticky; with none open, nothing")
    func showAllOpen() {
        var toggle = VisibilityToggle()
        #expect(toggle.toggle(visible: [], open: [c]) == .show([c]))
        #expect(toggle.toggle(visible: [], open: []) == VisibilityToggle.Action.none)
    }
}

@Suite("Per-device layout")
struct LayoutStateTests {
    @Test("layout round-trips through JSON and prunes deleted notes")
    func codable() throws {
        var state = LayoutState()
        state[NoteID("a.md")] = NoteLayout(frame: Rect(x: 1, y: 2, width: 3, height: 4), isCollapsed: true, floatsOnTop: true, isTranslucent: true)
        state[NoteID("b.md")] = NoteLayout()
        let data = try JSONEncoder().encode(state)
        var decoded = try JSONDecoder().decode(LayoutState.self, from: data)
        #expect(decoded == state)
        decoded.prune(keeping: [NoteID("a.md")])
        #expect(decoded.notes.keys.sorted() == ["a.md"])
    }
}

@Suite("Collapse and expand geometry")
struct CollapseGeometryTests {
    @Test("collapsing keeps the width and pins the title bar to the top edge")
    func collapseKeepsWidth() {
        let expanded = Rect(x: 100, y: 300, width: 260, height: 240)
        let bar = WindowGeometry.collapsedFrame(expanded: expanded, titleHeight: 22)
        #expect(bar == Rect(x: 100, y: 518, width: 260, height: 22))
        #expect(bar.maxY == expanded.maxY)
    }

    @Test("a collapsed bar is never narrower than the minimum, so it stays visible")
    func collapseNeverZeroWidth() {
        let degenerate = Rect(x: 697, y: 1278, width: 0, height: 240)
        let bar = WindowGeometry.collapsedFrame(expanded: degenerate, titleHeight: 22)
        #expect(bar.width == WindowGeometry.minimumSize.width)
    }

    @Test("expanding restores the saved size hanging down from the bar")
    func expandRestoresSize() {
        let expanded = Rect(x: 100, y: 300, width: 260, height: 240)
        let movedBar = Rect(x: 400, y: 600, width: 260, height: 22)
        let frame = WindowGeometry.expandedFrame(bar: movedBar, expanded: expanded)
        #expect(frame == Rect(x: 400, y: 382, width: 260, height: 240))
    }

    @Test("expanding a zero-width saved frame comes back at least the minimum size")
    func expandRepairsDegenerate() {
        let bar = Rect(x: 419, y: 1658, width: 0, height: 22)
        let frame = WindowGeometry.expandedFrame(bar: bar, expanded: Rect(x: 419, y: 1108, width: 0, height: 572))
        #expect(frame.width == WindowGeometry.minimumSize.width)
        #expect(frame.height == 572)
        #expect(frame.maxY == bar.maxY)
    }
}
