import Foundation

func runLegacyIdentityRegistryTests() throws {
    let suite = "LegacyIdentityRegistryTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }

    let registry = LegacyIdentityRegistry(defaults: defaults, persistenceDelay: 60)
    let locators = (0..<500).map {
        TextLocator(backend: .sefaria, workKey: "Work \($0)", position: .canonicalRef("Work \($0) 1"))
    }
    let firstIDs = try locators.map(registry.id(for:))
    try expect(Set(firstIDs).count == locators.count, "legacy surrogate IDs are unique")
    try expect(registry.persistenceBatchCount == 0, "lookups do not synchronously rewrite UserDefaults")
    registry.flush()
    try expect(registry.persistenceBatchCount == 1, "bulk identity creation is persisted in one batch")

    let reloaded = LegacyIdentityRegistry(defaults: defaults, persistenceDelay: 60)
    let reloadedIDs = try locators.map(reloaded.id(for:))
    try expect(reloadedIDs == firstIDs, "legacy surrogate IDs remain stable after reload")
    try expect(reloaded.persistenceBatchCount == 0, "cached legacy lookups do not write UserDefaults")
    try expect(reloaded.locator(for: firstIDs[200]) == locators[200], "reverse identity mapping survives reload")

    let tocLocator = TextLocator(backend: .sefaria, workKey: "Berakhot", position: .canonicalRef("Berakhot 2a"))
    let tocSurrogateID = try registry.id(for: tocLocator, title: "ברכות")
    try expect(registry.locator(for: tocSurrogateID) == tocLocator, "TOC locator round-trips through registry")
    try expect(registry.title(for: tocLocator) == "ברכות", "title is retrieved by locator")
    try expect(registry.title(for: tocSurrogateID) == "ברכות", "title is retrieved by surrogate ID")
    try expect(registry.locator(for: 999_999_999) == nil, "unregistered surrogate ID returns nil")

    let compatibility = CrossBackendBookIdentityIndex.shared
    compatibility.prepare(otzariaBooks: [(id: 1, title: "בראשית"), (id: 28, title: "תהילים")])
    let genesisWork = LibraryWork(
        locator: TextLocator(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis")),
        title: "Genesis",
        heTitle: "בְּרֵאשִׁית",
        categories: ["Tanakh", "Torah"],
        description: nil
    )
    try expect(compatibility.canonicalID(for: genesisWork) == 1,
        "Sefaria Hebrew title maps to the stable Otzaria book ID")
    let otzariaLocator = TextLocator(backend: .otzaria, workKey: "book:1", position: .legacyLine(7))
    let sefariaLocator = TextLocator(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis 1:1"))
    try expect(compatibility.areEquivalent(otzariaLocator, sefariaLocator),
        "section locators from both backends resolve to one canonical book")

    let competingGenesis = LibraryWork(
        locator: TextLocator(backend: .sefaria, workKey: "Genesis Alternate", position: .canonicalRef("Genesis Alternate")),
        title: "Genesis Alternate",
        heTitle: "בְּרֵאשִׁית",
        categories: ["Tanakh", "Alternate"],
        description: nil
    )
    compatibility.prepare(catalogWorks: [genesisWork, competingGenesis])
    try expect(compatibility.canonicalID(for: genesisWork) == 1,
        "the first stable catalog match retains its canonical Otzaria numeric ID")
    try expect(compatibility.canonicalID(for: competingGenesis) == nil,
        "the competing work remains source-qualified instead of overwriting the canonical mapping")

    compatibility.prepare(catalogWorks: [genesisWork, genesisWork])
    try expect(compatibility.canonicalID(for: genesisWork) == 1,
        "duplicate catalog occurrences of the same work retain one canonical identity")

    // Test HTML sanitization for annotation excerpts
    let rawHTML = "<span class=\"hebrew\">בראשית ברא</span><br/>אלהים &amp; שמים"
    let cleanText = rawHTML.readerPlainText
    try expect(cleanText == "בראשית ברא\nאלהים & שמים", "readerPlainText strips tags and decodes entities properly")
}
