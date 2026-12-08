import Foundation

@main
struct CallerControls {
    @MainActor
    static func main() async throws {
        guard CommandLine.arguments.count == 3,
              let outcome = CallerOutcome(rawValue: CommandLine.arguments[1]) else {
            preconditionFailure("Expected case and immutable result path")
        }
        var checks: [[String: String]] = []
        func check(_ name: String, _ condition: Bool) {
            checks.append(["name": name, "status": condition ? "PASS" : "FAIL"])
        }
        let provider = ControlledWorkProvider(outcome)
        BackendCoordinator.shared.provider = provider
        let model = LibraryViewModel(books: [
            BooksData(backendLocator: CallerBookLocator(workKey: "Genesis")),
            BooksData(backendLocator: CallerBookLocator(workKey: "Genesis")),
            BooksData(backendLocator: nil),
            BooksData(backendLocator: CallerBookLocator(workKey: "Exodus"))
        ])
        let navigation = iOSNavigationManager(model: model)
        let state = BundleArchiveDownloadProgressState(title: "initial", message: "initial")
        let unrelated = BundleArchiveDownloadProgressState(title: "unrelated", message: "unrelated")
        navigation.activeIntegrationStates = [unrelated, state]
        navigation.begin(state: state)
        check("original caller enters downloading", model.isBulkDownloading)
        check("original caller retains Task", model.bulkDownloadTask != nil)
        guard let task = model.bulkDownloadTask else { preconditionFailure("Missing original Task") }
        await provider.waitUntilEntered()
        check("original compactMap and Set pass actual distinct work keys",
              await provider.workKeys == Set(["Genesis", "Exodus"]))
        check("original provider invoked once", await provider.installCount == 1)
        if outcome.cancelsCaller { task.cancel() }
        await provider.release()
        await task.value
        check("actual caller cancellation state reaches provider return",
              await provider.callerWasCancelledAtReturn == outcome.cancelsCaller)
        check("completion clears downloading", !model.isBulkDownloading)
        check("original navigation completion runs exactly once", model.selectionExitCount == 1)
        check("completion exits selection mode", !model.selectionMode)
        check("completion removes only this integration state",
              navigation.activeIntegrationStates.count == 1 && navigation.activeIntegrationStates.first?.id == unrelated.id)
        check("original navigation alert state has expected error classification",
              (navigation.alertMessage != nil) == (outcome.expectedMessage != nil))
        check("original navigation preserves genuine localized error text",
              navigation.alertMessage?.message == outcome.expectedMessage)
        check("original success path alone refreshes availability",
              LibraryOfflineAvailabilityController.shared.refreshCount == (outcome.completesSuccessfully ? 1 : 0))
        check("original success path alone updates displayed categories",
              model.displayUpdateCount == (outcome.completesSuccessfully ? 1 : 0))
        check("retained Task preserves its actual cancellation flag", task.isCancelled == outcome.cancelsCaller)
        let receipt: [String: Any] = [
            "case": outcome.rawValue, "status": checks.allSatisfy { $0["status"] == "PASS" } ? "PASS" : "FAIL",
            "checks": checks, "assertions": checks.count,
            "actualAlertMessage": navigation.alertMessage?.message as Any? ?? NSNull(),
            "expectedAlertMessage": outcome.expectedMessage as Any? ?? NSNull(),
            "callerCancelled": task.isCancelled,
            "scope": "Original startBulkDownload and handleBulkIntegration methods, explicit model/provider ports; rendered UI and Sefaria installer NOT_RUN"
        ]
        let data = try JSONSerialization.data(withJSONObject: receipt, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: URL(fileURLWithPath: CommandLine.arguments[2]), options: .withoutOverwriting)
        print(String(data: data, encoding: .utf8)!)
        if !checks.allSatisfy({ $0["status"] == "PASS" }) { exit(1) }
    }
}
