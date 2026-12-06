"""Seal two complete original-provider cases with native-compatible evidence names.

Read-only source queries are bounded to the already witnessed Psalms 119 unit.
This does not execute native tests, relabel providers, or qualify stress scale.
"""
import collections
import copy
import hashlib
import json
import pathlib
import sqlite3
import unicodedata

ROOT = pathlib.Path('/Users/m1/builds/otzaria-unified-study-release-20261129/provider-oracle')
INPUTS = ROOT / 'source-inputs'
OUT = INPUTS / 'extended-final-flat-46ff0188'
BASE = INPUTS / 'partial-original-provider-cases-extended-paired.json'
EXPECTED_BASE = '3ba09fa2967dd68e1c44756d91073ab2d5e16674a066839927c8621d5627cbfb'
PROOF = INPUTS / 'extended-original/otzaria-extended-selected-source-proof.json'
EXPECTED_PROOF = '2180474935606bbb68f27c8d445c0db136ca5682eb48593a39427aad2812c824'


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def utf16(text):
    return len(text.encode('utf-16-le')) // 2


def quotation(text):
    controls = {0x061c, 0x200e, 0x200f, *range(0x202a, 0x202f), *range(0x2066, 0x206a)}
    value = ''.join(c for c in unicodedata.normalize('NFD', text)
                    if ord(c) not in controls and not unicodedata.category(c).startswith('M'))
    return ' '.join(value.split())


def write_exact(path, raw):
    if path.exists():
        assert path.is_file() and not path.is_symlink() and path.read_bytes() == raw, str(path)
    else:
        path.write_bytes(raw)
    return {'relativePath': path.name, 'bytes': len(raw), 'sha256': sha(raw)}


def write_json(path, value):
    return write_exact(path, (json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + '\n').encode())


assert sha(BASE.read_bytes()) == EXPECTED_BASE
assert sha(PROOF.read_bytes()) == EXPECTED_PROOF
fixture = json.loads(BASE.read_bytes())
assert fixture['schemaVersion'] == 1 and fixture['kind'] == 'ACTUAL_PROVIDER_SOURCE_NOT_UI'
assert {case['backend'] for case in fixture['cases']} == {'otzaria', 'sefaria'}
assert len(fixture['cases']) == 2
proof = json.loads(PROOF.read_bytes())
assert len(proof['lineTOCMappings']) == 177
assert [x['lineIndex'] for x in proof['lineTOCMappings']] == list(range(2142, 2319))
con = sqlite3.connect('file:' + str(ROOT / 'official-miniTest10/miniTest10-seforim.db') + '?mode=ro', uri=True)
con.execute('PRAGMA query_only=ON')
con.row_factory = sqlite3.Row
rows = [dict(x) for x in con.execute(proof['relationshipSQL'])]
con.close()
assert all(2142 <= row['anchor'] <= 2318 for row in rows)
works = collections.Counter(row['targetBookId'] for row in rows)
unique = {(row['id'], row['side']) for row in rows}
counts = {
    'kind': 'BOUNDED_ORIGINAL_SECTION_RELATIONSHIP_COUNTS_NOT_NATIVE_STRESS_EXECUTION',
    'provider': 'otzaria', 'workKey': 'book:28', 'originalTOCEntryID': 718,
    'sourceSectionTitle': 'פרק קיט', 'sourceSectionLineIndices': [2142, 2318],
    'sourceUnitCount': 177,
    'officialArchiveSHA256': 'e9e6dedd2ceaadbe46234612c359e5bd8add00c348be8eaeba85cf029fa5c4d3',
    'retainedOriginalSourceProofSHA256': EXPECTED_PROOF,
    'originalRelationshipSQL': proof['relationshipSQL'],
    'relationshipAnchorRows': len(rows), 'distinctLinkSideRelationships': len(unique),
    'distinctLinkIDs': len({row['id'] for row in rows}),
    'anchoredSourceUnitCount': len({row['anchor'] for row in rows}),
    'distinctTargetWorkCount': len(works),
    'maximumRelationshipRowsAtSingleAnchor': max(collections.Counter(row['anchor'] for row in rows).values()),
    'targetWorks': [{'bookID': key, 'title': next(row['title'] for row in rows if row['targetBookId'] == key),
                     'relationshipAnchorRows': count,
                     'distinctLinkSideRelationships': len({(row['id'], row['side']) for row in rows if row['targetBookId'] == key})}
                    for key, count in works.most_common()],
    'stressThresholdsAvailableFromThisSection': {str(size): len(unique) >= size for size in (100, 500, 2000)},
    'countDefinition': 'Original ordered relationship-anchor rows with original source coverage, suppression and inverse-type filters. Distinct link/side relationships are counted before target span hydration or UI grouping.',
    'scope': 'Only the previously retained original Psalms 119 reading unit; no broader corpus search or synthesized links.',
    'databaseReadOnly': True, 'nativeExecution': False, 'stressQualification': False,
    'actualRowsInOriginalOrder': rows,
}
OUT.mkdir(exist_ok=True)
counts_evidence = write_json(OUT / 'otzaria-psalms-119-original-relationship-counts.json', counts)
mapped_evidence = []
case_checks = []
names = {}

