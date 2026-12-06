"""Retain original whole-document and same-segment bilingual native witnesses."""
import ast
import hashlib
import json
import pathlib
import re
import unicodedata

ROOT = pathlib.Path('/Users/m1/builds/otzaria-unified-study-release-20261129/provider-oracle')
INPUTS = ROOT / 'source-inputs'
ORIGINAL = INPUTS / 'extended-original'
OUT = ORIGINAL / 'paired-mode'
OUT.mkdir(exist_ok=True)
deriver = ORIGINAL / 'derive_original_extended_oracle.py'
assert hashlib.sha256(deriver.read_bytes()).hexdigest() == 'd0510c18818e6f2208937b00dac7c132f337979ce1f76851b31f69acb36396e7'
# Reuse only the independently authored normalization helpers, without running
# the earlier corpus scan or importing any application/UI implementation.
nodes = [n for n in ast.parse(deriver.read_text()).body if isinstance(n, ast.FunctionDef)
         and n.name in {'digest', 'utf16', 'reader_plain', 'quotation', 'excerpt'}]
assert len(nodes) == 5
exec(compile(ast.Module(body=nodes, type_ignores=[]), str(deriver), 'exec'), globals())

def file_evidence(path):
    data = path.read_bytes()
    return {'relativePath': str(path.relative_to(INPUTS)), 'bytes':len(data), 'sha256':digest(data)}

def write_json(name, value):
    path = OUT / name
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n')
    return file_evidence(path)

base_path = ORIGINAL / 'partial-original-provider-cases-extended.json'
assert digest(base_path.read_bytes()) == '309b471cc4967611a4abdb19e0a521b28840dd9312958e0141b02f800ddc2aab'
fixture = json.loads(base_path.read_text())
otzaria = next(x for x in fixture['cases'] if x['backend'] == 'otzaria')
whole = otzaria['extendedCoverage']['longCommentary']
assert utf16(whole['targetText']) == 1622
assert not any(c in whole['targetText'] for c in '\n\r\u2028\u2029')
whole.update(textMode='source', representation='wholeDocument', tailExcerpt=excerpt(whole['targetText'], tail=True))
otzaria['extendedCoverage'].pop('fragmentAnnotationUnavailable')
otzaria['extendedCoverage']['representationEvidence'] = {
    'source': 'complete independent original miniTest10 canonical scan',
    'wholeDocumentNativeAssertion': 'actual fragment starts0 and spans the full original target; no later-fragment execution claimed',
    'sourceScan': 'extended-original/otzaria-full-canonical-paragraph-scan.json'}

ramban_path = ORIGINAL / 'Ramban-on-Genesis-1-v3.json'
assert digest(ramban_path.read_bytes()) == '602abd2fc2aeb7d560874d5c76d2021fee06a909568f7eda430b86ea0808ad47'
ramban = json.loads(ramban_path.read_text())
source = next(x for x in ramban['versions'] if x.get('isSource'))
translation = next(x for x in ramban['versions'] if x.get('language') == 'en')
source_text = reader_plain(source['text'][0][0])
translation_text = reader_plain(translation['text'][0][0])
canonical = source_text + '\n' + translation_text
assert utf16(source_text) == 4509 and utf16(translation_text) == 5803 and utf16(canonical) == 10313
assert digest(canonical.encode()) == '54f799e8c429964d4185a90ecb8f5a95e525c2c56df7b9abcaaf51d262c745a2'
quote = 'IN THE BEGINNING G-D CREATED. Rabbi Yitzchak said: The Torah, which is the book'
assert canonical.count(quote) == 1 and canonical.index(quote) == 4510
import gzip
related_path = ROOT / 'sefaria-legacy/Genesis-1-related.json.gz'
links = json.loads(gzip.decompress(related_path.read_bytes()))['links']
relationship = next(x for x in links if x.get('_id') == '4f1e0d7a1c81c4cf8a4149e6')
assert relationship['anchorRef'] == 'Genesis 1:1'
assert relationship['ref'] == relationship['sourceRef'] == 'Ramban on Genesis 1:1:1'
legacy = next(x for x in fixture['cases'] if x['backend'] == 'sefaria')
old_long = legacy['extendedCoverage']['longCommentary']
legacy['extendedCoverage']['longCommentary'] = {
    'sourceLocator':old_long['sourceLocator'], 'sourceExcerpt':old_long['sourceExcerpt'],
    'targetLocator':'sefaria|Ramban on Genesis|ref:Ramban on Genesis 1:1:1',
    'targetText':canonical, 'targetPlainText':quotation(canonical), 'selectionQuote':quote,
    'tailExcerpt':excerpt(canonical, tail=True), 'textMode':'both', 'representation':'laterFragment',
    'navigation':{'bookTitle':legacy['bookTitle'], 'workKey':legacy['workKey'],
        'sectionLocator':legacy['sectionLocator'], 'tocPath':legacy['tocPath'],
        'groupID':'sefaria|Ramban on Genesis', 'groupTitle':relationship['collectiveTitle']['he'],
        'sectionSourceLocators':legacy['extendedCoverage']['sectionSourceLocators']}}
legacy['extendedCoverage'].pop('fragmentAnnotationUnavailable')
proof = write_json('sefaria-ramban-both-original-witness.json', {
    'kind':'ORIGINAL_PROVIDER_SAME_SEGMENT_PAIRED_PRESENTATION_NOT_NATIVE_EXECUTION',
    'rawResponse':file_evidence(ramban_path), 'rawRelationship':relationship,
    'sourceVersion':{k:v for k,v in source.items() if k != 'text'},
    'translationVersion':{k:v for k,v in translation.items() if k != 'text'},
    'sourceUTF16':utf16(source_text), 'translationUTF16':utf16(translation_text),
    'sourceSHA256':digest(source_text.encode()), 'translationSHA256':digest(translation_text.encode()),
    'canonicalUTF16':utf16(canonical),'canonicalUTF8':len(canonical.encode()), 'canonicalSHA256':digest(canonical.encode()),
    'literalUniqueLaterQuote':quote, 'literalQuoteStartUTF16':utf16(canonical[:canonical.index(quote)]),
    'presentationContract':'original LibraryPresentationPolicy.text(.both): normalized source + one newline + normalized translation of the SAME provider segment',
    'differentSegmentDocumentsConcatenated':False, 'nativeUIExecuted':False, 'qualificationMode':False})
legacy['evidence'] += [file_evidence(ramban_path), file_evidence(ORIGINAL / (ramban_path.name+'.receipt.json')),proof]
fixture['status'] = 'PARTIAL_INDEPENDENT_ORIGINAL_REPRESENTATIONS_NOT_NATIVE_QUALIFIED'
fixture['pending'] = ['Merge the embedded provider own original runtime responses/identities',
    'Execute actual original native UI for boundary/dense/two-pane/long-tail and representation-specific original annotations',
    'Otzaria genuine original data uses wholeDocument; no Otzaria later-fragment native coverage is claimed']
receipt = write_json('partial-original-provider-cases-extended-paired.json',fixture)
print(json.dumps({'fixture':receipt, 'proof':proof,
    'otzaria':{'textMode':'source','representation':'wholeDocument','canonicalUTF16':1622},
    'sefaria':{'textMode':'both','representation':'laterFragment','canonicalUTF16':10313,
               'canonicalSHA256':digest(canonical.encode())}, 'nativeUIExecuted':False},ensure_ascii=False))
