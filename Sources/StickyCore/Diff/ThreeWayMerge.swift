import Foundation

/// A line-level three-way merge (diff3) over the LCS in `LineDiff.swift`. Pure and deterministic.
///
/// Lines unchanged on both sides anchor the merge. Between anchors, a region changed on one side
/// only takes that side; the same change on both sides is taken once; different changes to the
/// same region are a conflict. With no base, the merge is clean only when both sides are equal.
public enum ThreeWayMerge {
    public enum Block: Equatable, Sendable {
        case stable([String])
        case resolved([String])
        case conflict(base: [String], mine: [String], theirs: [String])
    }

    public enum Outcome: Equatable, Sendable {
        case clean(String)
        case conflicted([Block])
    }

    public static func merge(base: String?, mine: String, theirs: String) -> Outcome {
        if mine == theirs { return .clean(mine) }
        guard let base else {
            return .conflicted([.conflict(base: [], mine: mine.splitIntoLines(), theirs: theirs.splitIntoLines())])
        }
        if mine == base { return .clean(theirs) }
        if theirs == base { return .clean(mine) }
        let blocks = mergeBlocks(base: base.splitIntoLines(), mine: mine.splitIntoLines(), theirs: theirs.splitIntoLines())
        if blocks.contains(where: { if case .conflict = $0 { true } else { false } }) {
            return .conflicted(blocks)
        }
        var lines: [String] = []
        for block in blocks {
            switch block {
            case let .stable(run), let .resolved(run): lines.append(contentsOf: run)
            case .conflict: break
            }
        }
        return .clean(lines.joined(separator: "\n"))
    }

    static func mergeBlocks(base: [String], mine: [String], theirs: [String]) -> [Block] {
        let toMine = matches(base, mine)
        let toTheirs = matches(base, theirs)
        var blocks: [Block] = []
        var lastBase = -1
        var lastMine = -1
        var lastTheirs = -1
        var stableRun: [String] = []

        func flushStable() {
            if stableRun.isEmpty == false {
                blocks.append(.stable(stableRun))
                stableRun = []
            }
        }

        // anchors: base lines matched on both sides, plus a sentinel past the end
        var anchors: [(base: Int, mine: Int, theirs: Int)] = []
        for index in base.indices {
            if let m = toMine[index], let t = toTheirs[index] { anchors.append((index, m, t)) }
        }
        anchors.append((base.count, mine.count, theirs.count))

        for anchor in anchors {
            // keep anchors strictly increasing on every side (LCS matches already are)
            guard anchor.mine > lastMine, anchor.theirs > lastTheirs else { continue }
            let baseChunk = Array(base[(lastBase + 1) ..< anchor.base])
            let mineChunk = Array(mine[(lastMine + 1) ..< anchor.mine])
            let theirsChunk = Array(theirs[(lastTheirs + 1) ..< anchor.theirs])
            if baseChunk.isEmpty == false || mineChunk.isEmpty == false || theirsChunk.isEmpty == false {
                flushStable()
                if mineChunk == baseChunk {
                    if theirsChunk.isEmpty == false { blocks.append(.resolved(theirsChunk)) }
                } else if theirsChunk == baseChunk || mineChunk == theirsChunk {
                    if mineChunk.isEmpty == false { blocks.append(.resolved(mineChunk)) }
                } else {
                    blocks.append(.conflict(base: baseChunk, mine: mineChunk, theirs: theirsChunk))
                }
            }
            if anchor.base < base.count { stableRun.append(base[anchor.base]) }
            lastBase = anchor.base
            lastMine = anchor.mine
            lastTheirs = anchor.theirs
        }
        flushStable()
        return blocks
    }

    /// For each line of `a`, the index of the line of `b` the LCS pairs it with, or nil.
    static func matches(_ a: [String], _ b: [String]) -> [Int?] {
        var result = [Int?](repeating: nil, count: a.count)
        var i = 0
        var j = 0
        for change in LCS.diff(a, b) {
            switch change {
            case .equal:
                result[i] = j
                i += 1
                j += 1
            case .delete:
                i += 1
            case .insert:
                j += 1
            }
        }
        return result
    }
}
