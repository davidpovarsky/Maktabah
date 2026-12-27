import Foundation

/// Only the notes database owns these tables. sync_pending and its exact CloudKit ACK stay independent.
struct AnnotationSyncQueue {
    let db: SQLiteDatabase

    struct CloudDelete: Equatable, Sendable {
        let change: Int64
        let modified: Int64

        func protectsRemote(_ note: Annotation) -> Bool {
            (note.lastModified ?? 0) > modified / 1000
        }
    }

    // One row per live note, plus recent deletions. Never evict an unsent deletion of an active channel.
    private static let limit = 10_000

    func install() throws {
        try db.transaction {
            for sql in [
                "CREATE TABLE IF NOT EXISTS note_channels (id INTEGER PRIMARY KEY, account TEXT, cloud INTEGER NOT NULL, importing INTEGER NOT NULL, migrated INTEGER NOT NULL, refetch INTEGER NOT NULL)",
                "INSERT OR IGNORE INTO note_channels VALUES (1,NULL,1,0,0,0)",
                "CREATE TABLE IF NOT EXISTS itorah_pending (change INTEGER PRIMARY KEY AUTOINCREMENT, record TEXT UNIQUE NOT NULL, operation TEXT NOT NULL, modified INTEGER NOT NULL)",
                "CREATE TABLE IF NOT EXISTS note_deletions (record TEXT PRIMARY KEY, modified INTEGER NOT NULL, forwarded INTEGER NOT NULL, deferred INTEGER NOT NULL DEFAULT 0)",
                "CREATE INDEX IF NOT EXISTS note_deleted_time ON note_deletions(modified)",
                "CREATE TABLE IF NOT EXISTS note_cloud_copy (record TEXT PRIMARY KEY, verify INTEGER NOT NULL, dirty INTEGER NOT NULL, observed INTEGER)",
            ] { try db.execute(query: sql) }

            if !db.tableColumns(tableName: "note_cloud_copy").contains("observed") {
                try db.execute(query: "ALTER TABLE note_cloud_copy ADD COLUMN observed INTEGER")
                try db.execute(query: "DROP TRIGGER IF EXISTS note_local_delete")
            }

            // Extensions use a different defaults domain. SQLite serializes this flag with every writer.
            for event in ["INSERT", "UPDATE"] {
                try db.execute(query: """
                    CREATE TRIGGER IF NOT EXISTS note_local_\(event) AFTER \(event) ON annotations
                    WHEN NEW.ckRecordId IS NOT NULL AND (SELECT importing=0 FROM note_channels)
                    BEGIN
                      UPDATE note_cloud_copy SET dirty=1 WHERE record=NEW.ckRecordId;
                      DELETE FROM sync_pending WHERE ck_record_id=NEW.ckRecordId AND operation='delete';
                      INSERT OR REPLACE INTO itorah_pending(record,operation,modified)
                        SELECT NEW.ckRecordId,'upload',coalesce(NEW.lastModified,0)*1000
                        FROM note_channels WHERE account IS NOT NULL;
                    END
                    """)
            }
            // A CloudKit-only delete covers the version the deleter saw. The account carries an explicit deletion clock.
            try db.execute(query: """
                CREATE TRIGGER IF NOT EXISTS note_local_delete AFTER DELETE ON annotations
                WHEN OLD.ckRecordId IS NOT NULL AND (SELECT importing=0 FROM note_channels)
                BEGIN
                  DELETE FROM note_cloud_copy WHERE record=OLD.ckRecordId;
                  INSERT OR REPLACE INTO note_deletions VALUES
                    (OLD.ckRecordId,max(coalesce(OLD.lastModified,0),
                       CASE WHEN (SELECT account IS NULL AND cloud=1 FROM note_channels) THEN 0
                            ELSE cast(strftime('%s','now') as integer) END)*1000+999,0,
                     (SELECT account IS NULL FROM note_channels));
                  INSERT OR REPLACE INTO itorah_pending(record,operation,modified)
                    SELECT record,'delete',modified FROM note_deletions WHERE record=OLD.ckRecordId
                    AND (SELECT account IS NOT NULL FROM note_channels);
                END
                """)
            try db.execute(query: """
                CREATE TRIGGER IF NOT EXISTS trim_note_deletions AFTER INSERT ON note_deletions
                WHEN (SELECT count(*) FROM note_deletions)>\(Self.limit)
                BEGIN
                  DELETE FROM sync_pending WHERE operation='delete' AND (SELECT cloud=0 FROM note_channels)
                    AND ck_record_id IN (SELECT record FROM note_deletions ORDER BY modified DESC,rowid DESC LIMIT -1 OFFSET \(Self.limit));
                  DELETE FROM note_deletions WHERE record<>NEW.record AND record IN
                    (SELECT record FROM note_deletions ORDER BY modified DESC,rowid DESC LIMIT -1 OFFSET \(Self.limit))
                    AND NOT EXISTS (SELECT 1 FROM itorah_pending WHERE record=note_deletions.record)
                    AND NOT EXISTS (SELECT 1 FROM sync_pending WHERE ck_record_id=note_deletions.record AND operation='delete');
                END
                """)
        }
    }

