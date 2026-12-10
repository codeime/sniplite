import Testing
import CoreGraphics
import Foundation
@testable import SnipLite

/// The long screenshot's stitching, on made-up pages: lines of "text" on a plain background,
/// blank lines between them, scrolled by uneven steps, with and without a header and a footer that stay.
private struct Page {
    let w: Int, rows: [[UInt32]]
    init(w: Int, h: Int, seed: UInt64) {
        var s = seed
        func rnd() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s >> 33 }
        self.w = w
        var rows: [[UInt32]] = []
        for y in 0..<h {
            var r = [UInt32](repeating: 0xFFF0_F0F0, count: w)
            if y % 7 >= 2 {                              // a line of text, else background
                var x = Int(rnd() % 20)
                while x < w - 10 {
                    let len = 3 + Int(rnd() % 12)
                    for i in x..<min(x + len, w) { r[i] = 0xFF00_0000 | UInt32(truncatingIfNeeded: rnd()) & 0x3F3F3F }
                    x += len + 2 + Int(rnd() % 8)
                }
            }
            rows.append(r)
        }
        self.rows = rows
    }
}

/// A frame: `top` rows that stay, the page from `off`, `bottom` rows that stay.
private func frame(_ p: Page, off: Int, h: Int, header: [[UInt32]], footer: [[UInt32]]) -> [UInt32] {
    var out: [UInt32] = []
    out.reserveCapacity(p.w * h)
    for r in header { out += r }
    for y in 0..<(h - header.count - footer.count) { out += p.rows[off + header.count + y] }
    for r in footer { out += r }
    return out
}

private func pixels(_ img: CGImage) -> [UInt32] {
    let d = img.dataProvider!.data! as Data
    return d.withUnsafeBytes { Array($0.bindMemory(to: UInt32.self)) }
}

private func run(_ offsets: [Int], w: Int = 240, h: Int = 300, headerRows: Int = 0, footerRows: Int = 0)
    -> (Stitcher, [UInt32], expected: [UInt32]) {
    let page = Page(w: w, h: 6000, seed: 42)
    let solid = { (c: UInt32, n: Int) -> [[UInt32]] in
        (0..<n).map { y in (0..<w).map { x in (x / 9 + y / 5) % 2 == 0 ? c : 0xFFFF_FFFF } } }
    let header = solid(0xFF20_40C0, headerRows), footer = solid(0xFF40_A040, footerRows)
    let st = Stitcher(width: w, height: h, thumbWidth: 40)!
    for off in offsets {
        var f = frame(page, off: off, h: h, header: header, footer: footer)
        f.withUnsafeMutableBytes { _ = st.add($0.baseAddress!, bytesPerRow: w * 4) }
    }
    st.finish()
    let img = st.makeImage()!
    var expected: [UInt32] = []
    for r in header { expected += r }
    let first = offsets.min()!, last = offsets.max()!
    for y in (first + headerRows)..<(last + h - footerRows) { expected += page.rows[y] }
    for r in footer { expected += r }
    return (st, pixels(img), expected)
}

@Test func aPageScrolledInStepsIsPutTogetherExactly() {
    let (_, got, want) = run([0, 40, 41, 130, 130, 260, 300, 520, 700, 701, 890])
    #expect(got.count == want.count)
    #expect(got == want)
}

@Test func aHeaderAndAFooterThatStayAppearOnce() {
    let (_, got, want) = run([0, 30, 95, 180, 300, 360, 500], headerRows: 40, footerRows: 30)
    #expect(got.count == want.count)
    #expect(got == want)
}

@Test func tooFarAtOnceIsLostUntilScrolledBack() {
    let page = Page(w: 240, h: 4000, seed: 7)
    let st = Stitcher(width: 240, height: 300)!
    func feed(_ off: Int) {
        var f = frame(page, off: off, h: 300, header: [], footer: [])
        f.withUnsafeMutableBytes { _ = st.add($0.baseAddress!, bytesPerRow: 240 * 4) }
    }
    feed(0); feed(100)
    #expect(!st.lost && st.rows == 400)
    feed(1500)                                       // far past anything on the canvas
    #expect(st.lost && st.rows == 400)
    feed(250)                                        // back where it overlaps
    #expect(!st.lost && st.rows == 550)
    st.finish()
    let got = pixels(st.makeImage()!)
    #expect(got == Array(page.rows[0..<550].joined()))
}

