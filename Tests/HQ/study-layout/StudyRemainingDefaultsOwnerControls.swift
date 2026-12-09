import Foundation

// The exporter retains the complete original preferences/store and exact
// callback bodies. Reader publication, Book and status presentation are the
// explicit boundaries. The original initializer owns a fresh test-only suite.
@MainActor
enum TestDefaultsBoundary {
    static let storageKey = "study-remaining-defaults-owner"
    static let suiteName: String = {
        let prefix = "OTZStudyRemainingDefaultsOwner."
        guard let name = ProcessInfo.processInfo.environment["OTZ_STUDY_DEFAULTS_SUITE"],
              name.hasPrefix(prefix),
              UUID(uuidString: String(name.dropFirst(prefix.count))) != nil else {
            fatalError("An explicit isolated UserDefaults suite is required")
        }
        return name
    }()
    static let defaults = UserDefaults(suiteName: suiteName)!
}

struct BookBoundary { var catId: Int? }

@MainActor
final class ReaderBoundary {
    var studyLayoutWorkIdentity: TextLocator?
    var currentBook: BookBoundary?
    var studyLayoutPreferences: LibraryStudyLayoutPreferences
    init(work: TextLocator?, category: Int?, preferences: LibraryStudyLayoutPreferences) {
        studyLayoutWorkIdentity = work
        currentBook = category.map { BookBoundary(catId: $0) }
        studyLayoutPreferences = preferences
    }
}

@MainActor
final class OptionsBoundary {
    let viewModel: ReaderBoundary
    var savedMessage: String? = "UNCHANGED_ORIGINAL_STATUS"
    init(_ viewModel: ReaderBoundary) { self.viewModel = viewModel }
    func text(_ english: String, _ hebrew: String) -> String { english }
    func globalAction(work: TextLocator?) -> @MainActor () -> Void {
        return { [self] in
/*__GLOBAL_ACTION__*/
        }
    }
    func restoreAction(work: TextLocator?) -> @MainActor () -> Void {
        return { [self] in
/*__RESTORE_ACTION__*/
        }
    }
}

@main
struct StudyRemainingDefaultsOwnerControls {
    struct Failure: Error { let message: String }