    var both: Bool {
        get throws { try flag("account IS NOT NULL AND cloud=1") }
    }

    var needsFetch: Bool {
        get throws { try flag("refetch=1") }
    }

    private func flag(_ expression: String) throws -> Bool {
        try db.fetch(query: "SELECT \(expression) FROM note_channels") { $0.int(at: 0) == 1 }.first == true
    }

    func fetched() throws {
        try db.execute(query: "UPDATE note_channels SET refetch=0 WHERE refetch=1")
    }

    /// A non-nil legacy set means the account was already on at upgrade, even if it had no deletions.
    func configure(account: String?, cloud: Bool, legacy: Set<String>? = nil) throws {
        try db.transaction {
            let previous = try db.fetch(query: "SELECT account,cloud,migrated FROM note_channels") {
                ($0.string(at: 0), $0.int(at: 1) != 0, $0.int(at: 2) != 0)
            }.first
            guard let previous else { throw SQLiteError.notFound }
            if previous.0 != account {
                try db.execute(query: """
                    UPDATE note_deletions SET deferred=1 WHERE record IN
                      (SELECT record FROM itorah_pending WHERE operation='delete')
                    """)
                try db.execute(query: "DELETE FROM itorah_pending")
                try db.execute(query: "UPDATE note_channels SET account=?", parameters: [account ?? NSNull() as Any])
                if account != nil, previous.2 || legacy == nil { try queueEverything() }
            }
            if previous.1 != cloud {
                try db.execute(query: "UPDATE note_channels SET cloud=?", parameters: [cloud ? 1 : 0])
            }
            guard !previous.2 else { return }
            if let legacy, account != nil {
                try db.execute(query: """
                    INSERT OR REPLACE INTO itorah_pending(record,operation,modified)
                    SELECT ck_record_id,operation,queued_at*1000+999 FROM sync_pending
                    """)
                try db.execute(query: """
                    INSERT OR REPLACE INTO note_deletions SELECT record,modified,1,0 FROM itorah_pending WHERE operation='delete'
                    """)
                for id in legacy {
                    guard try !exists(id), try deleted(id) == nil else { continue }
                    try remember(id, time: Int64(Date().timeIntervalSince1970) * 1000 + 999, forwarded: true)
                    try SyncPendingStore(database: db).addPendingSync(ckRecordId: id, operation: "delete")
                }
                try db.execute(query: """
                    INSERT OR IGNORE INTO note_cloud_copy SELECT ckRecordId,0,0,NULL FROM annotations
                    WHERE ckRecordId IS NOT NULL AND ckRecordId NOT IN (SELECT ck_record_id FROM sync_pending)
                    """)
                try db.execute(query: """
                    INSERT OR IGNORE INTO sync_pending SELECT ckRecordId,'upload',strftime('%s','now')
                    FROM annotations WHERE ckRecordId IS NOT NULL
                    """)
                try db.execute(query: "UPDATE note_channels SET refetch=1")
            }
            try db.execute(query: "UPDATE note_channels SET migrated=1")
        }
    }

    func queueEverything() throws {
        try db.execute(query: """
            INSERT OR IGNORE INTO itorah_pending(record,operation,modified)
            SELECT ckRecordId,'upload',coalesce(lastModified,0)*1000 FROM annotations
            WHERE ckRecordId IS NOT NULL AND (SELECT account IS NOT NULL FROM note_channels)
            """)
    }

    func pending(_ operation: String) throws -> [String: (change: Int64, modified: Int64, verifyPlace: Bool)] {
        let rows = try db.fetch(query: """
            SELECT p.record,p.change,p.modified,c.verify FROM itorah_pending p
            LEFT JOIN note_cloud_copy c ON c.record=p.record WHERE p.operation=?
            """, parameters: [operation]) {
            ($0.string(at: 0) ?? "", (change: $0.int64(at: 1), modified: $0.int64(at: 2), verifyPlace: $0.int(at: 3) == 1))
        }
        return Dictionary(rows, uniquingKeysWith: { _, last in last })
    }