@Test func theSameFrameAgainChangesNothing() {
    let page = Page(w: 240, h: 1000, seed: 3)
    let st = Stitcher(width: 240, height: 300)!
    var f = frame(page, off: 0, h: 300, header: [], footer: [])
    #expect(f.withUnsafeMutableBytes { st.add($0.baseAddress!, bytesPerRow: 240 * 4) })
    #expect(!f.withUnsafeMutableBytes { st.add($0.baseAddress!, bytesPerRow: 240 * 4) })
    #expect(st.rows == 300)
}

@Test func paddedRowsAreRead() {
    let page = Page(w: 240, h: 1000, seed: 5)
    let st = Stitcher(width: 240, height: 300)!
    let stride = 256
    for off in [0, 120] {
        let f = frame(page, off: off, h: 300, header: [], footer: [])
        var padded = [UInt32](repeating: 0xDEAD_BEEF, count: stride * 300)
        for y in 0..<300 { for x in 0..<240 { padded[y * stride + x] = f[y * 240 + x] } }
        padded.withUnsafeMutableBytes { _ = st.add($0.baseAddress!, bytesPerRow: stride * 4) }
    }
    st.finish()
    #expect(pixels(st.makeImage()!) == Array(page.rows[0..<420].joined()))
}

@Test func scrolledUpFromTheMiddleIsPutInFront() {
    let (st, got, want) = run([2000, 1960, 1900, 1899, 1750, 1600, 1601, 1420])
    #expect(st.top < 0)
    #expect(got.count == want.count)
    #expect(got == want)
}

@Test func upAndDownAndBackAgain() {
    let (_, got, want) = run([2000, 2100, 2250, 2150, 1900, 1800, 1950, 2200, 2400, 2200, 1950, 1700])
    #expect(got.count == want.count)
    #expect(got == want)
}

@Test func scrolledUpWithAHeaderAndAFooter() {
    let (_, got, want) = run([2000, 1950, 1820, 1900, 1700, 1950, 1720], headerRows: 40, footerRows: 30)
    #expect(got.count == want.count)
    #expect(got == want)
}

@Test func scrolledUpFirstWithAHeaderAndAFooter() {
    let (_, got, want) = run([2000, 1930, 1850, 1700, 1690], headerRows: 50, footerRows: 24)
    #expect(got.count == want.count)
    #expect(got == want)
}

@Test func theSmallCopyFollowsThePage() {
    let page = Page(w: 240, h: 6000, seed: 9)
    let st = Stitcher(width: 240, height: 300, thumbWidth: 40)!
    for off in [3000, 2900, 2800, 2700, 2600, 2500] {
        var f = frame(page, off: off, h: 300, header: [], footer: [])
        f.withUnsafeMutableBytes { _ = st.add($0.baseAddress!, bytesPerRow: 240 * 4) }
    }
    // 800 canvas rows, 6 to a small row: about 133; the frame (50 small rows) at its top
    let t = st.thumbImage(maxRows: 1000)!
    #expect(t.image.width == 40 && abs(t.image.height - 133) <= 1)
    #expect(t.mark != nil && t.mark!.minY <= 1 && abs(t.mark!.height - 50) <= 1)
    #expect(!t.above && !t.below)
    // fewer rows than there are: around the frame, the rest said to be there
    let part = st.thumbImage(maxRows: 80)!
    #expect(part.image.height == 80 && !part.above && part.below)
}

/// The page's blank lines come every 7 rows: moved by 14 from 2004, the two blank rows under the
/// header stay put by chance, and the header looks 42 rows tall instead of 40.
@Test func aHeaderSeenTooTallFirstIsMadeRightDown() {
    let (st, got, want) = run([2004, 2018, 2048, 2100, 2200, 2390], headerRows: 40, footerRows: 30)
    #expect(st.headRows == 0)                        // put on the picture by finish
    #expect(got.count == want.count)
    #expect(got == want)
}

