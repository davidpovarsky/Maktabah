#if os(iOS)
import Core
import FeedbackUI
import SwiftUI

/// Builds the "Report a Problem" report from the app's own state, using
/// iTorahDiagnosticsKit (MPL 2.0). Only closed values leave this file: never
/// notes, searches, history, book names, paths, release tags or error text.
/// The user sees the report and shares it themselves; nothing is sent from here.
@MainActor
final class MaayanotDiagnosticsReport: HostDiagnosticsAdapter {
    typealias Status = HostDiagnosticsSnapshot.LibraryStatus

    /// Owned here because the report sheet holds it weakly.
    let privacy = DiagnosticsPrivacy()
    private let library: Status

    private init(library: Status) {
        self.library = library
    }

    func snapshot() -> HostDiagnosticsSnapshot {
        let system = ProcessInfo.processInfo.operatingSystemVersion
        return HostDiagnosticsSnapshot(
            os: .init(major: UInt16(clamping: system.majorVersion),
                      minor: UInt16(clamping: system.minorVersion),
                      patch: UInt16(clamping: system.patchVersion)),
            build: (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String)
                .flatMap(UInt32.init) ?? 0,
            library: library
        )
    }

    /// Reads local state once, as the search data page does, without network
    /// access, downloads or repairs. The books, dictionary and the two indexes
    /// are the shared search data, whichever library is active.
    static func current() async -> MaayanotDiagnosticsReport {
        let active = library(BackendCoordinator.shared.activeBackendID)
        let databasePath = OtzariaMaktabahBridge.shared.databasePath
        let zayitDatabase = ZayitSearchExistingDatabaseProvider.currentURL
        let manifestURL = OtzariaDatabaseAccessController.shared.source == .managedInternal
            ? (try? OtzariaDatabaseStorage())?.installationManifestURL : nil
        let local = await Task.detached(priority: .userInitiated) {
            LocalState(databasePath: databasePath, manifestURL: manifestURL)
        }.value
        let zayit = await ZayitSearchArtifactService.shared.status(databaseURL: zayitDatabase)
        return MaayanotDiagnosticsReport(library: Status(
            active: active,
            books: local.books,
            dictionary: local.dictionary,
            otzariaIndex: local.otzariaIndex,
            zayitIndex: zayitIndex(zayit, lastAttempt: ZayitSearchDataController.shared.state,
                                   hasBooks: local.books == .ready),
            release: local.release
        ))
    }

    nonisolated static func library(_ id: BackendID) -> Status.Library {
        switch id {
        case .otzaria: .otzaria
        case .sefaria: .sefaria
        case .sefariaEmbedded: .sefariaEmbedded
        }
    }

    /// Mirrors the search data page; a failed install shown there stays failed here.
    nonisolated static func zayitIndex(_ state: ZayitSearchPackageState,
                                       lastAttempt: ZayitSearchPackageState,
                                       hasBooks: Bool) -> Status.Component {
        switch state {
        case .ready, .updateAvailable: return .ready
        case .repairRequired: return .needsRepair
        case .incompatible: return hasBooks ? .needsRepair : .missing
        case .failed: return .failed
        case .notInstalled, .available:
            if case .failed = lastAttempt { return .failed }
            return .missing
        case .discovering, .downloading, .installing: return .unknown
        }
    }

    /// Only the number of a tag such as "v32-20261010190601".
    nonisolated static func release(tag: String) -> UInt32? {
        OtzariaLibraryUpdatePolicy.version(in: tag).flatMap { UInt32(exactly: $0) }
    }

    private struct LocalState: Sendable {
        let books: Status.Component
        let dictionary: Status.Component
        let otzariaIndex: Status.Component
        let release: UInt32?

        init(databasePath: String?, manifestURL: URL?) {
            let path = databasePath.flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil }
            books = path == nil ? .missing : .ready
            dictionary = OtzariaMagicDictionaryManager.shared.validatedDatabaseURL == nil ? .missing : .ready
            otzariaIndex = path.map(Self.otzariaIndex) ?? .missing
            release = manifestURL
                .flatMap { try? Data(contentsOf: $0) }
                .flatMap { try? JSONDecoder().decode(OtzariaDatabaseInstallationManifest.self, from: $0) }
                .flatMap { MaayanotDiagnosticsReport.release(tag: $0.releaseTag) }
        }

        /// The same readiness proof as the search data page.
        private static func otzariaIndex(databasePath: String) -> Status.Component {
            let manager = OtzariaSearchIndexManager.shared
            do {
                _ = try manager.validateCurrentIndex(databasePath: databasePath)
                return .ready
            } catch is ITorahStorageLock.AcquisitionError {
                return .unknown
            } catch {
                return FileManager.default.fileExists(atPath: manager.indexURL(for: databasePath).path)
                    ? .needsRepair : .missing
            }
        }
    }
}

/// The settings row. Each tap reads the state once and opens the kit's sheet;
/// closing the sheet discards the report.
struct ReportProblemRow: View {
    private struct Presented: Identifiable {
        let id = UUID()
        let report: MaayanotDiagnosticsReport
    }

    @State private var presented: Presented?
    @State private var isPreparing = false

    var body: some View {
        Button {
            guard !isPreparing else { return }
            isPreparing = true
            Task {
                presented = Presented(report: await MaayanotDiagnosticsReport.current())
                isPreparing = false
            }
        } label: {
            HStack {
                Text(.Setting.reportProblem)
                    .foregroundStyle(Color.primary)
                Spacer()
                if isPreparing { ProgressView() }
            }
            .contentShape(.rect)
        }
        .disabled(isPreparing)
        .accessibilityIdentifier("settings-report-problem")
        .sheet(item: $presented) { item in
            HostReportView(privacy: item.report.privacy, hostAdapter: item.report,
                           wording: .plain, colors: HostReportColors(background: .appBackground))
                .themeTint()
        }
    }
}

/// MPL 2.0 notice for the credits page.
struct DiagnosticsKitLicenseSection: View {
    var body: some View {
        ThemeSection("Problem reports") {
            Text(verbatim: "The problem report uses iTorahDiagnosticsKit. Parts of it are adapted from Yuedu-reader by CHANG-JUI-LIN and are licensed under the Mozilla Public License 2.0.")
            Link("Mozilla Public License 2.0", destination: URL(string: "https://mozilla.org/MPL/2.0/")!)
            Link("Yuedu-reader", destination: URL(string: "https://github.com/CHANG-JUI-LIN/Yuedu-reader")!)
        }
    }
}
#endif