    func acknowledge(_ items: [String: Int64]) throws {
        guard !items.isEmpty else { return }
        try db.transaction {
            for (id, change) in items {
                try db.execute(query: "DELETE FROM itorah_pending WHERE record=? AND change=?", parameters: [id, change])
            }
        }
    }

    func exists(_ id: String) throws -> Bool {
        try db.fetch(query: "SELECT 1 FROM annotations WHERE ckRecordId=? LIMIT 1", parameters: [id]) { _ in true }.first == true
    }

    func deleted(_ id: String) throws -> Int64? {
        try db.fetch(query: "SELECT modified FROM note_deletions WHERE record=?", parameters: [id]) { $0.int64(at: 0) }.first
    }

    private func remember(_ id: String, time: Int64, forwarded: Bool) throws {
        try db.execute(query: """
            INSERT OR REPLACE INTO note_deletions SELECT ?,?,?,account IS NULL FROM note_channels
            """, parameters: [id, time, forwarded ? 1 : 0])
    }

    // Only an actual deletion event can fence the last CloudKit version beneath a pending newer edit.
    func rememberDeletedBase(_ id: String, local: Annotation) throws {
        guard let observed = try db.fetch(query: "SELECT observed FROM note_cloud_copy WHERE record=? AND observed IS NOT NULL",
            parameters: [id], mapping: { $0.int64(at: 0) }).first, observed < (local.lastModified ?? 0),
            (try deleted(id) ?? -1) < observed * 1000 + 999 else { return }
        try remember(id, time: observed * 1000 + 999, forwarded: false)
    }

    func isCopy(_ id: String) throws -> Bool {
        try db.fetch(query: "SELECT dirty FROM note_cloud_copy WHERE record=?", parameters: [id]) { $0.int(at: 0) == 0 }.first == true
    }

    // The caller holds the notes transaction. A throw rolls the flag back with the write.
    private func imported<T>(_ work: () throws -> T) throws -> T {
        try db.execute(query: "UPDATE note_channels SET importing=1")
        let result = try work()
        try db.execute(query: "UPDATE note_channels SET importing=0")
        return result
    }

    func purge(_ removeLocalRows: () throws -> Void) throws {
        try db.transaction {
            try imported(removeLocalRows)
            try db.execute(query: "DELETE FROM itorah_pending WHERE operation='upload'")
            try db.execute(query: "DELETE FROM sync_pending WHERE operation='upload'")
            try db.execute(query: "DELETE FROM note_cloud_copy")
        }
    }

    func remove(_ notes: [Annotation], accountTime: Int64?, write: () throws -> Void) throws {
        try imported(write)
        for note in notes {
            guard let id = note.ckRecordId else { continue }
            // CloudKit supplies no deletion clock. Cover exactly the last second this device saw.
            let seconds = min(max(note.lastModified ?? 0, 0), (Int64.max - 999) / 1000)
            try receivedDelete(id, time: accountTime ?? (seconds * 1000 + 999), fromAccount: accountTime != nil)
        }
    }

    func cloudWins(local: Annotation, remote: Annotation) throws -> Bool {
        guard remote.ckRecordId == local.ckRecordId, (remote.lastModified ?? 0) > (local.lastModified ?? 0) else { return false }
        guard let id = local.ckRecordId else { return false }
        return try both || isCopy(id)
    }

    func cloudDelete(_ id: String) throws -> CloudDelete? {
        try db.fetch(query: """
            SELECT p.rowid,coalesce(d.modified,p.queued_at*1000+999) FROM sync_pending p
            LEFT JOIN note_deletions d ON p.ck_record_id=d.record WHERE p.ck_record_id=? AND operation='delete'
            AND NOT EXISTS (SELECT 1 FROM annotations WHERE ckRecordId=p.ck_record_id)
            """, parameters: [id]) { CloudDelete(change: $0.int64(at: 0), modified: $0.int64(at: 1)) }.first
    }

    func acknowledgeCloudDelete(_ id: String, _ item: CloudDelete) throws {
        try db.transaction {
            guard try cloudDelete(id) == item else { return }
            try db.execute(query: "DELETE FROM sync_pending WHERE ck_record_id=? AND operation='delete'", parameters: [id])
        }
    }

