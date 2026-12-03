import Testing
import CoreGraphics
import AppKit
@testable import SnipLite

/// Hit testing, handles and the rules for sizes and colors of the drawings.
struct AnnotationTests {
    let red = Palette.colors[0]

    @Test func arrowHitAndEnds() {
        var a = Annotation(tool: .arrow, color: red, width: 4, points: [CGPoint(x: 10, y: 10), CGPoint(x: 110, y: 10)])
        #expect(a.hit(CGPoint(x: 60, y: 13)))
        #expect(!a.hit(CGPoint(x: 60, y: 30)))
        #expect(a.handlePoints.count == 2)
        a.moveHandle(1, to: CGPoint(x: 200, y: 50))
        #expect(a.points[1] == CGPoint(x: 200, y: 50))
    }

    @Test func rectangleBorderAndCorners() {
        var a = Annotation(tool: .rect, color: red, width: 4, points: [CGPoint(x: 100, y: 100), CGPoint(x: 200, y: 160)])
        #expect(a.hit(CGPoint(x: 101, y: 130)))           // on the border
        #expect(!a.hit(CGPoint(x: 150, y: 130)))          // inside: not the shape
        a.moveHandle(2, to: CGPoint(x: 300, y: 300))      // bottom right; top left stays
        #expect(CGRect(a.points[0], a.points[1]) == CGRect(x: 100, y: 100, width: 200, height: 200))
    }

    @Test func ellipseOutline() {
        let a = Annotation(tool: .ellipse, color: red, width: 4, points: [.zero, CGPoint(x: 100, y: 50)])
        #expect(a.hit(CGPoint(x: 50, y: 1)))
        #expect(!a.hit(CGPoint(x: 50, y: 25)))
    }

    @Test func hideRules() {
        let box = Annotation(tool: .mosaic, color: red, width: 4, mosaicMode: .rect, points: [.zero, CGPoint(x: 100, y: 30)])
        #expect(box.hit(CGPoint(x: 50, y: 15)))
        #expect(!box.hasWidth && !box.hasColor)
        let colorBox = Annotation(tool: .mosaic, color: red, width: 4, mosaicMode: .rect, solid: true, points: [.zero, CGPoint(x: 10, y: 10)])
        #expect(!colorBox.hasWidth && colorBox.hasColor)
        let brush = Annotation(tool: .mosaic, color: red, width: 4, mosaicMode: .brush, points: [.zero, CGPoint(x: 100, y: 0)])
        #expect(brush.hasWidth && !brush.hasColor && brush.handlePoints.isEmpty)
        #expect(Annotation.mosaicBlock(box: CGRect(x: 0, y: 0, width: 300, height: 30)) == 8)
        #expect(Annotation.mosaicBlock(box: CGRect(x: 0, y: 0, width: 300, height: 300)) == 20)
    }

    @Test func penHit() {
        let a = Annotation(tool: .pen, color: red, width: 2, points: [.zero, CGPoint(x: 50, y: 50), CGPoint(x: 100, y: 0)])
        #expect(a.hit(CGPoint(x: 26, y: 24)))
        #expect(!a.hit(CGPoint(x: 50, y: 0)))
    }

    @Test func textAndNumber() {
        let t = Annotation(tool: .text, color: red, width: 4, points: [CGPoint(x: 10, y: 10)], text: "Hello")
        #expect(t.hit(CGPoint(x: 20, y: 18)))
        #expect(t.textHandles.count == 4 && t.handlePoints.isEmpty)
        let n = Annotation(tool: .number, color: red, width: 4, points: [CGPoint(x: 50, y: 50)], number: 1)
        #expect(n.hit(CGPoint(x: 55, y: 52)))
    }

