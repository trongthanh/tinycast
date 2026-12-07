import Foundation
import Testing

@testable import Tinycast

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct DictionaryScreenTests {
    private func waitUntil(_ condition: () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(3)
        while !condition(), clock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        try #require(condition(), "the lookup settles before the deadline")
    }

    @Test func aFailedWordCopyDoesNotShowASuccessMessage() {
        var messages: [String] = []
        let coordinator = DictionaryCoordinator(
            toggle: { _ in }, hide: { _ in }, copyText: { _ in false },
            openURL: { _ in }, showMessage: { messages.append($0) })

        coordinator.copyWord("receive")

        #expect(messages.isEmpty)
    }

    @Test func wordAndDefinitionActionsUseTheDisplayedRow() async throws {
        let candidates = DictionaryLookup(
            term: "recieve", entry: nil,
            suggestions: [
                .init(term: "receive", definition: "receive verb be given"),
                .init(term: "relieve", definition: "relieve verb make less severe")
            ])
        let definition = DictionaryLookup(
            term: "receive", entry: DictionaryEntry(term: "receive", plainText: "verb be given"))
        let session = DictionarySession { term, _ in term == "receive" ? definition : candidates }
        var hides: [Bool] = []
        var copied: String?
        var opened: URL?
        var messages: [String] = []
        let coordinator = DictionaryCoordinator(
            toggle: { _ in }, hide: { hides.append($0) },
            copyText: { copied = $0; return true }, openURL: { opened = $0 },
            showMessage: { messages.append($0) })
        let vm = PaletteState()
        vm.query = "recieve"
        session.lookUp(vm.query)
        try await waitUntil { session.lookup == candidates }
        let screen = DictionaryScreen(session: session, coordinator: coordinator, vm: vm)

        #expect(screen.rows.map(\.term) == ["receive", "relieve"], "candidate rows keep native order")
        #expect(screen.primaryActionTitle == "Show Details")
        let dispatched: any PaletteScreen = screen
        #expect(!dispatched.optionReturn(at: 1), "suggestions do not have a copy shortcut")
        screen.activate(at: -1)
        screen.activate(at: 2)
        #expect(vm.query == "recieve", "invalid selections have no effects")
        screen.activate(at: 1)
        #expect(vm.query == "relieve", "Return opens the selected candidate")
        #expect(copied == nil, "showing details does not copy anything")
        #expect(hides.isEmpty, "showing details keeps the palette open")

        let menu = try #require(screen.actions(at: 0))
        #expect(menu.header == "receive", "the menu addresses the selected candidate")
        #expect(menu.items.map(\.title) == ["Show Details", "Open in Dictionary"])
        #expect(menu.items.map(\.shortcut) == ["↵", "⌘↵"])
        let showDetails = try #require(menu.items.first)
        showDetails.action()
        #expect(vm.query == "receive")
        #expect(copied == nil)
        #expect(hides.isEmpty)
        #expect(screen.secondary(at: 0), "Command-Return still opens Dictionary")
        #expect(opened?.absoluteString == "dict://receive", "Dictionary opens the selected term")

        session.lookUp(vm.query)
        try await waitUntil { session.lookup == definition }
        #expect(screen.primaryActionTitle == "Copy Word")
        #expect(!dispatched.optionReturn(at: -1))
        #expect(!dispatched.optionReturn(at: 1))
        #expect(dispatched.optionReturn(at: 0))
        #expect(copied == definition.entry?.text, "Option-Return copies the full definition")
        #expect(messages.isEmpty, "suggestions and full-definition copies do not show the keyword toast")
        vm.query = "a pending query"
        screen.activate(at: 0)
        #expect(copied == "receive", "Return copies the displayed keyword, not the query")
        #expect(messages == ["“receive” copied to clipboard"])
        #expect(hides == [false, false, false], "opening Dictionary and copying both close the palette")
        let definitionMenu = try #require(screen.actions(at: 0))
        #expect(definitionMenu.items.map(\.title) == ["Copy Word", "Copy Definition", "Open in Dictionary"])
        #expect(definitionMenu.items.map(\.shortcut) == ["↵", "⌥↵", "⌘↵"])

        let vietnamese = DictionaryEntry(term: "trà", plainText: "tea")
        let variants = DictionaryLookup(term: "tra", entry: nil, suggestions: [
            .init(term: "tra", definition: "to fit", entry: DictionaryEntry(term: "tra", plainText: "to fit")),
            .init(term: "trà", definition: "tea", entry: vietnamese)
        ])
        let variantsSession = DictionarySession { _, _ in variants }
        variantsSession.lookUp("tra")
        try await waitUntil { variantsSession.lookup == variants }
        let variantsScreen = DictionaryScreen(session: variantsSession, coordinator: coordinator, vm: vm)
        #expect(variantsScreen.rows.map(\.term) == ["tra", "trà"], "accent variants include the query")
        variantsScreen.activate(at: 1)
        #expect(vm.query == "trà", "selecting a variant updates the query")
        #expect(variantsSession.lookup?.entry == vietnamese, "selecting a variant opens its own entry")
        variantsSession.lookUp("trà")
        #expect(variantsSession.lookup?.entry == vietnamese, "query observation keeps the selected entry")

        session.reset()
        #expect(!screen.optionReturn(at: 0), "an empty screen has no keyword to copy")
        #expect(screen.actions(at: 0) == nil, "an empty screen has no candidate actions")
    }
}
