"""Run after tools/hq-updates-extract-fixtures.py from the repository root. Only OSLog is removed."""
from pathlib import Path
b=Path(__file__).resolve().parents[1] / ".build"
def read(s): return Path('Source/'+s+'.swift').read_text()
def cut(s,a,z): return s[s.index(a):s.index(z,s.index(a))]
def fn(s,a): return cut(s,'    '+a,'\n    }')+'\n    }'
db=read('Core/Database/SQLiteDatabase')
arch=read('Core/Storage/ArchiveSQLiteEngine')
cat=read('Core/Storage/CatalogSQLiteWriter')
mutation=read('Core/Domain/BookMutationEngine')
parts=['import Foundation\nimport SQLite3\nimport CZstd\nimport Synchronization',
       cut(read('Core/Storage/StorageConfiguration'),'protocol ConfigurationProviding','/// Bridges production'),
       arch, cat, cut(mutation,'struct AuthorRowInput:', 'struct BookMutationReceipt:'),
       cut(read('Features/Library/Models/BookUpdateModels'),'struct BookMetadata:', '// MARK: - Update Status'),
       'extension OpaquePointer {',fn(db,'func safeAttachDatabase'),fn(db,'func columnString'),fn(db,'func truncateAndClose'),'}',
       'enum ZstdDecompressor {',fn(read('Core/Database/ZstdDecompressor'),'static func compressData(_ text: String, using'),'}']
models = read("Features/Library/Models/BookUpdateModels")
parts += [models[models.index("struct BookUpdateResult:"):],
          cut(mutation,"struct StagedOnlineApplyReceipt:", "protocol BookMutationExecuting"),
          "extension BundleEntry {",cut(mutation,"    private func safetyPreflight", "    // MARK: - 1."),
          fn(mutation,"func writeBundleBookToArchive"), fn(mutation,"func finalizeBatchBundleIntegrations"), fn(mutation,"func vacuumPendingArchives"),
          fn(mutation[mutation.index("final class BookMutationEngine"):],"func finalizeBatchOnlineUpdates"), "}", "extension DownloadEntry {",
          fn(read("Features/Library/Database/BookDownloadManager"),"func ensureBookDownloaded"), "}"]
(b/'Engine.swift').write_text('\n'.join(parts).replace('import OSLog',''))
