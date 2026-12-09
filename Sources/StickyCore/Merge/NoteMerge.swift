/// Three-way merge of a whole note: the body by `ThreeWayMerge`, each synced attribute on its own
/// (decision D7: attributes take part in the same merge as the text). Pure.
public enum NoteMerge {
    public enum Outcome: Equatable, Sendable {
        case clean(NoteDocument)
        /// What could not be merged: the body's blocks (nil when the body merged cleanly) and the
        /// names of attributes changed differently on both sides.
        case conflict(bodyBlocks: [ThreeWayMerge.Block]?, attributeConflicts: [String])
    }

    public static func merge(base: NoteDocument?, mine: NoteDocument, theirs: NoteDocument) -> Outcome {
        var conflicts: [String] = []
        var merged = mine
        merged.attributes.color = pick(base, \.attributes.color, mine, theirs, "color", &conflicts)
        merged.attributes.created = pick(base, \.attributes.created, mine, theirs, "created", &conflicts)
        merged.extraLines = pick(base, \.extraLines, mine, theirs, "frontmatter", &conflicts)
        merged.hasFrontmatter = mine.hasFrontmatter || theirs.hasFrontmatter

        switch ThreeWayMerge.merge(base: base?.attributes.css, mine: mine.attributes.css, theirs: theirs.attributes.css) {
        case let .clean(css): merged.attributes.css = css
        case .conflicted: conflicts.append("css")
        }

        var bodyBlocks: [ThreeWayMerge.Block]?
        switch ThreeWayMerge.merge(base: base?.body, mine: mine.body, theirs: theirs.body) {
        case let .clean(body): merged.body = body
        case let .conflicted(blocks): bodyBlocks = blocks
        }
        if bodyBlocks == nil, conflicts.isEmpty { return .clean(merged) }
        return .conflict(bodyBlocks: bodyBlocks, attributeConflicts: conflicts)
    }

    private static func pick<T: Equatable>(
        _ base: NoteDocument?,
        _ key: KeyPath<NoteDocument, T>,
        _ mine: NoteDocument,
        _ theirs: NoteDocument,
        _ name: String,
        _ conflicts: inout [String]
    ) -> T {
        let mineValue = mine[keyPath: key]
        let theirsValue = theirs[keyPath: key]
        if mineValue == theirsValue { return mineValue }
        if let base {
            let baseValue = base[keyPath: key]
            if mineValue == baseValue { return theirsValue }
            if theirsValue == baseValue { return mineValue }
        }
        conflicts.append(name)
        return mineValue
    }
}
