import Foundation
import SwiftUI

struct FixtureTargetAnnotation: Equatable {
    let contentId: Int
    let rangeDiacritics: NSRange
}

extension Setup {
    func twoRows() {
        reader.contentText = "מקור ראשון\nמקור שני"
        let locator = reader.currentLocator!
        let second = ReaderViewModel.locator(locator.backend, work: locator.workKey, unit: 8)
        let ns = reader.contentText as NSString
        let newline = ns.range(of: "\n").location
        let ranges = [NSRange(location: 0, length: newline),
                      NSRange(location: newline + 1, length: ns.length - newline - 1)]
        let locators = [locator, second]
        let segments = zip(locators, ranges).map {
            LibraryTextSegment(locator: $0.0, heRef: "מקור", primaryText: ns.substring(with: $0.1),
                               translation: "Source translation")
        }
        let section = LibraryTextSection(locator: locator, displayRef: "Source", heRef: "מקור",
            segments: segments, previous: nil, next: nil, versions: [], links: [], origin: .remote)
        reader.backendSection = section
        reader.backendRenderModel = RenderModel(text: reader.contentText,
            renderedSegments: zip(locators, ranges).map { .init(locator: $0.0, range: $0.1) })
        ProviderDelivery.shared.sectionValue = section
    }
}

enum PaneAction: String, CaseIterable {
    case sourceCollapse, sourceTap, sourceManual, sourceVisible, sourceFocus
    case sourceActive, sourceAnnotation, sourceAppear, sourceRequest
    case commentaryPick, commentaryResume, commentaryManual, commentaryFollow, commentarySync

    func originalRejects(_ transition: String) -> Bool {
        if transition == "before-task" {
            return [.sourceTap, .sourceManual, .sourceVisible, .commentaryPick].contains(self)
        }
        return transition == "after-publication" && self == .commentaryPick
    }
}

@MainActor final class PaneTrial {
    let setup: Setup
    var source: SourceBoundary!
    var commentary: CommentaryBoundary!
    var originalAuthority: (() -> Bool)!

    init(_ backend: BackendID) { setup = Setup(backend) }

    func prepare(_ action: PaneAction) async {
        setup.twoRows()
        await setup.ready()
        var preferences = setup.reader.studyLayoutPreferences
        preferences.activeSourceLocator = setup.model.blocks[1].locator
        if action.rawValue.hasPrefix("commentary") { preferences.mode = .parallel }
        preferences.syncEnabled = true
        setup.reader.studyLayoutPreferences = preferences
        setup.reader.preferenceWrites = 0
        originalAuthority = setup.host.sourceAuthority()
        source = SourceBoundary(reader: setup.reader, model: setup.model, sourceIsCurrent: originalAuthority)
        commentary = CommentaryBoundary(reader: setup.reader, model: setup.model, side: .all,
            selectedGroups: setup.model.selectedGroupIDs(preferences), sourceIsCurrent: originalAuthority)
        commentary.followsSource = ![.commentaryPick, .commentaryResume, .commentarySync].contains(action)
        commentary.visibleSourceID = "previous-commentary"
        source.visibleSourceID = "previous-source"
    }

    func transition(_ kind: String) async {
        if kind == "book" {
            var p = setup.reader.studyLayoutPreferences; p.mode = .book
            setup.reader.studyLayoutPreferences = p
        } else if kind == "same-source-retry" {
            setup.host.originalReload()
            setup.twoRows(); await setup.model.load(setup.reader)
        } else {
            setup.mutate("edition")
            if kind == "after-publication" {
                setup.twoRows(); await setup.model.load(setup.reader)
            }
        }
        var p = setup.reader.studyLayoutPreferences
        p.activeSourceLocator = setup.model.blocks[1].locator
        setup.reader.studyLayoutPreferences = p
    }

