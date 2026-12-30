import Foundation

public struct Options: Equatable, Sendable {
    public var ignoreCase = false
    public var ignoreWhitespace = false
    public init() {}

    func key(_ text: String) -> String {
        let value = ignoreWhitespace ? text.filter { !$0.isWhitespace } : text
        return ignoreCase ? value.lowercased() : value
    }
}

public func normalized(_ text: String) -> String {
    text.replacingOccurrences(of: "\r\n", with: "\n")
        .replacingOccurrences(of: "\r", with: "\n")
        .replacingOccurrences(of: "\u{2028}", with: "\n")
        .replacingOccurrences(of: "\u{2029}", with: "\n")
}

public struct Document: Sendable {
    public let lines: [String]
    public let starts: [Int]
    public init(_ text: String) {
        let value = normalized(text)
        lines = value.isEmpty ? [] : (value as NSString).components(separatedBy: "\n")
        var offset = 0
        starts = lines.map { line in
            defer { offset += line.utf16.count + 1 }
            return offset
        }
    }
}

public enum Kind: Sendable { case equal, added, deleted, changed }

public struct Row: Sendable {
    public init(left: Int?, right: Int?, kind: Kind) { self.left = left; self.right = right; self.kind = kind }
    public let left, right: Int?
    public let kind: Kind
}

public struct Change: Sendable {
    public let rows, left, right: Range<Int>
}

public struct Comparison: Sendable {
    public let left, right: Document
    public private(set) var rows: [Row] = []
    public private(set) var changes: [Change] = []
    public private(set) var leftHighlights: [NSRange] = []
    public private(set) var rightHighlights: [NSRange] = []
    public private(set) var added = 0, deleted = 0, changed = 0

    public init(_ original: String, _ revision: String, options: Options = Options()) {
        left = Document(original)
        right = Document(revision)
        let a = left.lines.map(options.key), b = right.lines.map(options.key)
        let pairs = matches(a, b)
        var i = 0, j = 0
        for (l, r) in pairs + [(a.count, b.count)] {
            let start = rows.count
            let l0 = i, r0 = j
            while i < l && j < r {
                rows.append(Row(left: i, right: j, kind: .changed))
                let x = left.lines[i], y = right.lines[j]
                if x.utf16.count + y.utf16.count < 8192 {
                    let aa = Array(x), bb = Array(y)
                    let common = matches(aa, bb, limit: 64_000)
                    leftHighlights += highlights(aa, common.map(\.0), left.starts[i])
                    rightHighlights += highlights(bb, common.map(\.1), right.starts[j])
                }
                changed += 1
                i += 1
                j += 1
            }
            while i < l {
                rows.append(Row(left: i, right: nil, kind: .deleted))
                deleted += 1
                i += 1
            }
            while j < r {
                rows.append(Row(left: nil, right: j, kind: .added))
                added += 1
                j += 1
            }
            if start < rows.count {
                changes.append(Change(rows: start..<rows.count, left: l0..<l, right: r0..<r))
            }
            if l < a.count {
                rows.append(Row(left: l, right: r, kind: .equal))
                i += 1
                j += 1
            }
        }
    }

    public func applying(_ index: Int, toLeft: Bool) -> String {
        let block = changes[index]
        var target = toLeft ? left.lines : right.lines
        let source = toLeft ? right.lines[block.right] : left.lines[block.left]
        target.replaceSubrange(toLeft ? block.left : block.right, with: source)
        return target.joined(separator: "\n")
    }
}

// Work in grapheme clusters but return UTF-16 ranges for TextKit.
private func highlights(_ text: [Character], _ common: [Int], _ base: Int) -> [NSRange] {
    var result: [NSRange] = []
    var pos = base, i = 0
    for end in common + [text.count] {
        let start = pos
        while i < end {
            pos += text[i].utf16.count
            i += 1
        }
        if pos > start { result.append(NSRange(location: start, length: pos - start)) }
        if i < text.count {
            pos += text[i].utf16.count
            i += 1
        }
    }
    return result
}

// Trim shared edges. Use an exact LCS on small windows. Bound memory for
// unrelated large files by anchoring an increasing sequence of matching lines.
private func matches<T: Hashable>(_ a: [T], _ b: [T], limit: Int = 1_500_000) -> [(Int, Int)] {
    var result: [(Int, Int)] = []
    func visit(_ x: Range<Int>, _ y: Range<Int>, depth: Int) {
        var i = x.lowerBound, j = y.lowerBound
        var m = x.upperBound, n = y.upperBound
        while i < m && j < n && a[i] == b[j] {
            result.append((i, j))
            i += 1
            j += 1
        }
        while i < m && j < n && a[m-1] == b[n-1] {
            m -= 1
            n -= 1
        }
        defer {
            for d in 0..<(x.upperBound - m) { result.append((m+d, n+d)) }
        }
        guard i < m, j < n else { return }
        let width = n - j + 1
        if m - i <= limit / width {
            let startI = i, startJ = j
            var table = [Int32](repeating: 0, count: (m-i+1) * width)
            for u in (i..<m).reversed() {
                for v in (j..<n).reversed() {
                    let k = (u-startI)*width + v-startJ
                    table[k] = a[u] == b[v] ? table[k+width+1]+1 : max(table[k+width], table[k+1])
                }
            }
            while i < m && j < n {
                let k = (i-startI)*width + j-startJ
                if a[i] == b[j] {
                    result.append((i, j))
                    i += 1
                    j += 1
                } else if table[k+width] >= table[k+1] {
                    i += 1
                } else { j += 1 }
            }
        } else if depth < 6 {
            var positions: [T: Int] = [:]
            for v in j..<n where positions[b[v]] == nil { positions[b[v]] = v }
            var tails: [Int] = [], links: [(Int, Int, Int)] = []
            for u in i..<m {
                guard let v = positions[a[u]] else { continue }
                var lo = 0, hi = tails.count
                while lo < hi {
                    let mid = (lo + hi) / 2
                    if links[tails[mid]].1 < v { lo = mid+1 } else { hi = mid }
                }
                if lo < tails.count && links[tails[lo]].1 == v { continue }
                links.append((u, v, lo == 0 ? -1 : tails[lo-1]))
                if lo == tails.count { tails.append(links.count-1) }
                else { tails[lo] = links.count-1 }
            }
            var k = tails.last ?? -1
            var anchors: [(Int,Int)] = []
            while k >= 0 {
                let link = links[k]
                anchors.append((link.0, link.1))
                k = link.2
            }
            guard !anchors.isEmpty else { return }
            for (u, v) in anchors.reversed() {
                visit(i..<u, j..<v, depth: depth+1)
                result.append((u, v))
                i = u+1
                j = v+1
            }
            visit(i..<m, j..<n, depth: depth+1)
        }
    }
    visit(a.indices, b.indices, depth: 0)
    return result
}