    @Test func textScalesFromACorner() {
        let orig = Annotation(tool: .text, color: red, width: 4, points: [CGPoint(x: 100, y: 100)], text: "Hello")
        let hs = orig.textHandles
        var a = orig
        // drag the bottom right corner down to double the height: the top left corner stays
        let target = CGPoint(x: hs[2].x + 50, y: hs[0].y + (hs[2].y - hs[0].y - 2 * Annotation.textPad) * 2 + 2 * Annotation.textPad)
        a.scaleText(corner: 2, to: target, from: orig)
        #expect(a.fontSize > orig.fontSize * 1.8)
        #expect(abs(a.textHandles[0].x - hs[0].x) < 0.5 && abs(a.textHandles[0].y - hs[0].y) < 0.5)
        // the top left corner, dragged far: capped at the largest text size
        var b = orig
        b.scaleText(corner: 0, to: CGPoint(x: -5000, y: -5000), from: orig)
        #expect(b.width == Annotation.maxWidth(.text))
    }

    @Test func limitsPerTool() {
        #expect(Annotation.maxWidth(.text) == 24 && Annotation.fontSize(for: 24) <= 72)
        #expect(Annotation.maxWidth(.number) == 20)
        #expect(Annotation.maxWidth(.line) == 40)
    }

    @Test func movingKeepsShape() {
        var a = Annotation(tool: .line, color: red, width: 2, points: [.zero, CGPoint(x: 10, y: 20)])
        a.offset(5, -3)
        #expect(a.points == [CGPoint(x: 5, y: -3), CGPoint(x: 15, y: 17)])
    }
}

/// Recognized text into lines and columns.
struct OCRLayoutTests {
    @Test func linesAndColumns() {
        let items: [(CGRect, String)] = [
            (CGRect(x: 0, y: 0, width: 40, height: 10), "Name"), (CGRect(x: 200, y: 0, width: 30, height: 10), "Qty"),
            (CGRect(x: 0, y: 20, width: 40, height: 10), "Apple"), (CGRect(x: 200, y: 21, width: 10, height: 10), "3"),
        ]
        let t = OCR.layout(items)
        #expect(t.plain == "Name\tQty\nApple\t3")
        #expect(t.markdown?.contains("| Name | Qty |") == true)
    }

    @Test func wordsOnOneLineJoin() {
        let t = OCR.layout([(CGRect(x: 0, y: 0, width: 40, height: 10), "Hello"), (CGRect(x: 45, y: 0, width: 40, height: 10), "world")])
        #expect(t.plain == "Hello world")
        #expect(t.markdown == nil)
    }
}

/// A text typed in several colors keeps them.
struct TextColorTests {
    @Test func runsRoundTrip() {
        let red = Palette.colors[0], blue = Palette.colors[4]
        let s = NSMutableAttributedString(string: "Hello world", attributes: [.foregroundColor: red])
        s.addAttribute(.foregroundColor, value: blue, range: NSRange(location: 6, length: 5))
        let (base, runs) = Annotation.colors(of: s, default: red)
        #expect(base == red)
        #expect(runs == [Annotation.ColorRun(location: 6, length: 5, color: blue)])
        var a = Annotation(tool: .text, color: base, width: 4, points: [.zero], text: "Hello world")
        a.colorRuns = runs
        let t = a.attributedText
        #expect((t.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor) == red)
        #expect((t.attribute(.foregroundColor, at: 8, effectiveRange: nil) as? NSColor) == blue)
    }
}

/// Freehand strokes scale from a corner.
struct StrokeTests {
    @Test func scaleFromCorner() {
        let orig = Annotation(tool: .pen, color: Palette.colors[0], width: 2,
                              points: [CGPoint(x: 100, y: 100), CGPoint(x: 150, y: 120), CGPoint(x: 200, y: 160)])
        let hs = orig.strokeHandles
        #expect(hs.count == 4)
        var a = orig
        // the bottom right corner moved by the stroke's own size (100 x 60): the stroke doubles,
        // the top left corner stays
        let target = CGPoint(x: hs[2].x + 100, y: hs[2].y + 60)
        a.scaleStroke(corner: 2, to: target, from: orig)
        #expect(abs(a.strokeHandles[0].x - hs[0].x) < 1.5 && abs(a.strokeHandles[0].y - hs[0].y) < 1.5)
        #expect(abs((a.points[2].x - a.points[0].x) - 200) < 0.5)
        #expect(a.width == orig.width)
    }
}