    func capture(_ action: PaneAction) -> () -> Void {
        let first = setup.model.blocks[0]
        switch action {
        case .sourceCollapse: return source.collapse(first)
        case .sourceTap:
            let callback = source.tap(first); return { callback(1) }
        case .sourceManual:
            let callback = source.manual(); return { callback(.idle, .interacting) }
        case .sourceVisible:
            let callback = source.visible(); return { callback(nil, first.id) }
        case .sourceFocus:
            let callback = source.selected(); return { callback(nil, first.locator) }
        case .sourceActive:
            let callback = source.active(); return { callback(nil, first.locator) }
        case .sourceAnnotation:
            let callback = source.annotation()
            return { callback(nil, FixtureTargetAnnotation(contentId: 7, rangeDiacritics: .init(location: 0, length: 1))) }
        case .sourceAppear: return source.appear()
        case .sourceRequest:
            let callback = source.request(); return { callback("old", "new") }
        case .commentaryPick:
            let binding = commentary.currentSelection()
            let selected = setup.model.groups[1].id
            return { binding.wrappedValue = selected }
        case .commentaryResume: return commentary.resume()
        case .commentaryManual:
            let callback = commentary.manual(); return { callback(.idle, .interacting) }
        case .commentaryFollow: return commentary.followAction()
        case .commentarySync:
            let callback = commentary.sync(); return { callback(false, true) }
        }
    }

    var effects: PaneEffects {
        .init(preferences: setup.reader.studyLayoutPreferences, writes: setup.reader.preferenceWrites,
            clearCalls: setup.reader.clearCalls, annotation: setup.reader.targetAnnotation,
            annotationEvent: setup.reader.annotationEvent, taps: setup.reader.taps,
            inspector: setup.reader.readerInspectorVisible, selection: setup.reader.selectedSegmentLocator,
            sourceVisible: source.visibleSourceID, commentaryVisible: commentary.visibleSourceID,
            follows: commentary.followsSource)
    }
}

struct PaneEffects: Equatable {
    let preferences: LibraryStudyLayoutPreferences
    let writes: Int
    let clearCalls: Int
    let annotation: FixtureTargetAnnotation?
    let annotationEvent: Int?
    let taps: [Int]
    let inspector: Bool
    let selection: TextLocator?
    let sourceVisible: String?
    let commentaryVisible: String?
    let follows: Bool
}

@main struct PaneAuthorityChecks {
    @MainActor static func main() async throws {
        let reporter = Reporter()
        for backend in BackendID.allCases {
            for action in PaneAction.allCases {
                let current = PaneTrial(backend); await current.prepare(action)
                let before = current.effects
                current.capture(action)()
                reporter.check(current.effects != before,
                    "\(backend.rawValue)/current/\(action.rawValue) preserves original action")
                for transition in ["before-task", "after-publication", "same-source-retry", "book"] {
                    let trial = PaneTrial(backend); await trial.prepare(action)
                    let callback = trial.capture(action)
                    await trial.transition(transition)
                    reporter.check(!trial.originalAuthority(),
                        "\(backend.rawValue)/\(transition)/\(action.rawValue)/original host identity is retired")
                    let before = trial.effects
                    callback()
                    reporter.check(trial.effects == before,
                        "\(backend.rawValue)/\(transition)/\(action.rawValue)/retained child has no effect",
                        regression: !action.originalRejects(transition))
                }
            }
            await pullChecks(backend, reporter)
        }
        struct Report: Codable {
            let scope: String
            let checks: [Check]
            let total: Int
            let passed: Int
            let failed: Int
            let pendingProviderCallbacks: Int
            let nativeUIExecuted: Bool
            let originalProviderExecuted: Bool
        }
        let checks = reporter.checks
        let report = Report(scope: "EXACT_ORIGINAL_PANE_ACTIONS_AND_PULL_PHASE_COMPONENT",
            checks: checks, total: checks.count, passed: checks.filter(\.passed).count,
            failed: checks.filter { !$0.passed }.count,
            pendingProviderCallbacks: ProviderDelivery.shared.pending == nil ? 0 : 1,
            nativeUIExecuted: false, originalProviderExecuted: false)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(report).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
    }

    @MainActor static func pullSetup(_ backend: BackendID) async -> (Setup, PullBoundary) {
        let s = Setup(backend); s.twoRows(); await s.ready()
        return (s, PullBoundary(reader: s.reader, sourceIsCurrent: s.host.sourceAuthority()))
    }

