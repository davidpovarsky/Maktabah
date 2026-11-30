import Foundation

struct OtzariaDatabaseStorage: Sendable {
    static let safetyReserve: Int64 = 1_073_741_824
    // The current production frame expands slightly above 5x. Use 6x before
    // the archive header is available so the 1 GiB safety reserve stays intact.
    static let unknownOutputMultiplier: Int64 = 6

    let appSupportRoot: URL
    let downloadsRoot: URL
    let profileID: String

    init(profileID: String = OtzariaDataProfileRegistry.activeProfileID) throws {
        self.profileID = profileID
        self.appSupportRoot = ITorahSharedContainer.sharedRootURL
        self.downloadsRoot = OtzariaProfileStorage.downloadsRoot(
            base: ITorahSharedContainer.downloadsRootURL,
            component: .database,
            profileID: profileID
        )
    }

    init(appSupportRoot: URL, downloadsRoot: URL, profileID: String = OtzariaDataProfileRegistry.activeProfileID) {
        self.appSupportRoot = appSupportRoot
        self.downloadsRoot = downloadsRoot
        self.profileID = profileID
    }

    var otzariaRoot: URL {
        OtzariaProfileStorage.applicationSupportRoot(
            base: appSupportRoot,
            component: .database,
            profileID: profileID
        )
    }

    var finalDatabaseURL: URL {
        otzariaRoot.appendingPathComponent("seforim.db")
    }

    var stagingDatabaseURL: URL {
        otzariaRoot.appendingPathComponent("seforim.db.installing")
    }

    func uniqueStagingDatabaseURL() -> URL {
        otzariaRoot.appendingPathComponent("seforim.db.installing-\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString)")
    }

    var previousDatabaseURL: URL {
        otzariaRoot.appendingPathComponent("seforim.db.previous")
    }

    var installationManifestURL: URL {
        otzariaRoot.appendingPathComponent("seforim-installation.json")
    }

    var pendingInstallationManifestURL: URL {
        otzariaRoot.appendingPathComponent("seforim-installation.json.installing")
    }

    var previousInstallationManifestURL: URL {
        otzariaRoot.appendingPathComponent("seforim-installation.json.previous")
    }

    func prepareDirectories() throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: otzariaRoot, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: downloadsRoot, withIntermediateDirectories: true)
        try excludeFromBackup(otzariaRoot)
        try excludeFromBackup(downloadsRoot)
    }

    func preflightDownload(release: OtzariaLibraryRelease, existingPart: Int64) throws {
        try requireAvailableCapacity(
            Self.requiredDownloadCapacity(release: release, existingPart: existingPart),
            at: downloadsRoot
        )
    }

    static func requiredDownloadCapacity(release: OtzariaLibraryRelease, existingPart: Int64) -> Int64 {
        let archiveBytes = max(0, release.compressedSize)
        let remaining = archiveBytes - min(max(0, existingPart), archiveBytes)
        let output = archiveBytes.multipliedReportingOverflow(by: unknownOutputMultiplier)
        guard !output.overflow else { return Int64.max }
        // Parts remain available for resume until the assembled archive is verified
        // and installed, so allow both copies at the peak of assembly.
        let assembly = release.multipart == nil ? 0 : archiveBytes
        return [remaining, output.partialValue, assembly, safetyReserve].reduce(0) { total, bytes in
            let sum = total.addingReportingOverflow(bytes)
            return sum.overflow ? Int64.max : sum.partialValue
        }
    }

    func preflightExtraction(compressedSize: Int64, expectedOutput: Int64?) throws {
        let outputEstimate = expectedOutput ?? multipliedWithoutOverflow(
            compressedSize,
            by: Self.unknownOutputMultiplier
        )
        let existingFinal = Self.fileSizeIfPresent(finalDatabaseURL)
        try requireAvailableCapacity(
            Self.requiredExtractionCapacity(
                outputEstimate: outputEstimate,
                existingFinalSize: existingFinal
            ),
            at: otzariaRoot
        )
    }

    // Replacing an existing managed database can temporarily retain the old
    // file as the rollback copy while the new staging file is present. Count
    // both conservatively; APFS clone/rename behavior is not assumed.
    static func requiredExtractionCapacity(
        outputEstimate: Int64,
        existingFinalSize: Int64
    ) -> Int64 {
        let (files, filesOverflow) = outputEstimate.addingReportingOverflow(existingFinalSize)
        let safeFiles = filesOverflow ? Int64.max / 2 : files
        let (total, totalOverflow) = safeFiles.addingReportingOverflow(safetyReserve)
        return totalOverflow ? Int64.max : total
    }

    func excludeFromBackup(_ url: URL) throws {
        var mutableURL = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try mutableURL.setResourceValues(values)
    }

    func availableCapacity(at url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey,
        ]
        guard let values = try? url.resourceValues(forKeys: keys) else { return 0 }
        if let important = values.volumeAvailableCapacityForImportantUsage { return important }
        if let fallback = values.volumeAvailableCapacity { return Int64(fallback) }
        return 0
    }

    private func requireAvailableCapacity(_ required: Int64, at url: URL) throws {
        let available = availableCapacity(at: url)
        guard available > 0, available >= required else {
            throw OtzariaDatabaseBootstrapError.insufficientDiskSpace(
                required: required,
                available: max(0, available)
            )
        }
    }

    private func multipliedWithoutOverflow(_ value: Int64, by multiplier: Int64) -> Int64 {
        let (result, overflow) = value.multipliedReportingOverflow(by: multiplier)
        return overflow ? Int64.max / 2 : result
    }
    private static func fileSizeIfPresent(_ url: URL) -> Int64 {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes?[.size] as? NSNumber)?.int64Value ?? 0
    }
}