    @MainActor static func main() throws {
        guard CommandLine.arguments.count == 2 else { throw Failure(message: "Pass one named case") }
        let name = CommandLine.arguments[1]
        let isGlobal = name.hasPrefix("global_")
        let isRestore = name.hasPrefix("restore_")
        guard isGlobal || isRestore else { throw Failure(message: "Unknown consumer") }
        let scenario = String(name.dropFirst(isGlobal ? "global_".count : "restore_".count))
        let common: Set<String> = [
            "current", "latest_values", "same_work_new_section", "same_work_new_category",
            "work_changed", "backend_changed", "identity_removed", "identity_appeared",
            "no_identity_unchanged", "fresh_after_change", "independent_reader"
        ]
        guard common.contains(scenario) || (isGlobal && scenario == "future_version_refused") else {
            throw Failure(message: "Unknown case")
        }
        let defaults = TestDefaultsBoundary.defaults
        let suite = TestDefaultsBoundary.suiteName
        guard defaults.persistentDomain(forName: suite) == nil,
              defaults.data(forKey: TestDefaultsBoundary.storageKey) == nil else {
            throw Failure(message: "Dedicated UserDefaults domain must be fresh")
        }
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = LibraryStudyLayoutDefaults.shared
        let work = TextLocator(backend: .otzaria, workKey: "book:11", position: .legacyLine(12))
        let otherWork = TextLocator(backend: .otzaria, workKey: "book:22", position: .legacyLine(44))
        let globalSeed = LibraryStudyLayoutPreferences(mode: .book,
            selectedGroupIDs: ["global/stripped"], commentaryFontSize: 14, columns: 1)
        let categorySeed = LibraryStudyLayoutPreferences(mode: .integrated,
            selectedGroupIDs: ["category/stripped"], commentaryFontSize: 22, columns: 2)
        let nextCategorySeed = LibraryStudyLayoutPreferences(mode: .parallel,
            selectedGroupIDs: ["next-category/stripped"], commentaryFontSize: 30, columns: 3)
        let workSeed = LibraryStudyLayoutPreferences(mode: .page,
            selectedGroupIDs: ["book11/old"], commentaryFontSize: 18, columns: 1,
            syncEnabled: false, activeSourceLocator: work, collapsedSourceIDs: ["old-line"])
        let otherSeed = LibraryStudyLayoutPreferences(mode: .book,
            selectedGroupIDs: ["book22/old"], commentaryFontSize: 36, columns: 2)
        guard store.saveGlobal(globalSeed),
              store.saveCategory(categorySeed, backend: .otzaria, categoryID: 7),
              store.saveCategory(nextCategorySeed, backend: .otzaria, categoryID: 8),
              store.saveWork(otherSeed, work: otherWork) else {
            throw Failure(message: "Original setup write failed")
        }
        if scenario != "same_work_new_category" && !store.saveWork(workSeed, work: work) {
            throw Failure(message: "Original work setup failed")
        }
        let initial = LibraryStudyLayoutPreferences(mode: .parallel,
            selectedGroupIDs: ["book11/live"], rightGroupID: "book11/right", leftGroupID: "book11/left",
            commentaryFontSize: 26, columns: 2, sideFraction: 0.28,
            activeSourceLocator: work, collapsedSourceIDs: ["live-line"], entrySourceCharacterIndex: 17)
        let noInitialIdentity = scenario == "no_identity_unchanged" || scenario == "identity_appeared"
        let reader = ReaderBoundary(work: noInitialIdentity ? nil : work, category: 7, preferences: initial)
        let options = OptionsBoundary(reader)
        let independent = ReaderBoundary(work: otherWork, category: 8, preferences: otherSeed)
        var action = isGlobal ? options.globalAction(work: reader.studyLayoutWorkIdentity)
                              : options.restoreAction(work: reader.studyLayoutWorkIdentity)
        var expectedRestored = workSeed.preset(includingGroups: true)
        var allowed = true
        switch scenario {
        case "current":
            break
        case "latest_values":
            if isGlobal {
                reader.studyLayoutPreferences = .init(mode: .integrated,
                    selectedGroupIDs: ["book11/latest"], commentaryFontSize: 33, columns: 3,
                    sideFraction: 0.31, syncEnabled: false, activeSourceLocator: work,
                    collapsedSourceIDs: ["latest-line"], entrySourceCharacterIndex: 27)
            } else {
                let latest = LibraryStudyLayoutPreferences(mode: .integrated,
                    selectedGroupIDs: ["book11/latest-saved"], commentaryFontSize: 32, columns: 3)
                guard store.saveWork(latest, work: work) else { throw Failure(message: "Latest save failed") }
                expectedRestored = latest.preset(includingGroups: true)
            }
        case "same_work_new_section":
            reader.studyLayoutWorkIdentity = TextLocator(backend: .otzaria,
                workKey: work.workKey, position: .legacyLine(999))
        case "same_work_new_category":
            reader.currentBook = BookBoundary(catId: 8)
            expectedRestored = nextCategorySeed.preset(includingGroups: false)
        case "work_changed":
            reader.studyLayoutWorkIdentity = otherWork
            reader.studyLayoutPreferences = .init(mode: .integrated,
                selectedGroupIDs: ["book22/live"], commentaryFontSize: 41)
            allowed = false
        case "backend_changed":
            reader.studyLayoutWorkIdentity = TextLocator(backend: .sefaria,
                workKey: work.workKey, position: .canonicalRef("Genesis 1:1"))
            reader.studyLayoutPreferences = .init(mode: .integrated,
                selectedGroupIDs: ["other-provider/live"], commentaryFontSize: 41)
            allowed = false
        case "identity_removed":
            reader.studyLayoutWorkIdentity = nil
            reader.studyLayoutPreferences = .init(mode: .integrated, commentaryFontSize: 41)
            allowed = false
        case "identity_appeared":
            reader.studyLayoutWorkIdentity = work
            reader.studyLayoutPreferences = .init(mode: .integrated, commentaryFontSize: 41)
            allowed = false
        case "no_identity_unchanged":
            expectedRestored = globalSeed.preset(includingGroups: false)
        case "fresh_after_change":
            reader.studyLayoutWorkIdentity = otherWork
            reader.studyLayoutPreferences = .init(mode: .integrated,
                selectedGroupIDs: ["book22/fresh"], commentaryFontSize: 39)
            action = isGlobal ? options.globalAction(work: reader.studyLayoutWorkIdentity)
                              : options.restoreAction(work: reader.studyLayoutWorkIdentity)
            expectedRestored = otherSeed.preset(includingGroups: true)
        case "independent_reader":
            independent.studyLayoutWorkIdentity = nil
            independent.studyLayoutPreferences = .init(mode: .page, commentaryFontSize: 46)
        case "future_version_refused":
            defaults.set(Data("{\"version\":2,\"future-payload\":\"preserve exactly\"}".utf8),
                         forKey: TestDefaultsBoundary.storageKey)
        default:
            throw Failure(message: "Unimplemented case")
        }
        let live = reader.studyLayoutPreferences
        let independentBefore = independent.studyLayoutPreferences
        let before = defaults.data(forKey: TestDefaultsBoundary.storageKey)!
        action()
        let after = defaults.data(forKey: TestDefaultsBoundary.storageKey)!
        let freshStore = LibraryStudyLayoutDefaults(defaults: defaults,
            storageKey: TestDefaultsBoundary.storageKey)
        var assertions = 0
        var failures: [String] = []
        func check(_ condition: Bool, _ detail: String) {
            assertions += 1
            if !condition { failures.append(detail) }
        }
        check(independent.studyLayoutPreferences == independentBefore, "Independent reader must remain unchanged")
        if isGlobal {
            check(reader.studyLayoutPreferences == live, "Save Global must not mutate reader preferences")
            if scenario == "future_version_refused" {
                check(after == before, "Original future schema must remain byte-exact")
                check(options.savedMessage == "Layout defaults could not be saved. Existing preferences were preserved.",
                      "Original save refusal must remain truthful")
            } else if allowed {
                check(after != before, "Current global action must save through original store")
                check(freshStore.resolve(work: nil, categoryID: nil) == live.preset(includingGroups: false),
                      "Fresh store must reload latest global visual choices without work identities")
                check(options.savedMessage == "General layout defaults saved.", "Original success message must remain")
                check(freshStore.resolve(work: otherWork, categoryID: 8) == otherSeed.preset(includingGroups: true),
                      "Global save must preserve another work's preset")
            } else {
                check(after == before, "Retired global callback must preserve entire stored snapshot")
                check(freshStore.resolve(work: nil, categoryID: nil) == globalSeed.preset(includingGroups: false),
                      "Retired global callback must not publish another source's preferences")
                check(options.savedMessage == "UNCHANGED_ORIGINAL_STATUS", "Retired callback must not publish success")
            }
        } else {
            check(after == before, "Restore must never modify persisted defaults")
            if allowed {
                check(reader.studyLayoutPreferences == expectedRestored, "Current restore must apply current saved precedence")
                check(reader.studyLayoutPreferences != live, "Current restore must actually replace the live override")
                check(options.savedMessage == nil, "Original restore must clear status")
            } else {
                check(reader.studyLayoutPreferences == live, "Retired restore must preserve new reader's complete preferences")
                check(options.savedMessage == "UNCHANGED_ORIGINAL_STATUS", "Retired restore must preserve status")
            }
            check(freshStore.resolve(work: otherWork, categoryID: 8) == otherSeed.preset(includingGroups: true),
                  "Restore must leave unrelated stored work unchanged")
        }
        let result: [String: Any] = [
            "case": name, "status": failures.isEmpty ? "PASS" : "FAIL",
            "assertions": assertions, "failures": failures, "allowed": allowed,
            "stored_bytes_before": before.count, "stored_bytes_after": after.count,
            "stored_data_unchanged": after == before, "suite": suite,
            "scope": "EXACT_ORIGINAL_CALLBACK_AND_FOUNDATION_STORE_EXPLICIT_READER_BOUNDARY"
        ]
        print(String(decoding: try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]), as: UTF8.self))
        if !failures.isEmpty { exit(1) }
    }
}
