import CloudKit
import Foundation

extension AnnotationLocalEditorCloudClient {
    /// Uses only the original configured container/private DB/zone and original
    /// Annotation CKRecord mapping and the additive complete-envelope fields.
    /// It grants no Anytype Space, exchange target or substitute account.
    static func original() -> Self? {
        guard AppConfig.syncsNotesWithICloud else { return nil }
        let core = CloudKitCoreManager.shared
        guard core.isAvailable, let container = core.container, core.privateDatabase != nil else { return nil }
        let observation = AnnotationLocalEditorCloudAccountObservation(center: .default, changedNotification: .CKAccountChanged)
        let lifetime = observation.lifetime
        return .init(account: observation, isPermitted: { AppConfig.syncsNotesWithICloud }, resolveAccount: {
            guard lifetime.isCurrent, AppConfig.syncsNotesWithICloud else { return nil }
            guard try await container.accountStatus() == .available,
                  lifetime.isCurrent, AppConfig.syncsNotesWithICloud else { return nil }
            let identity = try await container.userRecordID()
            guard lifetime.isCurrent, AppConfig.syncsNotesWithICloud else { return nil }
            return try .init(recordName: identity.recordName, zoneName: identity.zoneID.zoneName,
                             ownerName: identity.zoneID.ownerName)
        }, debounce: { annotation in
            guard let recordID = annotation.ckRecordId else { throw AnnotationLocalEditorCloudDeferral.invalidRecord }
            // One operation owns this original two-second debouncer. The shared
            // UUID-only buffer cannot merge different profile/account owners.
            let debouncer = CloudKitUploadDebouncer<Annotation>()
            let result: Result<Annotation, any Error> = await withCheckedContinuation { continuation in
                Task {
                    await debouncer.add(items: [(id: recordID, item: annotation)], completion: nil, debounce: true) { items, callbacks in
                        guard items.count == 1, callbacks.isEmpty, let item = items.first else {
                            continuation.resume(returning: .failure(AnnotationLocalEditorCloudDeferral.invalidRecord))
                            return
                        }
                        continuation.resume(returning: .success(item))
                    }
                }
            }
            // The original debouncer's timer captures weak self. Retain this
            // actual instance through completion, without adding a retain cycle.
            withExtendedLifetime(debouncer) {}
            return try result.get()
        }, uploadDestination: { identity in
            try AnnotationCloudEnvelopeCloudKit.destination(identity: identity, zone: core.zoneId)
        }, upload: { value, authorization in
            await AnnotationCloudEnvelopeCloudKit.upload(value, core: core, authorization: authorization)
        }, workerRequest: {
            core.workerRequestSnapshot()
        }, waitForWorker: {
            try await Task.sleep(for: .seconds(60))
        }, sendWorker: { request in
            await withCheckedContinuation { continuation in
                URLSession.shared.dataTask(with: request) { _, response, error in
                    continuation.resume(returning: AnnotationLocalEditorCloudWorkerResponse.result(
                        response: response, error: error
                    ))
                }.resume()
            }
        })
    }
}
