"""Keep each complete original History source as an exact prefix.

Only a test accessor is appended in the same Swift file, because private state
is deliberately inaccessible from other files. It returns the original handle
for actual SQLite fault injection and independent SQL assertions. It neither
changes migration inputs nor supplies transaction or persisted-value results.
"""
from pathlib import Path
import hashlib, json

root = Path(__file__).resolve().parents[1]
path = 'Source/Features/History/Database/HistoryDatabaseManager.swift'
suffix = '''
// Test-only same-file accessor; the complete product prefix is byte-exact.
extension HistoryDatabaseManager {
    func fixtureDatabase() throws -> SQLiteDatabase {
        guard let database = _db else { throw MigrationFixtureError.databaseUnavailable }
        return database
    }
}
'''
rows = {}
for variant in ['baseline', 'candidate']:
    source = (root / 'baseline' / path if variant == 'baseline' else root / path).read_bytes()
    generated = source + suffix.encode()
    out = root / 'acceptance/generated' / variant / 'HistoryDatabaseManager.swift'
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_bytes(generated)
    assert generated[:len(source)] == source
    rows[variant] = {
        'original_path': path,
        'source_git_blob': hashlib.sha1(b'blob '+str(len(source)).encode()+b'\0'+source).hexdigest(),
        'source_sha256': hashlib.sha256(source).hexdigest(),
        'source_bytes': len(source),
        'prefix_byte_exact': True,
        'fixture_suffix_sha256': hashlib.sha256(suffix.encode()).hexdigest(),
        'assembled_sha256': hashlib.sha256(generated).hexdigest(),
    }
(root / 'acceptance/ASSEMBLY.json').write_text(json.dumps(rows, indent=2)+'\n')
print(json.dumps(rows))