/// Numbers scale from a corner.
struct NumberTests {
    @Test func scaleFromCorner() {
        let orig = Annotation(tool: .number, color: Palette.colors[0], width: 3, points: [CGPoint(x: 100, y: 100)], number: 1)
        let hs = orig.numberHandles
        var a = orig
        a.scaleNumber(corner: 2, to: CGPoint(x: hs[2].x + 20, y: hs[2].y + 20), from: orig)
        #expect(a.width > orig.width)
        #expect(abs(a.numberHandles[0].x - hs[0].x) < 0.5 && abs(a.numberHandles[0].y - hs[0].y) < 0.5)
    }
}

/// Solid, dashed and dotted lines: their dashes grow with the width; a dashed arrow keeps a solid head.
@Suite struct LineStyleTests {
    @Test func dashesFollowTheWidth() {
        #expect(LineStyle.solid.dashes(3).isEmpty)
        #expect(LineStyle.dashed.dashes(2) == [9, 7])
        #expect(LineStyle.dotted.dashes(4) == [0, 9])
        #expect(LineStyle.dashDot.dashes(2) == [9, 5.5, 0, 5.5])
        #expect(LineStyle.dashed.dashes(8)[0] > LineStyle.dashed.dashes(2)[0])
    }

    @Test func onlyShapesAndThePenHaveOne() {
        #expect(Tool.allCases.filter(\.hasLineStyle) == [.rect, .ellipse, .line, .arrow, .pen])
    }

    @Test func theToolbarOrderPutsTextAfterTheMarker() {
        #expect(Tool.allCases == [.rect, .ellipse, .line, .arrow, .pen, .marker, .text, .mosaic, .number])
    }

    @Test func aDashedArrowHasAHeadAndAShaftThatMeetIt() throws {
        let (end, head) = try #require(Annotation.arrowHead(from: .zero, to: CGPoint(x: 100, y: 0), width: 4))
        #expect(end.y == 0 && end.x > 80 && end.x < 100)
        #expect(head.contains(CGPoint(x: 98, y: 0)))
        #expect(!head.contains(CGPoint(x: 50, y: 0)))
        #expect(Annotation.arrowHead(from: .zero, to: CGPoint(x: 0.5, y: 0), width: 4) == nil)
    }

    @Test func aDashedDrawingStillGetsHit() {
        let a = Annotation(tool: .rect, color: Palette.colors[0], width: 3, lineStyle: .dotted, points: [.zero, CGPoint(x: 100, y: 60)])
        #expect(a.hit(CGPoint(x: 0, y: 30)))
        #expect(!a.hit(CGPoint(x: 50, y: 30)))
    }
}

/// The colors at hand, and the color kept between captures.
@Suite struct ColorTests {
    @Test func nineColorsLightOnesKnown() {
        #expect(Palette.colors.count == 9)
        #expect(Palette.isLight(.white) && Palette.isLight(Palette.color(0xFDD835)))
        #expect(!Palette.isLight(.black) && !Palette.isLight(Palette.color(0xE53935)) && !Palette.isLight(Palette.color(0x1E88E5)))
        #expect(!Palette.isLight(Palette.color(0xFB8C00)) && !Palette.isLight(Palette.color(0x00ACC1)))   // white numbers, as before
    }

    @Test func theColorChosenBeforeIsKeptAndAnyColorIsRemembered() {
        let d = UserDefaults.standard
        let saved = (d.object(forKey: "color"), d.object(forKey: "colorIndex"))
        defer { d.set(saved.0, forKey: "color"); d.set(saved.1, forKey: "colorIndex") }
        d.removeObject(forKey: "color")
        d.set(4, forKey: "colorIndex")                      // blue, in the eight colors before
        #expect(Prefs.shared.color.hexString == "#1E88E5")
        Prefs.shared.color = NSColor(srgbRed: 0.2, green: 0.4, blue: 0.6, alpha: 1)
        #expect(Prefs.shared.color.hexString == "#336699")
    }

