import SwiftUI

struct DictionaryScreen: PaletteScreen {
    let session: DictionarySession
    let coordinator: DictionaryCoordinator
    let vm: PaletteState

    enum Row: Identifiable {
        case entry(DictionaryEntry)
        case suggestion(DictionaryLookup.Suggestion)

        var term: String {
            switch self {
            case .entry(let entry): entry.term
            case .suggestion(let suggestion): suggestion.term
            }
        }

        var id: String {
            switch self {
            case .entry: "entry:\(term)"
            case .suggestion: "suggestion:\(term)"
            }
        }
    }

    private var term: String { vm.query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var entry: DictionaryEntry? { session.lookup?.entry }

    var rows: [Row] {
        if let entry { return [.entry(entry)] }
        return (session.lookup?.suggestions ?? []).map(Row.suggestion)
    }

    var primaryActionTitle: String {
        entry == nil ? String(localized: "Show Details") : String(localized: "Copy Word")
    }

    private func row(at selection: Int) -> Row? {
        rows.indices.contains(selection) ? rows[selection] : nil
    }

    func actions(at selection: Int) -> PopoverMenuContent? {
        guard let row = row(at: selection) else { return nil }
        var items: [PopoverMenuItem]
        switch row {
        case .entry(let entry):
            items = [
                PopoverMenuItem(title: primaryActionTitle, systemImage: "doc.on.doc", shortcut: "↵") {
                    coordinator.copyWord(entry.term)
                },
                PopoverMenuItem(
                    title: String(localized: "Copy Definition"), systemImage: "doc.on.doc", shortcut: "⌥↵"
                ) { coordinator.copy(entry) }
            ]
        case .suggestion(let suggestion):
            items = [
                PopoverMenuItem(title: primaryActionTitle, systemImage: "character.book.closed", shortcut: "↵") {
                    show(suggestion)
                }
            ]
        }
        items.append(PopoverMenuItem(
            title: String(localized: "Open in Dictionary"), systemImage: "book", shortcut: "⌘↵"
        ) { coordinator.openInDictionary(term: row.term) })
        return PopoverMenuContent(header: row.term, items: items)
    }

    func activate(at selection: Int) {
        guard let row = row(at: selection) else { return }
        switch row {
        case .entry(let entry): coordinator.copyWord(entry.term)
        case .suggestion(let suggestion): show(suggestion)
        }
    }

    private func show(_ suggestion: DictionaryLookup.Suggestion) {
        if let entry = suggestion.entry { session.show(entry) }
        vm.rewriteQuery(suggestion.term)
    }

    func secondary(at selection: Int) -> Bool {
        guard let row = row(at: selection) else { return false }
        coordinator.openInDictionary(term: row.term)
        return true
    }

    func optionReturn(at selection: Int) -> Bool {
        guard case .entry(let entry) = row(at: selection) else { return false }
        coordinator.copy(entry)
        return true
    }

    func body(selection: Int, scroll: ScrollIntent) -> AnyView {
        if term.isEmpty { return AnyView(EmptyResults(text: String(localized: "Type a word to define"))) }
        if let entry { return AnyView(DictionaryEntryView(entry: entry)) }
        if let lookup = session.lookup, !lookup.suggestions.isEmpty {
            return AnyView(
                DictionarySuggestionsView(
                    suggestions: lookup.suggestions,
                    selectedTerm: row(at: selection)?.term, scroll: scroll,
                    onActivate: { term in
                        if let suggestion = lookup.suggestions.first(where: { $0.term == term }) {
                            show(suggestion)
                        }
                    }))
        }
        if let lookup = session.lookup, lookup.term == term, lookup.scope == session.scope {
            return AnyView(EmptyResults(text: String(localized: "No definition found")))
        }
        return AnyView(Color.clear)
    }
}
