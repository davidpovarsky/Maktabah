"""Durable byte accounting. All changes and admission decisions share Store's SQLite write lock."""
import shutil

MIB = 1024 * 1024


def install(db):
    # Charge UTF-8 storage, including revoked records, and a minimum for row/index overhead.
    # SQLite REPLACE must fire DELETE triggers on the displaced record.
    db.execute("BEGIN IMMEDIATE")
    db.execute("CREATE TABLE IF NOT EXISTS m_usage(room TEXT PRIMARY KEY, bytes INTEGER NOT NULL CHECK(bytes>=0))")
    for table in ("m_rooms", "m_uploads", "m_shares", "m_notes", "m_note_receipts", "m_messages",
                  "m_reactions", "m_events", "m_study_events", "m_cards", "m_boards", "m_board_ops",
                  "m_board_assets"):
        trigger = "usage_" + table
        if db.execute("SELECT 1 FROM sqlite_master WHERE type='trigger' AND name=?", (trigger,)).fetchone():
            continue
        room = "{row}.room"
        columns = [r[1] for r in db.execute(f"PRAGMA table_info({table})") if r[2] == "TEXT"]
        size = "1024" + "".join(f"+coalesce(length(cast({{row}}.{c} AS blob)),0)" for c in columns)
        if table == "m_rooms":
            room = "{row}.id"
            size = "coalesce(length(cast({row}.snapshot AS blob)),0)"
        elif table == "m_events":
            # Closing the room and removing participants must still work when full.
            size = "CASE WHEN {row}.kind IN ('member','ended') THEN 0 ELSE " + size + " END"
        elif table == "m_reactions":
            room = "(SELECT room FROM m_messages WHERE id={row}.message)"
        elif table == "m_uploads":
            size += "+CASE WHEN {row}.state IN ('complete','uploading') THEN {row}.size+4096 ELSE 0 END"

        # Backfill a pre-quota database exactly once, atomically with trigger creation.
        db.execute(f"""INSERT INTO m_usage SELECT {room.format(row='src')},sum({size.format(row='src')})
                       FROM {table} src GROUP BY 1
                       ON CONFLICT(room) DO UPDATE SET bytes=bytes+excluded.bytes""")
        for action, suffix in (("INSERT", ""), ("UPDATE", "_update"), ("DELETE", "_delete")):
            target = room.format(row="old" if action=="DELETE" else "new")
            new = size.format(row="new") if action != "DELETE" else "0"
            old = size.format(row="old") if action != "INSERT" else "0"
            db.execute(f"""CREATE TRIGGER {trigger}{suffix} AFTER {action} ON {table} BEGIN
                INSERT INTO m_usage SELECT {target},0 WHERE NOT EXISTS (SELECT 1 FROM m_usage WHERE room={target});
                UPDATE m_usage SET bytes=bytes+({new})-({old}) WHERE room={target};
                END""")
    db.execute("COMMIT")


def totals(db):
    return dict(db.execute("SELECT room,bytes FROM m_usage WHERE bytes>0"))


def enough_space(store, db, growth):
    remaining = db.execute("""SELECT coalesce(sum(size-received),0) FROM m_uploads
                              WHERE state='uploading'""").fetchone()[0]
    # Allow for SQLite pages, indexes and the WAL before committing more content.
    required = store.free_floor + remaining + 4 * growth
    return all(shutil.disk_usage(path).free >= required for path in (store.db_path.parent, store.storage))
