"""Assemble exact original members, without translating their implementation.

Whole Store/Models/FileLease/BooksData/ReadingEntry/string sources are compiled.
Original History methods and the entire HistoryQualifiedPublication class are
extracted verbatim into an explicitly test-only MainActor receiver; no app init,
observers, persistence singleton setup or real UI lifecycle is claimed. Catalog,
backend context and identity providers are explicit fixture ports. The original
resolveBook method itself executes unchanged, including cold-catalog fallback.
"""
from pathlib import Path
import hashlib, json, sys

root = Path(__file__).resolve().parents[1]

def sha(s): return hashlib.sha256(s.encode()).hexdigest()

def member(source, signature):
    assert source.count(signature) == 1, signature
    begin = source.index(signature)
    begin = source.rfind('\n', 0, begin) + 1
    brace = source.index('{', begin)
    depth, end = 1, brace + 1
    while depth:
        if source[end] == '{': depth += 1
        elif source[end] == '}': depth -= 1
        end += 1
    return source[begin:end]

vm_path = 'Source/Features/History/ViewModel/HistoryViewModel.swift'
db_path = 'Source/Features/History/ViewModel/Extensions/History+Database.swift'
core_path = 'Source/Features/History/ViewModel/Extensions/History+Core.swift'
adapter_path = 'Source/LibraryBackend/MaayanotBackendAdapter.swift'
cleaning_path = 'Source/Core/TextProcessing/String+TextCleaning.swift'
decls = [
    '    var entriesByBookId: [Int: ReadingEntry] = [:]',
    '    var historyOrder: [Int] = []',
    '    var historyBooks: [BooksData] = []',
    '    var favoriteBooks: [BooksData] = []',
    '    private(set) var qualifiedPublication: HistoryQualifiedPublication?',
    '    private var qualifiedLoadRevision: UInt64? = 0',
]
signatures = [
    (vm_path, '    func beginQualifiedPublication()'),
    (vm_path, '    func invalidateQualifiedPublication()'),
    (vm_path, '    func completeQualifiedPublication('),
    (vm_path, '    func isCurrentQualifiedLoad('),
    (vm_path, '    var favoriteBookIds: [Int]'),
    (db_path, '    func loadBooksData()'),
    (core_path, '    func toggleFavorite(_ book: BooksData)'),
]
evidence = {'boundary': __doc__, 'variants': {}}
original = root / 'acceptance/original'
adapter = (original / adapter_path).read_text()
resolver = member(adapter, '    static func resolveBook(for locator: TextLocator,')
cleaning = (original / cleaning_path).read_text()
normalizer = member(cleaning, '    func removingHarakat() -> String')
for label in ['baseline', 'candidate']:
    source_root = root / 'baseline' if label == 'baseline' else root
    sources = {p: (source_root / p).read_text() for p in [vm_path, db_path, core_path]}
    vm = sources[vm_path]
    for decl in decls: assert vm.splitlines().count(decl) == 1, decl
    pieces = [(p, signature, member(sources[p], signature)) for p, signature in signatures]
    publication = member(vm, 'final class HistoryQualifiedPublication {')
    # Preserve the original class's explicit actor and the receiver's inherited
    # MainActor isolation verified in the complete original ViewModelBase file.
    base = (original / 'Source/Core/ViewModels/Base/ViewModelBase.swift').read_text()
    assert '@MainActor\nopen class ViewModelBase' in base
    receiver = 'import Foundation\n\n@MainActor final class HistoryViewModel {\n'
    receiver += '\n'.join(decls) + '\n'
    receiver += '    func fixtureRevision() -> UInt64? { qualifiedLoadRevision }\n'
    receiver += '    func toggleFavorite(_ bookId: Int) { fatalError("Unused native legacy boundary") }\n'
    receiver += '\n\n'.join(piece for _, _, piece in pieces) + '\n}\n\n@MainActor\n' + publication + '\n'
    receiver += '\n@MainActor enum MaayanotBackendAdapter {\n' + resolver + '\n}\n'
    receiver += '\nextension String {\n' + normalizer + '\n}\n'
    out = root / 'acceptance/generated' / label
    out.mkdir(parents=True, exist_ok=True)
    (out / 'OriginalHistoryMembers.swift').write_text(receiver)
    evidence['variants'][label] = {
        'source_sha256': {p: sha(s) for p, s in sources.items()},
        'members': [{'path': p, 'signature': sig, 'sha256': sha(piece)} for p, sig, piece in pieces],
        'publication_class_sha256': sha(publication),
        'receiver_sha256': sha(receiver),
        'declarations': decls,
    }
evidence['original_resolver_sha256'] = sha(resolver)
evidence['normalizer_member_sha256'] = sha(normalizer)
(root / 'acceptance/EXTRACTION.json').write_text(json.dumps(evidence, indent=2) + '\n')
print(json.dumps({'status': 'PREPARED_NOT_EXECUTED', 'variants': {k:v['receiver_sha256'] for k,v in evidence['variants'].items()}, 'resolver_sha256':sha(resolver)}))