    func receivedDelete(_ id: String, time: Int64, fromAccount: Bool) throws {
        guard try (deleted(id) ?? -1) < time else { return }
        try db.execute(query: "DELETE FROM note_cloud_copy WHERE record=?", parameters: [id])
        try db.execute(query: "DELETE FROM itorah_pending WHERE record=?", parameters: [id])
        try db.execute(query: "DELETE FROM sync_pending WHERE ck_record_id=?", parameters: [id])
        if fromAccount {
            try SyncPendingStore(database: db).addPendingSync(ckRecordId: id, operation: "delete")
        } else {
            try enqueue(id, operation: "delete", time: time)
        }
        try remember(id, time: time, forwarded: fromAccount)
    }

    private func enqueue(_ id: String, operation: String, time: Int64) throws {
        try db.execute(query: """
            INSERT OR REPLACE INTO itorah_pending(record,operation,modified)
            SELECT ?,?,? FROM note_channels WHERE account IS NOT NULL
            """, parameters: [id, operation, time])
    }

    func receivedSave(_ id: String, time: Int64, fromAccount: Bool, contentChanged: Bool, firstCopy: Bool) throws {
        if fromAccount {
            try db.execute(query: "DELETE FROM itorah_pending WHERE record=?", parameters: [id])
            try db.execute(query: "DELETE FROM sync_pending WHERE ck_record_id=? AND operation='delete'", parameters: [id])
            if contentChanged {
                try db.execute(query: """
                    INSERT INTO note_cloud_copy(record,verify,dirty) VALUES(?,0,?)
                    ON CONFLICT(record) DO UPDATE SET verify=0,dirty=excluded.dirty
                    """, parameters: [id, firstCopy ? 0 : 1])
                try SyncPendingStore(database: db).addPendingSync(ckRecordId: id, operation: "upload")
            } else {
                try db.execute(query: "UPDATE note_cloud_copy SET verify=0 WHERE record=?", parameters: [id])
            }
        } else {
            try db.execute(query: "DELETE FROM note_deletions WHERE record=?", parameters: [id])
            try db.execute(query: "DELETE FROM sync_pending WHERE ck_record_id=?", parameters: [id])
            try db.execute(query: "INSERT OR REPLACE INTO note_cloud_copy VALUES(?,1,0,?)", parameters: [id, time / 1000])
            if contentChanged { try enqueue(id, operation: "upload", time: time) }
        }
    }

    static func sameContent(_ a: Annotation, _ b: Annotation, repository: AnnotationRepository) -> Bool {
        a.context == b.context && a.note == b.note && a.colorHex == b.colorHex && a.type == b.type
            && repository.tagsEqual(a.tags, b.tags)
    }

    static func keepingPlace(_ local: Annotation, content: Annotation) -> Annotation {
        var result = local
        result.note = content.note
        result.colorHex = content.colorHex
        result.type = content.type
        result.tags = content.tags
        result.lastModified = content.lastModified
        return result
    }
}

