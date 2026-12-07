import Foundation

/// The dictionary's action surface: open the screen on a term, and act on the entry it shows.
@MainActor
final class DictionaryCoordinator {
    private let toggle: (String?) -> Void
    private let hide: (Bool) -> Void
    private let copyText: (String) -> Bool
    private let openURL: (URL) -> Void
    private let showMessage: (String) -> Void

    convenience init(paletteCoordinator: PaletteCoordinator, showMessage: @escaping (String) -> Void) {
        self.init(
            toggle: { paletteCoordinator.togglePalette(mode: .dictionary, seeding: $0) },
            hide: { paletteCoordinator.hidePalette(restoreFocus: $0) },
            copyText: { Paster.copyPlainText($0) },
            openURL: { AppLauncher.open($0) },
            showMessage: showMessage)
    }

    init(
        toggle: @escaping (String?) -> Void, hide: @escaping (Bool) -> Void,
        copyText: @escaping (String) -> Bool, openURL: @escaping (URL) -> Void,
        showMessage: @escaping (String) -> Void
    ) {
        self.toggle = toggle
        self.hide = hide
        self.copyText = copyText
        self.openURL = openURL
        self.showMessage = showMessage
    }

    /// `term` is the fallback row's query, so the screen opens already showing its entry.
    func show(term: String = "") {
        toggle(term.isEmpty ? nil : term)
    }

    func copy(_ entry: DictionaryEntry) {
        hide(false)
        _ = copyText(entry.text)
    }

    func copyWord(_ term: String) {
        hide(false)
        guard copyText(term) else { return }
        showMessage(String(localized: "“\(term)” copied to clipboard"))
    }

    /// Dictionary.app shows the full entry, with every dictionary the reader has enabled.
    func openInDictionary(term: String) {
        guard let term = term.addingPercentEncoding(withAllowedCharacters: .urlHostAllowed),
            let url = URL(string: "dict://" + term)
        else { return }
        hide(false)
        openURL(url)
    }
}