    @MainActor static func pullChecks(_ backend: BackendID, _ r: Reporter) async {
        for value in [CGFloat(-140), -110, -109, 0, 109, 110, 140] {
            let (s, pull) = await pullSetup(backend)
            pull.phase()(.idle, .interacting)
            pull.geometry()(0, value)
            pull.phase()(.interacting, .decelerating)
            pull.phase()(.interacting, .idle)
            r.check(s.reader.previousCalls == (value < -110 ? 1 : 0) &&
                    s.reader.nextCalls == (value > 110 ? 1 : 0) &&
                    !pull.isInteracting && pull.currentOverscroll == 0,
                "\(backend.rawValue)/pull/current/\(value)/exact original threshold and single release")
        }
        do {
            let (s, pull) = await pullSetup(backend)
            pull.phase()(.idle, .interacting); pull.geometry()(0, 140)
            pull.geometry()(140, 0); pull.phase()(.interacting, .idle)
            r.check(s.reader.nextCalls == 0 && s.reader.previousCalls == 0 &&
                    !pull.isInteracting && pull.currentOverscroll == 0,
                "\(backend.rawValue)/pull/current/cancelled pull returned within edge")
        }
        do {
            let (s, pull) = await pullSetup(backend)
            pull.geometry()(0, 140); pull.phase()(.tracking, .idle)
            r.check(s.reader.nextCalls == 0 && s.reader.previousCalls == 0 &&
                    !pull.isInteracting && pull.currentOverscroll == 0,
                "\(backend.rawValue)/pull/current/noninteracting geometry cannot navigate")
        }
        do {
            let (s, pull) = await pullSetup(backend)
            pull.phase()(.idle, .interacting); pull.geometry()(0, 140)
            let rebound = pull.replacingAuthority(s.host.sourceAuthority())
            rebound.phase()(.interacting, .idle)
            r.check(s.reader.nextCalls == 1 && s.reader.previousCalls == 0 &&
                    !rebound.isInteracting && rebound.currentOverscroll == 0,
                "\(backend.rawValue)/pull/current/new closure for same publication retains gesture")
        }
        for transition in ["before-task", "after-publication", "same-source-retry", "book"] {
            for replacement in ["old-callback", "new-release", "new-geometry"] {
                if transition == "before-task" || transition == "book" {
                    if replacement != "old-callback" { continue }
                }
                let (s, pull) = await pullSetup(backend)
                let originalPhase = pull.phase()
                originalPhase(.idle, .interacting); pull.geometry()(0, 140)
                if transition == "book" {
                    var p = s.reader.studyLayoutPreferences; p.mode = .book
                    s.reader.studyLayoutPreferences = p
                } else if transition == "same-source-retry" {
                    s.host.originalReload(); s.twoRows(); await s.model.load(s.reader)
                } else {
                    s.mutate("edition")
                    if transition == "after-publication" { s.twoRows(); await s.model.load(s.reader) }
                }
                let rebound = pull.replacingAuthority(s.host.sourceAuthority())
                if replacement == "new-geometry" { rebound.geometry()(140, 180) }
                if replacement == "old-callback" { originalPhase(.interacting, .idle) }
                else { rebound.phase()(.interacting, .idle) }
                r.check(s.reader.nextCalls == 0 && s.reader.previousCalls == 0 &&
                        !rebound.isInteracting && rebound.currentOverscroll == 0,
                    "\(backend.rawValue)/pull/\(transition)/\(replacement)/old gesture cannot navigate current source",
                    regression: true)
                if replacement != "old-callback" {
                    rebound.phase()(.idle, .interacting); rebound.geometry()(0, -140)
                    rebound.phase()(.interacting, .idle)
                    r.check(s.reader.previousCalls == 1 &&
                            !rebound.isInteracting && rebound.currentOverscroll == 0,
                        "\(backend.rawValue)/pull/\(transition)/\(replacement)/fresh gesture remains usable")
                }
            }
        }
        do {
            let (_, pull) = await pullSetup(backend)
            pull.phase()(.idle, .interacting); pull.geometry()(0, 140)
            pull.disappear()()
            r.check(!pull.isInteracting && pull.currentOverscroll == 0 && !pull.hasCapturedAuthority,
                "\(backend.rawValue)/pull/disappear retires only local gesture state", regression: true)
        }
    }
}
