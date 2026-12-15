import Foundation

// Only presentation/reader state is a boundary. Both saved callbacks are
// inserted byte-for-byte by the exporter. The complete original preferences
// and store use their existing UserDefaults initializer with an isolated suite.
@MainActor
enum TestDefaultsBoundary {
    static let storageKey = "study-defaults-owner"
    static let suiteName: String = {
        guard let name = ProcessInfo.processInfo.environment["OTZ_STUDY_DEFAULTS_SUITE"],
              name.hasPrefix("OTZStudyDefaultsOwner."),
              UUID(uuidString: String(name.dropFirst("OTZStudyDefaultsOwner.".count))) != nil else {
            fatalError("An explicit isolated UserDefaults suite is required")
        }
        return name
    }()
    static let defaults = UserDefaults(suiteName: suiteName)!
}

struct BookBoundary {
    var catId: Int?
}

@MainActor
final class ReaderBoundary {
    var studyLayoutWorkIdentity: TextLocator?
    var currentBook: BookBoundary?
    var studyLayoutPreferences: LibraryStudyLayoutPreferences
    init(work: TextLocator, category: Int, preferences: LibraryStudyLayoutPreferences) {
        studyLayoutWorkIdentity = work
        currentBook = BookBoundary(catId: category)
        studyLayoutPreferences = preferences
    }
}

@MainActor
final class OptionsBoundary {
    let viewModel: ReaderBoundary
    var savedMessage: String? = "UNCHANGED_ORIGINAL_STATUS"
    init(_ viewModel: ReaderBoundary) { self.viewModel = viewModel }
    func text(_ english: String, _ hebrew: String) -> String { english }
    func workAction(work: TextLocator) -> @MainActor () -> Void {
        return { [self] in
/*__WORK_ACTION__*/
        }
    }
    func categoryAction(work: TextLocator, category: Int) -> @MainActor () -> Void {
        return { [self] in
/*__CATEGORY_ACTION__*/
        }
    }
}