@Test func aHeaderSeenTooTallFirstIsMadeRightUp() {
    let (_, got, want) = run([2004, 1990, 1960, 1900, 1750, 1700], headerRows: 40, footerRows: 30)
    #expect(got.count == want.count)
    #expect(got == want)
}

/// A chat window: a floating button and a fade stay at their place over the moving page, above an
/// input box that stays. What passed under them is mended once it shows clear of them: in the
/// picture they are only where the last frame has them.
@Test func aFloatingButtonAndAFadeAreNotRepeated() {
    let w = 240, h = 300
    let page = Page(w: w, h: 3000, seed: 11)
    let input = (0..<30).map { y in (0..<w).map { x in (x / 9 + y / 5) % 2 == 0 ? UInt32(0xFF40_A040) : 0xFFFF_FFFF } }
    let st = Stitcher(width: w, height: h)!
    var offsets: [Int] = []
    var off = 0
    for step in [37, 52, 41, 60, 33, 48, 55, 39, 61, 44, 50, 36, 58, 47, 42, 53, 38, 49, 57, 40] { offsets.append(off); off += step }
    offsets.append(off)
    for o in offsets {
        var f = frame(page, off: o, h: h, header: [], footer: input)
        for y in 240..<270 { for x in 0..<w { f[y * w + x] = f[y * w + x] | 0xFF50_5050 } }             // the fade
        for y in 200..<230 { for x in 100..<140 { f[y * w + x] = (x + y) % 6 == 0 ? 0xFFE0_6040 : 0xFFFA_FAFA } }  // the button
        f.withUnsafeMutableBytes { _ = st.add($0.baseAddress!, bytesPerRow: w * 4) }
    }
    st.finish()
    let got = pixels(st.makeImage()!)
    let clear = off + 200                              // above the last frame's button
    #expect(got.count == (off + h) * w)
    #expect(Array(got[0..<clear * w]) == Array(page.rows[0..<clear].joined()))
}

/// Seen 42 rows tall first (blank lines by chance), the page then scrolled up before 40 is seen:
/// the 2 rows cannot go back on the canvas, they stay with the header, and none is missing.
@Test func aHeaderSeenTooTallThenUpKeepsEveryRow() {
    let (_, got, want) = run([2004, 2018, 1990, 1950, 1900, 2000], headerRows: 40, footerRows: 30)
    print("DBGT", got.count / 240, want.count / 240)
    for r in 0..<min(got.count, want.count) / 240 where got[r*240..<(r+1)*240] != want[r*240..<(r+1)*240] { print("DBGT first bad row", r); break }
    #expect(got.count == want.count)
    #expect(got == want)
}

/// A long picture is read in slices that cover it, overlap, and between them own every row once.
@Test func aLongPictureIsReadInSlices() {
    #expect(OCR.slices(width: 1600, height: 2200).count == 1)
    for (w, h) in [(1600, 16_000), (800, 32_000), (3456, 9000), (1000, 3700)] {
        let s = OCR.slices(width: w, height: h)
        #expect(s.count > 1)
        #expect(s.first!.rows.lowerBound == 0 && s.last!.rows.upperBound == h)
        #expect(s.first!.own.lowerBound == 0 && s.last!.own.upperBound == h)
        for i in 1..<s.count {
            #expect(s[i].own.lowerBound == s[i - 1].own.upperBound)              // every row owned once
            #expect(s[i - 1].rows.upperBound - s[i].rows.lowerBound >= 300)     // overlap
            #expect(s[i].own.lowerBound - s[i].rows.lowerBound >= 150)          // own parts away from the ends
            #expect(s[i - 1].rows.upperBound - s[i - 1].own.upperBound >= 150)
        }
        #expect(s.allSatisfy { $0.rows.count <= 4300 })
    }
}