for case in fixture['cases']:
    original_case = copy.deepcopy(case)
    backend = case['backend']
    prefix = backend + '|' + case['workKey'] + '|'
    assert case['sectionLocator'].startswith(prefix)
    assert case['groupID'].startswith(backend + '|')
    assert case['groupID'] != backend + '|' + case['workKey']
    assert case['secondWorkKey'] != case['workKey']
    assert case['first']['sourceLocator'] != case['later']['sourceLocator']
    assert case['first']['targetLocator'] != case['later']['targetLocator']
    for anchor in (case['first'], case['later']):
        assert anchor['sourceLocator'].startswith(prefix)
        assert anchor['targetLocator'].startswith(case['groupID'] + '|')
        assert len(quotation(anchor['sourceExcerpt'])) >= 10
        assert len(quotation(anchor['targetExcerpt'])) >= 10
    for key in ('source', 'target'):
        document = case['first'][key + 'Text']
        assert 0 < utf16(document) <= 1200
        assert quotation(document) == quotation(case['first'][key + 'PlainText'])
    extended = case['extendedCoverage']
    order = extended['sectionSourceLocators']
    assert len(order) >= 3 and len(order) == len(set(order))
    assert all(locator.startswith(prefix) for locator in order)
    for name, index in [('beginning', 0), ('middle', len(order) // 2), ('end', len(order) - 1)]:
        anchor = extended['sectionAnchors'][name]
        assert anchor['sourceLocator'] == order[index] and quotation(anchor['sourceExcerpt'])

    def navigation(value):
        nav = value or {key: case[key] for key in ('bookTitle', 'workKey', 'sectionLocator', 'tocPath', 'groupID', 'groupTitle')}
        nav_order = nav.get('sectionSourceLocators', order)
        nav_prefix = backend + '|' + nav['workKey'] + '|'
        assert nav['bookTitle'] and nav['groupTitle'] and nav['sectionLocator'].startswith(nav_prefix)
        assert len(nav_order) == len(set(nav_order)) and all(item.startswith(nav_prefix) for item in nav_order)
        assert nav['groupID'].startswith(backend + '|') and nav['groupID'] != backend + '|' + nav['workKey']
        return nav, nav_order

    dense = extended['dense']
    dense_nav, dense_order = navigation(dense.get('navigation'))
    assert dense['sourceLocator'] in dense_order and len(quotation(dense['sourceExcerpt'])) >= 10
    targets = dense['primaryTargets']
    assert len(targets) > 3 and len({x['targetLocator'] for x in targets}) == len(targets)
    assert all(x['targetLocator'].startswith(dense_nav['groupID'] + '|') and len(quotation(x['targetExcerpt'])) >= 10 for x in targets)
    assert extended['secondGroupID'].startswith(backend + '|')
    assert extended['secondGroupID'] not in (dense_nav['groupID'], backend + '|' + dense_nav['workKey'])
    assert extended['secondGroupTitle']
    assert dense['secondGroupTarget']['targetLocator'].startswith(extended['secondGroupID'] + '|')
    assert len(quotation(dense['secondGroupTarget']['targetExcerpt'])) >= 10
    long = extended['longCommentary']
    long_nav, long_order = navigation(long.get('navigation'))
    assert long['sourceLocator'] in long_order and len(quotation(long['sourceExcerpt'])) >= 10
    assert long['targetLocator'].startswith(long_nav['groupID'] + '|')
    document = long['targetText']
    assert utf16(document) > 1200 and quotation(document) == quotation(long['targetPlainText'])
    assert len(quotation(long['selectionQuote'])) >= 10 and document.count(long['selectionQuote']) == 1
    assert len(quotation(long['tailExcerpt'])) >= 10 and document.endswith(long['tailExcerpt'])
    if backend == 'otzaria':
        assert long['textMode'] == 'source' and long['representation'] == 'wholeDocument'
        assert not any(c in document for c in '\n\r\v\f\x85\u2028\u2029')
        assert [int(x['targetLocator'].rsplit(':', 1)[1]) for x in targets] == [220, 230, 235, 781, 797, 799]
    else:
        assert long['textMode'] == 'both' and long['representation'] == 'laterFragment'
        parts = document.split('\n')
        assert len(parts) >= 2 and utf16(parts[0]) > 1200 and '\n'.join(parts[1:]).strip()
        assert document.index(long['selectionQuote']) > len(parts[0])
        assert sha(document.encode()) == '54f799e8c429964d4185a90ecb8f5a95e525c2c56df7b9abcaaf51d262c745a2'
    for item in case['evidence']:
        source = INPUTS / item['relativePath']
        assert source.is_file() and not source.is_symlink()
        raw = source.read_bytes()
        assert len(raw) == item['bytes'] and sha(raw) == item['sha256']
        name = source.name
        assert '/' not in name and '\\' not in name and '..' not in name
        assert name not in names or names[name] == sha(raw)
        names[name] = sha(raw)
        copied = write_exact(OUT / name, raw)
        mapped_evidence.append({'backend': backend, 'originalRelativePath': item['relativePath'], **copied})
        item['relativePath'] = name
    if backend == 'otzaria':
        case['evidence'].append(counts_evidence)
        extended['representationEvidence']['sourceScan'] = 'otzaria-full-canonical-paragraph-scan.json'
    # Apart from evidence packaging and its descriptive scan pointer, preserve
    # every independently observed navigation/text/identity field byte-for-byte.
    comparison = copy.deepcopy(case)
    comparison['evidence'] = original_case['evidence']
    if backend == 'otzaria':
        comparison['extendedCoverage']['representationEvidence'] = original_case['extendedCoverage']['representationEvidence']
    assert comparison == original_case
    case_checks.append({'backend': backend, 'allRequiredProviderFieldsVerified': True,
                        'boundaryCount': len(order), 'denseTargetCount': len(targets),
                        'denseTargetLocatorsInOriginalOrder': [x['targetLocator'] for x in targets],
                        'secondGroupID': extended['secondGroupID'],
                        'longTargetLocator': long['targetLocator'], 'longDocumentUTF16': utf16(document),
                        'longDocumentSHA256': sha(document.encode()), 'textMode': long['textMode'],
                        'representation': long['representation'], 'literalUniqueQuote': True,
                        'literalTailSuffix': True, 'nativeExecution': False})

fixture['packaging'] = {'evidenceNames': 'Basenames beside the oracle; all original source bytes preserved',
                        'sourceDraftSHA256': EXPECTED_BASE, 'originalProviderCases': 2,
                        'embeddedCaseStillRequiresOwnOriginalRuntimeObservation': True}
manifest = write_json(OUT / 'partial-original-provider-cases-extended-native.json', fixture)
script_evidence = write_exact(OUT / 'seal_final_original_provider_pack.py', pathlib.Path(__file__).read_bytes())
audit = write_json(OUT / 'original-provider-pack-audit.json', {
    'kind': 'ORIGINAL_PROVIDER_FIELDS_AND_EVIDENCE_PACKAGING_ONLY', 'sourceDraftSHA256': EXPECTED_BASE,
    'sealedPartialManifest': manifest, 'caseChecks': case_checks,
    'originalEvidenceFiles': mapped_evidence, 'additionalBoundedSectionEvidence': counts_evidence,
    'retainedEvidenceFileCount': len(names) + 1,
    'derivationScript': script_evidence,
    'completeThreeProviderNativeOracle': False,
    'pending': ['Merge the embedded provider own original runtime observations and byte-exact evidence',
                'Run actual native UI acceptance; no prior runtime, stress or SDK qualification claimed'],
    'nativeExecution': False,
})
print(json.dumps({'directory': str(OUT), 'manifest': manifest, 'audit': audit,
                  'sectionCounts': counts_evidence, 'caseChecks': case_checks,
                  'otzariaActualDistinctRelationships': len(unique),
                  'stressThresholdsAvailableFromThisSection': counts['stressThresholdsAvailableFromThisSection'],
                  'nativeExecution': False}, ensure_ascii=False, indent=2))