@main
struct StudyDefaultsOwnerControls {
    @MainActor static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            throw Failure(message: "Pass exactly one named case")
        }
        let name = CommandLine.arguments[1]
        let known: Set<String> = [
            "work_equivalent_key", "category_equivalent_key", "work_current", "work_latest_preferences", "work_same_work_new_section",
            "work_same_work_new_category", "work_changed_work", "work_changed_backend",
            "work_missing_identity", "category_current", "category_latest_preferences",
            "category_same_work_new_section", "category_changed_work",
            "category_changed_backend", "category_changed_category",
            "category_missing_identity", "category_missing_category"
        ]
        guard known.contains(name) else { throw Failure(message: "Unknown case") }
        let defaults = TestDefaultsBoundary.defaults
        let suite = TestDefaultsBoundary.suiteName
        guard defaults.persistentDomain(forName: suite) == nil,
              defaults.data(forKey: TestDefaultsBoundary.storageKey) == nil else {
            throw Failure(message: "The dedicated UserDefaults domain must be fresh")
        }
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = LibraryStudyLayoutDefaults.shared
        let work = TextLocator(backend: .otzaria, workKey: name.hasSuffix("_equivalent_key") ? "book:\u{E9}" : "book:11", position: .legacyLine(12))
        let category = 7
        let old = LibraryStudyLayoutPreferences(mode: .page, selectedGroupIDs: ["old/rashi"],
            commentaryFontSize: 18, columns: 1, sideFraction: 0.20)
        let initial = LibraryStudyLayoutPreferences(mode: .parallel, selectedGroupIDs: ["book11/rashi"],
            commentaryFontSize: 26, columns: 2, sideFraction: 0.28)
        let isCategory = name.hasPrefix("category_")
        guard store.saveGlobal(.init(mode: .book, commentaryFontSize: 14)),
              (isCategory ? store.saveCategory(old, backend: work.backend, categoryID: category)
                          : store.saveWork(old, work: work)) else {
            throw Failure(message: "Original setup write failed")
        }
        let reader = ReaderBoundary(work: work, category: category, preferences: initial)
        let options = OptionsBoundary(reader)
        let action = isCategory ? options.categoryAction(work: work, category: category)
                                : options.workAction(work: work)
        let allowed: Bool
        switch name {
        case "work_current", "category_current":
            allowed = true
        case "work_latest_preferences", "category_latest_preferences":
            reader.studyLayoutPreferences = .init(mode: .integrated,
                selectedGroupIDs: ["book11/latest"], commentaryFontSize: 33, columns: 3)
            allowed = true
        case "work_same_work_new_section", "category_same_work_new_section":
            reader.studyLayoutWorkIdentity = TextLocator(backend: work.backend,
                workKey: work.workKey, position: .legacyLine(999))
            allowed = true
        case "work_same_work_new_category":
            reader.currentBook = BookBoundary(catId: 8)
            allowed = true
        case "work_equivalent_key", "category_equivalent_key":
            reader.studyLayoutWorkIdentity = TextLocator(backend: work.backend,
                workKey: "book:e\u{301}", position: work.position)
            reader.studyLayoutPreferences = .init(mode: .integrated, commentaryFontSize: 41)
            allowed = false
        case "work_changed_work", "category_changed_work":
            reader.studyLayoutWorkIdentity = TextLocator(backend: work.backend,
                workKey: "book:22", position: .legacyLine(44))
            reader.studyLayoutPreferences = .init(mode: .integrated,
                selectedGroupIDs: ["foreign-book/commentary"], commentaryFontSize: 41)
            allowed = false
        case "work_changed_backend", "category_changed_backend":
            reader.studyLayoutWorkIdentity = TextLocator(
                backend: isCategory ? .sefaria : .sefariaEmbedded,
                workKey: work.workKey, position: .canonicalRef("Genesis 1:1"))
            reader.studyLayoutPreferences = .init(mode: .integrated,
                selectedGroupIDs: ["foreign-provider/commentary"], commentaryFontSize: 41)
            allowed = false
        case "work_missing_identity", "category_missing_identity":
            reader.studyLayoutWorkIdentity = nil
            reader.studyLayoutPreferences = .init(mode: .integrated, commentaryFontSize: 41)
            allowed = false
        case "category_changed_category":
            reader.currentBook = BookBoundary(catId: 8)
            reader.studyLayoutPreferences = .init(mode: .integrated, commentaryFontSize: 41)
            allowed = false
        case "category_missing_category":
            reader.currentBook = nil
            reader.studyLayoutPreferences = .init(mode: .integrated, commentaryFontSize: 41)
            allowed = false
        default:
            throw Failure(message: "Unimplemented case")
        }
        let live = reader.studyLayoutPreferences
        let before = defaults.data(forKey: TestDefaultsBoundary.storageKey)!
        action()
        let after = defaults.data(forKey: TestDefaultsBoundary.storageKey)!
        let freshStore = LibraryStudyLayoutDefaults(defaults: defaults,
            storageKey: TestDefaultsBoundary.storageKey)
        let restored = freshStore.resolve(work: work, categoryID: category)
        var assertions = 0
        var failures: [String] = []
        func check(_ condition: Bool, _ detail: String) {
            assertions += 1
            if !condition { failures.append(detail) }
        }
        check(reader.studyLayoutPreferences == live, "Callback must not mutate current reader preferences")
        if allowed {
            check(after != before, "Same-owner callback must write through original store")
            check(restored.mode == live.mode, "Current mode must be saved")
            check(restored.commentaryFontSize == live.commentaryFontSize, "Latest current size must be saved")
            check(restored.selectedGroupIDs == (isCategory ? nil : live.selectedGroupIDs),
                  "Original work/category group policy must be retained")
            check(restored.activeSourceLocator == nil && restored.collapsedSourceIDs.isEmpty,
                  "Original preset has no reading position")
            check(options.savedMessage != "UNCHANGED_ORIGINAL_STATUS", "Successful original status message must update")
        } else {
            check(after == before, "Retired callback must preserve the entire original stored data")
            check(restored.mode == old.mode && restored.commentaryFontSize == old.commentaryFontSize,
                  "Old owner preset must not receive the new reader's values")
            check(restored.selectedGroupIDs == (isCategory ? nil : old.selectedGroupIDs),
                  "Foreign commentary identities must not enter the old owner's preset")
            check(options.savedMessage == "UNCHANGED_ORIGINAL_STATUS", "Rejected callback must not publish success")
        }
        let result: [String: Any] = [
            "case": name, "status": failures.isEmpty ? "PASS" : "FAIL",
            "assertions": assertions, "failures": failures, "allowed": allowed,
            "stored_bytes_before": before.count, "stored_bytes_after": after.count,
            "stored_data_unchanged": after == before, "suite": suite,
            "scope": "ORIGINAL_CALLBACK_AND_FOUNDATION_STORE_WITH_EXPLICIT_READER_PRESENTATION_BOUNDARY"
        ]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
        print(String(decoding: data, as: UTF8.self))
        if !failures.isEmpty { exit(1) }
    }
    struct Failure: Error { let message: String }
}
