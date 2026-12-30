import Foundation
import DiffCore

func checkEqual<T: Equatable>(_ x: T, _ y: T, line: Int = #line) {
    precondition(x == y, "Mismatch on line \(line): \(x) vs \(y)")
}

@main struct ComparisonTests {
    static func main() {
        let tests = ComparisonTests()
        tests.testAlignment()
        tests.testUnicode()
        tests.testNewlinesAndEmpty()
        tests.testFilters()
        tests.testLarge()
        tests.testRepeatedLines()
        print("6 diff checks passed")
    }
    func testAlignment() {
        let c = Comparison("a\nb\nc\nd\ne", "0\na\nB\nc\ne")
        checkEqual(c.changes.count, 3)
        checkEqual(c.added, 1)
        checkEqual(c.deleted, 1)
        checkEqual(c.changed, 1)
        checkEqual(c.rows.map(\.left), [nil,0,1,2,3,4])
        checkEqual(c.rows.map(\.right), [0,1,2,3,nil,4])
        checkEqual(c.applying(0, toLeft: true), "0\na\nb\nc\nd\ne")
        checkEqual(c.applying(2, toLeft: false), "0\na\nB\nc\nd\ne")
    }

    func testUnicode() {
        let a = "👨‍💻 Trà xanh\n🍎"
        let b = "👨‍💻 Trà chanh\n🍊"
        let c = Comparison(a,b)
        checkEqual(c.leftHighlights.map { (a as NSString).substring(with: $0) }, ["x","🍎"])
        checkEqual(c.rightHighlights.map { (b as NSString).substring(with: $0) }, ["ch","🍊"])
    }

    func testNewlinesAndEmpty() {
        precondition(Comparison("", "").rows.isEmpty)
        checkEqual(Comparison("", "a\n").added, 2)
        checkEqual(Comparison("a\nb\n", "a\r\nb").deleted, 1)
        checkEqual(Comparison("a\r\nb", "a\nb").changes.count, 0)
        checkEqual(Comparison("a", "").applying(0, toLeft: true), "")
    }

    func testFilters() {
        var opts = Options()
        opts.ignoreWhitespace = true
        checkEqual(Comparison("Xin  chào", "xin\tchào", options: opts).changed, 1)
        opts.ignoreCase = true
        precondition(Comparison("Xin  chào", "xin\tchào", options: opts).changes.isEmpty)
    }

    func testLarge() {
        let lines = (0..<12000).map(String.init)
        let a = (["x"]+lines+["y"]).joined(separator: "\n")
        let b = (["t"]+lines+["z"]).joined(separator: "\n")
        let c = Comparison(a,b)
        checkEqual(c.changes.count, 2)
        checkEqual(c.changed, 2)
    }

    func testRepeatedLines() {
        for _ in 0..<150 {
            let a = (0..<25).map { _ in String(Int.random(in: 1...4)) }.joined(separator: "\n")
            let b = (0..<26).map { _ in String(Int.random(in: 1...4)) }.joined(separator: "\n")
            let c = Comparison(a,b)
            checkEqual(c.rows.compactMap(\.left), Array(c.left.lines.indices))
            checkEqual(c.rows.compactMap(\.right), Array(c.right.lines.indices))
            for row in c.rows where row.kind == .equal {
                checkEqual(c.left.lines[row.left!], c.right.lines[row.right!])
            }
            var merged = c.left.lines
            for h in c.changes.reversed() {
                merged.replaceSubrange(h.left, with: c.right.lines[h.right])
            }
            checkEqual(merged, c.right.lines)
        }
    }
}
