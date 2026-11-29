import Foundation

extension Notification.Name {
    static let otzariaAnnotationNetworkRestored = Notification.Name("otzaria.annotation.network-restored")
}

/// Read the existing durable ledger without opening a note or an SDK account.
/// The captured original profile connection also fences a relaunch/foreground
/// scan; no persisted account identifier is interpreted as a live session.
enum AnnotationOriginalEditorReplayInventory {
    static func rows(connection: AnnotationLocalEditorConnection,
                     digest: any AnnotationExchangeDigesting) throws -> [AnnotationExchangeReplayRow] {
        try connection.database.withSerializedAccess {
            try connection.lifetime.withCurrent {
                var rows: [AnnotationExchangeReplayRow] = []
                try connection.database.transaction {
                    rows = try AnnotationExchangeLedger(database: connection.database, digest: digest)
                        .nativeReplayRows(namespace: AnnotationLocalEditorPersistence.namespace)
                }
                return rows
            }
        }
    }

    static func annotation(for row: AnnotationExchangeReplayRow,
                           connection: AnnotationLocalEditorConnection,
                           digest: any AnnotationExchangeDigesting) throws -> Annotation {
        try connection.database.withSerializedAccess {
            try connection.lifetime.withCurrent {
                var result: Annotation?
                try connection.database.transaction {
                    guard let record = try AnnotationExchangeIdentity.originalRecordID(
                        database: connection.database, annotationUUID: row.link.annotationUUID),
                          let value = try AnnotationCloudEnvelopeStore(connection: connection, digest: digest)
                            .annotation(record: record) else { throw AnnotationLocalEditorError.missingAnnotation }
                    result = value
                }
                guard let result else { throw AnnotationLocalEditorError.missingAnnotation }
                return result
            }
        }
    }
}
