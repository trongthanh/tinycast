import Foundation
import Testing

@testable import Tinycast

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct DictionarySessionTests {
    private func waitUntil(_ condition: () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(3)
        while !condition(), clock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        try #require(condition(), "the lookup settles before the deadline")
    }

    @MainActor
    private final class Resolver {
        var requests: [String] = []
        var completions: [String] = []
        var pending: [String: CheckedContinuation<DictionaryLookup, Never>] = [:]

        func resolve(_ term: String) async -> DictionaryLookup {
            requests.append(term)
            let result = await withCheckedContinuation { pending[term] = $0 }
            completions.append(term)
            return result
        }

        func finish(_ result: DictionaryLookup) {
            pending.removeValue(forKey: result.term)?.resume(returning: result)
        }
        func finishPending() {
            for term in Array(pending.keys) { finish(DictionaryLookup(term: term, entry: nil)) }
        }
    }

    @MainActor
    private final class ScopedResolver {
        var pending: [DictionaryScope: CheckedContinuation<DictionaryLookup, Never>] = [:]

        func resolve(_ term: String, scope: DictionaryScope) async -> DictionaryLookup {
            await withCheckedContinuation { pending[scope] = $0 }
        }

        func finish(_ scope: DictionaryScope) {
            pending.removeValue(forKey: scope)?.resume(
                returning: DictionaryLookup(term: "word", scope: scope, entry: nil))
        }
        func finishPending() {
            for scope in Array(pending.keys) { finish(scope) }
        }
    }

    @Test func replacingAndClearingQueriesDiscardsOlderResults() async throws {
        let resolver = Resolver()
        let session = DictionarySession { term, _ in await resolver.resolve(term) }
        defer { session.reset(); resolver.finishPending() }
        let mango = DictionaryLookup(
            term: "mango", entry: DictionaryEntry(term: "mango", plainText: "a tropical fruit"))
        let miss = DictionaryLookup(
            term: "recieve", entry: nil,
            suggestions: [
                .init(term: "receive", definition: "receive verb be given"),
                .init(term: "relieve", definition: "relieve verb make less severe")
            ])
        let newer = DictionaryLookup(
            term: "definately", entry: nil,
            suggestions: [.init(term: "definitely", definition: "definitely adverb without doubt")])

        session.lookUp("  mango \n")
        try await waitUntil { resolver.pending["mango"] != nil }
        #expect(resolver.requests == ["mango"], "the query is trimmed before lookup")
        resolver.finish(mango)
        try await waitUntil { session.lookup == mango }
        session.lookUp("mango")
        #expect(resolver.requests == ["mango"], "the same term is not resolved twice")

        session.lookUp("recieve")
        try await waitUntil { resolver.pending["recieve"] != nil }
        #expect(session.lookup == mango, "the displayed definition stays while suggestions resolve")
        session.lookUp("definately")
        try await waitUntil { resolver.pending["definately"] != nil }
        resolver.finish(newer)
        try await waitUntil { session.lookup == newer }
        resolver.finish(miss)
        try await waitUntil { resolver.completions.contains("recieve") }
        #expect(session.lookup == newer, "an older suggestion result cannot replace the current result")

        session.lookUp("recieve")
        try await waitUntil { resolver.pending["recieve"] != nil }
        session.lookUp(" \n ")
        #expect(session.lookup == nil, "clearing the query clears the previous suggestions immediately")
        resolver.finish(miss)
        try await waitUntil { resolver.completions.filter { $0 == "recieve" }.count == 2 }
        #expect(session.lookup == nil, "a result after clearing the query stays discarded")

        session.lookUp("definately")
        try await waitUntil { resolver.pending["definately"] != nil }
        session.reset()
        resolver.finish(newer)
        try await waitUntil { resolver.completions.filter { $0 == "definately" }.count == 2 }
        #expect(session.lookup == nil, "leaving the dictionary discards an in-flight result")

        session.lookUp("recieve")
        session.lookUp("mango")
        try await waitUntil { resolver.pending["mango"] != nil }
        #expect(resolver.requests.last == "mango", "rapid typing resolves the final term")
        #expect(resolver.requests.filter { $0 == "recieve" }.count == 2, "debounce skips superseded queries")
        resolver.finish(mango)
        try await waitUntil { session.lookup == mango }
        session.reset()
    }

    @Test func anEarlierScopeCannotReplaceTheCurrentResult() async throws {
        let scoped = ScopedResolver()
        let scopedSession = DictionarySession { term, scope in await scoped.resolve(term, scope: scope) }
        defer { scopedSession.reset(); scoped.finishPending() }
        scopedSession.lookUp("word")
        try await waitUntil { scoped.pending[.dictionary] != nil }
        scopedSession.select(.thesaurus)
        try await waitUntil { scoped.pending[.thesaurus] != nil }
        scoped.finish(.thesaurus)
        try await waitUntil { scopedSession.lookup?.scope == .thesaurus }
        scoped.finish(.dictionary)
        try await Task.sleep(for: .milliseconds(20))
        #expect(scopedSession.lookup?.scope == .thesaurus, "an earlier scope cannot replace the current result")
        scopedSession.reset()
    }
}