    @Test func eachToolKeepsItsOwnColorStartingFromTheSharedOne() {
        let d = UserDefaults.standard
        let keys = ["color", "color.pen", "color.marker"]
        let saved = keys.map { d.object(forKey: $0) }
        defer { for (k, v) in zip(keys, saved) { d.set(v, forKey: k) } }
        d.set("E53935", forKey: "color"); d.removeObject(forKey: "color.pen"); d.removeObject(forKey: "color.marker")
        #expect(Prefs.shared.color(for: .pen).hexString == "#E53935")       // the color shared before
        Prefs.shared.setColor(Palette.color(0xFDD835), for: .marker)
        #expect(Prefs.shared.color(for: .marker).hexString == "#FDD835")
        #expect(Prefs.shared.color(for: .pen).hexString == "#E53935")       // the pen's not changed
    }
}

/// A wheel notch, as the system sends it.
@MainActor private func notch(_ n: Int32) throws -> NSEvent {
    let cg = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: n, wheel2: 0, wheel3: 0))
    return try #require(NSEvent(cgEvent: cg))
}

/// The wheel over the size slider: 1 a notch while thin, 2 from 10 on, within its range.
@MainActor @Test func theWheelChangesTheSize() throws {
    let s = SizeSlider(frame: NSRect(x: 0, y: 0, width: 74, height: 28))
    s.maxValue = 40
    s.value = 9
    let up: Int32 = try { var w = WheelSteps(); return w.steps(try notch(1), every: 8) > 0 ? 1 : -1 }()
    s.scrollWheel(with: try notch(up)); #expect(s.value == 10)
    s.scrollWheel(with: try notch(up)); #expect(s.value == 12)
    s.scrollWheel(with: try notch(-up)); #expect(s.value == 10)
    for _ in 0..<30 { s.scrollWheel(with: try notch(up)) }
    #expect(s.value == 40)
    for _ in 0..<60 { s.scrollWheel(with: try notch(-up)) }
    #expect(s.value == 1)
}

/// The wheel over the opacity slider: a notch is 5 %, within 10 % and 100 %.
@MainActor @Test func theWheelChangesTheOpacity() throws {
    let s = OpacitySlider(frame: NSRect(x: 0, y: 0, width: 74, height: 28))
    var changes = 0
    s.onChange = { changes += 1 }
    s.value = 0.5
    func notch(_ n: Int32) throws { s.scrollWheel(with: try SnipLiteTests.notch(n)) }
    try notch(1)
    let up = s.value
    #expect(abs(up - 0.5) > 0.04 && abs(up - 0.5) < 0.06)       // one step, either way the system scrolls
    try notch(-1)
    #expect(abs(s.value - 0.5) < 0.001)
    for _ in 0..<30 { try notch(up > 0.5 ? 1 : -1) }
    #expect(s.value == 1)
    for _ in 0..<30 { try notch(up > 0.5 ? -1 : 1) }
    #expect(abs(s.value - 0.1) < 0.001)
    #expect(changes == 2 + 10 + 18)
}

/// The wheel over the line style button steps through the styles, round from the last to the first.
@MainActor @Test func theWheelStepsThroughTheLineStyles() throws {
    let tb = Toolbar()
    tb.select(.rect)
    var told: [LineStyle] = []
    tb.onLineStyle = { told.append($0) }
    func find(_ v: NSView) -> LineStyleButton? { (v as? LineStyleButton) ?? v.subviews.lazy.compactMap(find).first }
    let button = try #require(find(tb))
    let up = try notch(1), down = try notch(-1)
    var w = WheelSteps()
    let (next, back) = w.steps(up, every: 16) > 0 ? (up, down) : (down, up)
    tb.setLineStyle(.dashDot, notify: false)
    button.scrollWheel(with: next)
    #expect(tb.lineStyle == .solid)                       // after the last, the first
    button.scrollWheel(with: back)
    #expect(tb.lineStyle == .dashDot)                     // before the first, the last
    button.scrollWheel(with: back)
    #expect(tb.lineStyle == .dotted)
    #expect(told == [.solid, .dashDot, .dotted])
}
