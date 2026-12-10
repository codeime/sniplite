import Testing
@testable import SnipLite

/// From macOS 27.3 the Accessibility list takes no dragged app.
@Test func dragStopsAtMacOS27_3() {
    #expect(Permission.supportsDrag(major: 26, minor: 5))
    #expect(Permission.supportsDrag(major: 27, minor: 2))
    #expect(!Permission.supportsDrag(major: 27, minor: 3))
    #expect(!Permission.supportsDrag(major: 28, minor: 0))
}

@Test func theAccessibilityPageHasThreeNames() {
    #expect(Permission.accessibilityNameKey(major: 26, minor: 5) == "accessibility")
    #expect(Permission.accessibilityNameKey(major: 27, minor: 2) == "deviceControl")
    #expect(Permission.accessibilityNameKey(major: 27, minor: 3) == "appProtection")
    #expect(Permission.accessibilityNameKey(major: 28, minor: 0) == "appProtection")
}

/// What macOS 27.3 shows about the Accessibility permission never mentions dragging.
@Test func noDragInTheTextsOf27_3() throws {
    let keys = [Permission.footerKey(drag: false), Permission.accessibilityNameKey(major: 27, minor: 3),
                "promptBig", "promptStep1", "promptStep2", "promptStep3", "promptAgain", "whyAX"]
    for table in [L.en, L.zhHans, L.zhHant] {
        for k in keys {
            let text = try #require(table[k], "missing \(k)")
            #expect(!text.lowercased().contains("drag"), "\(k): \(text)")
            #expect(!text.contains("拖"), "\(k): \(text)")
        }
    }
    // the texts up to 27.2 still say to drag
    #expect(L.en[Permission.footerKey(drag: true)]!.lowercased().contains("drag"))
    #expect(L.zhHans[Permission.footerKey(drag: true)]!.contains("拖进"))
}
