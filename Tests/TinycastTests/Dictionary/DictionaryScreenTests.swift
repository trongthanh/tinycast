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
        let coordinator = DictionaryCoordinator(
            toggle: { _ in }, hide: { hides.append($0) },
            copyText: { copied = $0 }, openURL: { opened = $0 })
        let vm = PaletteState()
        vm.query = "recieve"
        session.lookUp(vm.query)
        try await waitUntil { session.lookup == candidates }
        let screen = DictionaryScreen(session: session, coordinator: coordinator, vm: vm)

        #expect(screen.rows.map(\.term) == ["receive", "relieve"], "candidate rows keep native order")
        #expect(screen.primaryActionTitle == "Show Details", "Return offers details for candidates")
        screen.activate(at: 1)
        #expect(vm.query == "relieve", "Return rewrites the query to the selected candidate")
        #expect(copied == nil, "showing details does not copy anything")
        vm.query = "a pending query"
        let dispatched: any PaletteScreen = screen
        #expect(dispatched.optionReturn(at: 1), "Option-Return is handled through the screen protocol")
        #expect(copied == "relieve", "Option-Return copies the displayed candidate, not the query")
        #expect(hides == [false], "Copy Word closes the palette")
        #expect(!screen.optionReturn(at: -1), "a negative selection does not copy")
        #expect(!screen.optionReturn(at: 2), "an out-of-range selection does not copy")
        #expect(hides == [false], "invalid selections have no effects")

        let menu = try #require(screen.actions(at: 0))
        #expect(menu.header == "receive", "the menu addresses the selected candidate")
        #expect(
            menu.items.map(\.title) == ["Show Details", "Copy Word", "Open in Dictionary"],
            "candidate actions include keyword copying before opening Dictionary")
        #expect(menu.items.map(\.shortcut) == ["↵", "⌥↵", "⌘↵"], "menu shortcuts match keyboard actions")
        let copyAction = try #require(menu.items.dropFirst().first)
        copyAction.action()
        #expect(copied == "receive", "the menu copies the same keyword as Option-Return")
        #expect(screen.secondary(at: 0), "Command-Return still opens Dictionary")
        #expect(opened?.absoluteString == "dict://receive", "Dictionary opens the selected term")

        vm.query = "receive"
        session.lookUp(vm.query)
        try await waitUntil { session.lookup == definition }
        #expect(screen.primaryActionTitle == "Copy Definition", "an exact entry keeps its primary action")
        #expect(screen.optionReturn(at: 0), "Option-Return also handles an exact entry")
        #expect(copied == "receive", "an exact entry copies only its keyword on Option-Return")
        screen.activate(at: 0)
        #expect(copied == definition.entry?.text, "Return on an exact entry still copies its definition")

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