extension AnnotationSyncQueue {
    func save(_ incoming: Annotation, existing: Annotation?, repository: AnnotationRepository, fromAccount: Bool, rich: Bool,
              write: (Annotation) throws -> (added: Annotation?, updated: Annotation?)) throws
        -> (added: Annotation?, updated: Annotation?) {
        guard let id = incoming.ckRecordId else { return (nil, nil) }
        let seconds = incoming.lastModified ?? 0
        let deletion = try deleted(id)
        guard seconds >= 0, seconds <= (Int64.max - 999) / 1000 else { return (nil, nil) }
        if let deletion, deletion >= seconds * 1000, try fromAccount || both {
            // A stale record recreated by an offline iCloud-only peer needs a new version-checked delete.
            if !fromAccount, existing == nil, try cloudDelete(id) == nil {
                try SyncPendingStore(database: db).addPendingSync(ckRecordId: id, operation: "delete")
            }
            // After sign-out, reveal a missed deletion only to an account that still offers that older record.
            if fromAccount, existing == nil {
                try db.execute(query: """
                    INSERT OR IGNORE INTO itorah_pending(record,operation,modified)
                    SELECT record,'delete',modified FROM note_deletions WHERE record=? AND deferred=1
                    AND (SELECT account IS NOT NULL FROM note_channels)
                    """, parameters: [id])
                try db.execute(query: "UPDATE note_deletions SET deferred=0 WHERE record=? AND deferred=1 AND EXISTS (SELECT 1 FROM itorah_pending WHERE record=?)", parameters: [id, id])
            }
            return (nil, nil)
        }
        let changed = existing.map { !Self.sameContent($0, incoming, repository: repository) } ?? true
        var value = incoming
        #if !MAKTABAH_EXTENSION
        if fromAccount, try protected(id) {
            guard let existing, let row = existing.id, seconds >= (existing.lastModified ?? 0), changed,
                  existing.note == incoming.note, existing.context == incoming.context,
                  (try? AnnotationExchangeIdentity.resolve(database: db, annotationID: row, originalRecordID: id)) != nil
            else { return (nil, nil) }
            // Never replace rich text or its locator with the account projection. Roll back an unsafe rebind alone.
            value = Self.keepingPlace(existing, content: incoming)
            value.note = existing.note
            value.tags = repository.sanitizeTagNames(value.tags)
            do {
                try db.transaction {
                    // Re-encoding even an equivalent locator can change the immutable source bytes.
                    try imported {
                        try db.execute(query: "UPDATE annotations SET color=?,type=?,lastModified=? WHERE id=?",
                            parameters: [value.colorHex, value.type.rawValue, seconds, row])
                        try repository.replaceTags(value.tags, for: row, database: db)
                    }
                    try AnnotationOriginalTagBodyProjection.refresh(database: db, annotationID: row, recordID: id,
                        digest: AnnotationExchangePlatformDigest(), allowAppearance: true)
                    try receivedSave(id, time: seconds * 1000, fromAccount: true, contentChanged: true, firstCopy: false)
                }
            } catch AnnotationCloudEnvelopeError.staleSource { return (nil, nil) }
            return (nil, value)
        }
        #endif
        if let existing {
            let local = existing.lastModified ?? 0
            if !fromAccount, seconds <= local {
                try db.execute(query: """
                    INSERT INTO note_cloud_copy VALUES(?,0,1,?)
                    ON CONFLICT(record) DO UPDATE SET observed=excluded.observed
                    WHERE observed IS NULL OR observed<excluded.observed
                    """, parameters: [id, seconds])
            }
            guard seconds >= local else { return (nil, nil) }
            if !fromAccount, try both {
                if seconds == local, !changed, deletion != nil {
                    try db.execute(query: "DELETE FROM note_deletions WHERE record=?", parameters: [id])
                }
                guard seconds > local else { return (nil, nil) }
                if !rich, incoming.context == existing.context {
                    value = Self.keepingPlace(existing, content: incoming)
                }
            }
            if seconds == local, !changed, existing.bkId == value.bkId, existing.contentId == value.contentId,
               existing.page == value.page, existing.part == value.part, existing.range == value.range,
               existing.rangeDiacritics == value.rangeDiacritics, existing.backendLocator == value.backendLocator {
                return (nil, nil)
            }
        }
        let result = try imported { try write(value) }
        if result.added != nil || result.updated != nil {
            try receivedSave(id, time: seconds * 1000, fromAccount: fromAccount, contentChanged: changed,
                             firstCopy: existing == nil && deletion == nil)
        }
        return result
    }

    #if !MAKTABAH_EXTENSION
    // An account record has no body or exchange identity. Even a newer preview cannot retire a rich head.
    func protected(_ id: String) throws -> Bool {
        let ledger = AnnotationExchangeLedger(database: db, digest: AnnotationExchangePlatformDigest())
        guard try ledger.hasInstalledSchema() else { return false }
        guard let uuid = try? AnnotationExchangeIdentity.expectedIdentity(originalRecordID: id) else { return true }
        return try ledger.currentVersion(namespace: AnnotationLocalEditorPersistence.namespace, annotationUUID: uuid) != nil
    }

    func applyAccount(repository: AnnotationRepository, saves: [Annotation], deletes: [String: Int64]) throws
        -> (added: [Annotation], updated: [Annotation], deleted: [Annotation]) {
        var removed = [Annotation](), added = [Annotation](), updated = [Annotation]()
        try db.transaction {
            for (id, time) in deletes {
                guard try (deleted(id) ?? -1) < time else { continue }
                let local = try db.fetch(query: "SELECT lastModified FROM annotations WHERE ckRecordId=?", parameters: [id]) {
                    $0.int64(at: 0)
                }.first
                if let local, local > time / 1000 { continue }
                removed += try repository.applyCloudKitDeletions(recordIdsToDelete: [id], database: db, accountTime: time)
                if local == nil { try receivedDelete(id, time: time, fromAccount: true) }
            }
            (added, updated) = try repository.applyCloudKitSaves(annotationsToSave: saves, database: db, fromAccount: true)
            try repository.deleteUnusedTags(database: db)
        }
        return (added, updated, removed)
    }
    #endif
}
