import Testing
import AppKit
@testable import SnipLite

/// Each kind of notice has its own switch; one that is off shows nothing.
@MainActor @Suite(.serialized) struct NoticeTests {
    private func key(_ k: Notice.Kind) -> String { k == .quick ? "quickNotice" : "notice.\(k.rawValue)" }

    /// Runs with no switch touched yet, then puts back what was there.
    private func fresh(_ body: () -> Void) {
        let d = UserDefaults.standard
        let old = Notice.Kind.allCases.map { (key($0), d.object(forKey: key($0))) }
        defer { Notice.hide(); for (k, v) in old { d.set(v, forKey: k) } }
        for (k, _) in old { d.removeObject(forKey: k) }
        Notice.hide()
        body()
    }

    @Test func allButTheQuickCapturesShowAtFirst() {
        fresh { for k in Notice.Kind.allCases { #expect(Prefs.shared.shows(k) == (k != .quick)) } }
    }

    @Test func aSwitchTurnsOffItsOwnKindOnly() {
        _ = NSApplication.shared
        fresh {
            for off in Notice.Kind.allCases {
                for k in Notice.Kind.allCases { Prefs.shared.setShows(k, k != off) }
                for k in Notice.Kind.allCases {
                    Notice.hide()
                    Notice.show(k, .color(.red), "test")
                    #expect((Notice.panel != nil) == (k != off))
                }
            }
        }
    }

    @Test func readingShowsNothingWhenOff() {
        _ = NSApplication.shared
        fresh {
            Prefs.shared.setShows(.ocr, false)
            let id = Notice.busy(.ocr, "test", slow: "test", on: nil)
            #expect(id == nil)
            #expect(Notice.panel == nil)
            Notice.done(id)
            Prefs.shared.setShows(.ocr, true)
            #expect(Notice.busy(.ocr, "test", slow: "test", on: nil) != nil)
            #expect(Notice.panel != nil)
        }
    }

    @Test func settingsTabsMatchTheirNumbers() {
        _ = NSApplication.shared
        let w = SettingsWindow()
        let tabs = w.window?.contentViewController as? NSTabViewController
        #expect(tabs?.tabViewItems[SettingsWindow.captureTab].label == L.t("secCapture"))
        #expect(tabs?.tabViewItems[SettingsWindow.updatesTab].label == L.t("secUpdate"))
        #expect(tabs?.tabViewItems[SettingsWindow.aboutTab].label == L.t("aboutTab"))
    }
}
