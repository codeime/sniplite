import Testing
import Foundation
@testable import SnipLite

/// The notes as releases have them: both languages in one body, each with other sections after.
private let body = """
## English

### What's new

- The first entry.
- The second one
  goes on here.

### Install

- not this

## 中文

### 更新内容

- 第一条。
* 第二条。

### 安装

- 这条不要
"""

@Test func notesAreTheEntriesOfTheirLanguage() {
    #expect(Updater.notes(in: body, chinese: false) == ["The first entry.", "The second one goes on here."])
    #expect(Updater.notes(in: body, chinese: true) == ["第一条。", "第二条。"])
}

@Test func notesWithWindowsLineEnds() {
    #expect(Updater.notes(in: "### What's new\r\n\r\n- a\r\n- b\r\n", chinese: false) == ["a", "b"])
}

@Test func noNotesWithoutTheHeading() {
    #expect(Updater.notes(in: "", chinese: false).isEmpty)
    #expect(Updater.notes(in: "- a list\n### Other\n- b", chinese: true).isEmpty)
}

@MainActor @Test func versionsCompareByTheirNumbers() {
    #expect(Updater.newer("1.0.12", than: "1.0.11"))
    #expect(Updater.newer("1.0.10", than: "1.0.9"))
    #expect(Updater.newer("1.1", than: "1.0.99"))
    #expect(!Updater.newer("1.0.11", than: "1.0.11"))
    #expect(!Updater.newer("1.0", than: "1.0.0"))
    #expect(!Updater.newer("1.0.9", than: "1.0.10"))
}

@Test func fileNamesUseTheGregorianCalendarWhateverTheRegion() {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = .current
    let d = c.date(from: DateComponents(year: 2026, month: 11, day: 26, hour: 9, minute: 5, second: 7))!
    #expect(FileName.stamp(d) == "20261126_090507")
}

/// The highest version is taken, whatever order the releases come in (GitHub's "latest" is the one
/// finished last); drafts, pre-releases, other platforms' and zip-less ones are passed over.
@Test func theHighestReleaseIsTaken() {
    func release(_ tag: String, zip: Bool = true, draft: Bool = false, pre: Bool = false) -> [String: Any] {
        let name = "sniplite_\(tag.split(separator: "v").last ?? "")_macos.zip"
        return ["tag_name": tag, "draft": draft, "prerelease": pre, "html_url": "https://example.com/\(tag)", "body": "",
                "assets": zip ? [["name": name, "browser_download_url": "https://example.com/\(name)", "size": 7]] : []]
    }
    let list = [release("macos-v1.0.15"), release("macos-v1.0.16"), release("macos-v1.0.9"),
                release("macos-v1.0.18", draft: true), release("macos-v1.0.19", pre: true),
                release("macos-v1.0.20", zip: false), release("v2.0.0")]
    let r = Updater.highest(list)
    #expect(r?.version == "1.0.16")
    #expect(r?.zip.lastPathComponent == "sniplite_1.0.16_macos.zip" && r?.size == 7)
    #expect(Updater.highest([]) == nil)
}

@MainActor @Test func betasCompareAsSemanticVersions() {
    #expect(Updater.newer("1.1.0-beta.1", than: "1.0.17"))
    #expect(Updater.newer("1.1-beta.1", than: "1.0.17"))
    #expect(Updater.newer("1.1.0", than: "1.1.0-beta.3"))
    #expect(!Updater.newer("1.1.0-beta.3", than: "1.1.0"))
    #expect(Updater.newer("1.1.0-beta.10", than: "1.1.0-beta.2"))
    #expect(Updater.newer("1.1.0-rc.1", than: "1.1.0-beta.9"))
    #expect(!Updater.newer("1.0.17", than: "1.1.0-beta.1"))
    #expect(!Updater.newer("1.1.0-beta.1", than: "1.1.0-beta.1"))
}

/// A release is offered releases only; a beta is offered later betas and releases.
@Test func betasGoToBetas() {
    func release(_ v: String, pre: Bool) -> [String: Any] {
        ["tag_name": "macos-v\(v)", "prerelease": pre, "html_url": "https://example.com/\(v)", "body": "",
         "assets": [["name": "sniplite_\(v)_macos.zip", "browser_download_url": "https://example.com/\(v).zip", "size": 1]]]
    }
    let list = [release("1.0.17", pre: false), release("1.1.0-beta.1", pre: true), release("1.1.0-beta.2", pre: false)]
    #expect(Updater.highest(list)?.version == "1.0.17")           // a beta tag not marked as one is still a beta
    #expect(Updater.highest(list, betas: true)?.version == "1.1.0-beta.2")
    #expect(Updater.highest(list + [release("1.1.0", pre: false)], betas: true)?.version == "1.1.0")
    #expect(Updater.isPrerelease("1.1.0-beta.1") && !Updater.isPrerelease("1.0.17"))
}
