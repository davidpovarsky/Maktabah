"""Read original provider records and retain independent native-test witnesses.

This script never imports application code, reads StudyGraph/UI output, modifies
the source database, or supplies a mocked provider. The two text normalizations
are independently implemented from the existing original reader contracts.
"""
import ctypes
import gzip
import hashlib
import json
import pathlib
import re
import sqlite3
import unicodedata

ROOT = pathlib.Path('/Users/m1/builds/otzaria-unified-study-release-20261129/provider-oracle')
INPUTS = ROOT / 'source-inputs'
OUT = INPUTS / 'extended-original'
OUT.mkdir(parents=True, exist_ok=True)
DB = ROOT / 'official-miniTest10/miniTest10-seforim.db'
DICT = ROOT / 'official-miniTest10/original-zstd-dictionary.bin'
con = sqlite3.connect('file:' + str(DB) + '?mode=ro', uri=True)
con.execute('PRAGMA query_only=ON')
con.row_factory = sqlite3.Row

def digest(data):
    return hashlib.sha256(data).hexdigest()

def utf16(text):
    return len(text.encode('utf-16-le')) // 2

def write_json(name, value):
    path = OUT / name
    data = (json.dumps(value, ensure_ascii=False, indent=2) + '\n').encode()
    path.write_bytes(data)
    return {'relativePath': str(path.relative_to(INPUTS)), 'bytes': len(data), 'sha256': digest(data)}

def evidence(path):
    data = path.read_bytes()
    return {'relativePath': str(path.relative_to(INPUTS)), 'bytes': len(data), 'sha256': digest(data)}

z = ctypes.CDLL('/opt/homebrew/lib/libzstd.dylib')
z.ZSTD_createDCtx.restype = ctypes.c_void_p
z.ZSTD_getFrameContentSize.argtypes = [ctypes.c_void_p, ctypes.c_size_t]
z.ZSTD_getFrameContentSize.restype = ctypes.c_ulonglong
z.ZSTD_decompress_usingDict.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t,
    ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t]
z.ZSTD_decompress_usingDict.restype = ctypes.c_size_t
z.ZSTD_isError.argtypes = [ctypes.c_size_t]
z.ZSTD_isError.restype = ctypes.c_uint
ctx = z.ZSTD_createDCtx()
dictionary = DICT.read_bytes()

def decode(raw):
    size = z.ZSTD_getFrameContentSize(raw, len(raw))
    assert 0 <= size < 20_000_000, size
    buffer = ctypes.create_string_buffer(size)
    size = z.ZSTD_decompress_usingDict(ctx, buffer, size, raw, len(raw), dictionary, len(dictionary))
    assert not z.ZSTD_isError(size)
    return buffer.raw[:size].decode('utf-8')

def otzaria_plain(raw):
    text = re.sub(r'<br(?: ?/)?>|</(?:p|h[1-4])>', '\n', raw, flags=re.I)
    text = re.sub(r'<[^>]+>', '', text)
    for a, b in [('&nbsp;', ' '), ('&quot;', '"'), ('&apos;', "'"), ('&#39;', "'"),
                 ('&lt;', '<'), ('&gt;', '>'), ('&amp;', '&')]:
        text = text.replace(a, b)
    return re.sub(r'\n{3,}', '\n\n', text).strip()

def reader_plain(raw):
    text = re.sub(r'<br\s*/?>', '\n', raw, flags=re.I)
    text = re.sub(r'<[^>]+>', '', text)
    for a, b in [('&nbsp;', ' '), ('&thinsp;', '\u2009'), ('&#8201;', '\u2009'),
                 ('&ensp;', '\u2002'), ('&emsp;', '\u2003'), ('&amp;', '&'),
                 ('&lt;', '<'), ('&gt;', '>'), ('&quot;', '"')]:
        text = text.replace(a, b)
    return re.sub(r'\{[psפס]\}', '\n', text).strip()

def quotation(raw):
    controls = {0x061c, 0x200e, 0x200f, *range(0x202a, 0x202f), *range(0x2066, 0x206a)}
    text = ''.join(c for c in unicodedata.normalize('NFD', raw)
                   if ord(c) not in controls and not unicodedata.category(c).startswith('M'))
    return ' '.join(text.split())

def excerpt(text, tail=False):
    # Retain a literal independently observed substring; never add punctuation.
    words = list(re.finditer(r'\S+', text))
    assert words
    chosen = words[max(0, len(words) - 15):] if tail else words[:15]
    value = text[chosen[0].start():chosen[-1].end()]
    assert len(quotation(value)) >= 10
    return value

def locator(book, index):
    return 'otzaria|book:%d|line:%d' % (book, index)

raw_rows = {}
def line(book, index):
    key = (book, index)
    if key not in raw_rows:
        row = dict(con.execute('SELECT l.*,b.title,b.collectiveTitleHe,lc.content FROM line l '
            'JOIN line_content lc ON lc.id=l.id JOIN book b ON b.id=l.bookId '
            'WHERE l.bookId=? AND l.lineIndex=?', key).fetchone())
        compressed = row.pop('content')
        raw = decode(compressed)
        canonical = reader_plain(otzaria_plain(raw))
        row.update(rawText=raw, originalReaderText=otzaria_plain(raw), canonicalTargetText=canonical,
                   compressedSHA256=digest(compressed), rawTextSHA256=digest(raw.encode()),
                   canonicalUTF16=utf16(canonical), canonicalSHA256=digest(canonical.encode()))
        raw_rows[key] = row
    return raw_rows[key]

# This section is defined by the original line_toc/TOC chapter contract, not
# inferred merely from a numeric interval or from the new study implementation.
toc = [dict(x) for x in con.execute('SELECT te.*,tt.text,l.lineIndex FROM tocEntry te '
    'JOIN tocText tt ON tt.id=te.textId LEFT JOIN line l ON l.id=te.lineId WHERE te.id IN(599,718,719)')]
mapping = [dict(x) for x in con.execute('SELECT l.id,l.lineIndex,lt.tocEntryId,te.level,te.parentId '
    'FROM line l JOIN line_toc lt ON lt.lineId=l.id JOIN tocEntry te ON te.id=lt.tocEntryId '
    'WHERE l.bookId=28 AND lt.tocEntryId=718 ORDER BY l.lineIndex,lt.tocEntryId')]
indices = [x['lineIndex'] for x in mapping if line(28, x['lineIndex'])['originalReaderText'].strip()]
assert indices == list(range(2142, 2319)) and len(indices) == 177
order = [locator(28, i) for i in indices]

SQL = '''WITH win AS(SELECT id,lineIndex FROM line WHERE bookId=28 AND id IN
  (SELECT lineId FROM line_toc WHERE tocEntryId=718)),
matched AS(
 SELECT id linkid,0 side,sourceLineId aid FROM link WHERE sourceBookId=28 AND sourceLineId IN(SELECT id FROM win)
 UNION SELECT id,1,targetLineId FROM link WHERE targetBookId=28 AND targetLineId IN(SELECT id FROM win)
 UNION SELECT l.id,lc.side,lc.lineId FROM link l JOIN link_coverage lc ON lc.linkId=l.id
   WHERE lc.lineId IN(SELECT id FROM win) AND ((lc.side=0 AND l.sourceBookId=28) OR (lc.side=1 AND l.targetBookId=28)))
SELECT DISTINCT l.id,m.side,w.lineIndex anchor,ct.name type,
 CASE m.side WHEN 0 THEN l.targetBookId ELSE l.sourceBookId END targetBookId,
 tl.lineIndex targetLineIndex,tl.id targetLineId,b.title,b.collectiveTitleHe,b.orderIndex,
 l.sourceBookId,l.targetBookId originalTargetBookId
FROM matched m JOIN link l ON l.id=m.linkid JOIN win w ON w.id=m.aid
 JOIN connection_type ct ON ct.id=l.connectionTypeId
 JOIN line tl ON tl.id=CASE m.side WHEN 0 THEN l.targetLineId ELSE l.sourceLineId END
 JOIN book b ON b.id=tl.bookId
WHERE NOT EXISTS(SELECT 1 FROM link_suppressed_side s WHERE s.linkId=l.id AND s.side=m.side)
 AND l.sourceBookId!=l.targetBookId
 AND (m.side=0 OR ct.name IN('COMMENTARY','SUPER_COMMENTARY','TARGUM','MIDRASH','PARSHANUT',
 'DIBUR_HAMATCHIL','ELUCIDATION','EXPLICATION','FOOTNOTES','REFERENCE','QUOTATION','MESORAT_HASHAS',
 'EIN_MISHPAT','MISHNAH_IN_TALMUD','RELATED','OTHER','SIFREI_MITZVOT','ESSAY','ALLUSION','LITURGY','LAW','SUMMARY'))
ORDER BY b.orderIndex,tl.lineIndex,l.id'''
relations = [dict(x) for x in con.execute(SQL)]
dense = [x for x in relations if x['anchor'] == 2188 and x['targetBookId'] == 3764]
assert [x['targetLineIndex'] for x in dense] == [220, 230, 235, 781, 797, 799]
second = next(x for x in relations if x['anchor'] == 2188 and x['targetBookId'] == 103)
assert second['targetLineIndex'] == 95
for row in dense + [second]:
    coverage = [x[0] for x in con.execute('SELECT ln.lineIndex FROM link_coverage lc JOIN line ln '
        'ON ln.id=lc.lineId WHERE lc.linkId=? AND lc.side=? AND ln.bookId=? ORDER BY ln.lineIndex',
        (row['id'], 1 - row['side'], row['targetBookId']))]
    row['originalOppositeCoverage'] = coverage
    assert set(coverage + [row['targetLineIndex']]) == {row['targetLineIndex']}
    line(row['targetBookId'], row['targetLineIndex'])

long_row = next(x for x in relations if x['anchor'] == 2160 and x['targetBookId'] == 3276 and x['targetLineIndex'] == 764)
long_text = line(3276, 764)['canonicalTargetText']
assert utf16(long_text) > 1200
long_quote = excerpt(long_text, tail=True)
assert long_text.count(long_quote) == 1

# Complete independent corpus scan resolves whether the shipped native fragment
# guard is applicable to this real fixture. It does not pretend small paragraphs
# become separate fragments or concatenate separately located documents.
multi = []
scanned = 0
for row in con.execute('SELECT l.id,l.bookId,l.lineIndex,l.charCount,lc.content FROM line l JOIN line_content lc ON lc.id=l.id ORDER BY l.id'):
    item = dict(row)
    raw = decode(item.pop('content'))
    text = reader_plain(otzaria_plain(raw))
    paragraphs = [p for p in re.split(r'[\n\r\u2028\u2029]+', text) if p.strip()]
    scanned += 1
    if len(paragraphs) > 1:
        item.update(canonicalUTF16=utf16(text), paragraphUTF16=[utf16(x) for x in paragraphs],
                    rawTextSHA256=digest(raw.encode()), canonicalSHA256=digest(text.encode()))
        multi.append(item)
scan_evidence = write_json('otzaria-full-canonical-paragraph-scan.json', {
    'kind': 'INDEPENDENT_ORIGINAL_PROVIDER_SCAN_NOT_NATIVE_EXECUTION', 'readOnly': True,
    'databaseBytes': DB.stat().st_size, 'databaseSHA256': digest(DB.read_bytes()),
    'dictionarySHA256': digest(dictionary), 'scannedRows': scanned,
    'canonicalNormalization': 'original otsariaPlainText then original readerPlainText; no study splitter used',
    'multiParagraphRows': multi,
    'longMultiParagraphRows': [x for x in multi if x['canonicalUTF16'] > 1200],
    'qualificationMode': False})
assert scanned == con.execute('SELECT COUNT(*) FROM line').fetchone()[0]

fixture = json.loads((INPUTS / 'partial-original-provider-cases.json').read_text())
otzaria = next(x for x in fixture['cases'] if x['backend'] == 'otzaria')
otzaria['extendedCoverage'] = {
    'sectionSourceLocators': order,
    'sectionAnchors': {name: {'sourceLocator': locator(28, index),
        'sourceExcerpt': line(28, index)['originalReaderText'].split('{')[0].strip()}
        for name, index in [('beginning', indices[0]), ('middle', indices[len(indices)//2]), ('end', indices[-1])]},
    'secondGroupID': 'otzaria|book:103', 'secondGroupTitle': second['collectiveTitleHe'] or second['title'],
    'dense': {
        'sourceLocator': locator(28, 2188), 'sourceExcerpt': line(28, 2188)['originalReaderText'],
        'primaryTargets': [{'targetLocator': locator(3764, x['targetLineIndex']),
            'targetExcerpt': excerpt(line(3764, x['targetLineIndex'])['canonicalTargetText'], tail=i==len(dense)-1)}
            for i, x in enumerate(dense)],
        'secondGroupTarget': {'targetLocator': locator(103, 95),
            'targetExcerpt': excerpt(line(103, 95)['canonicalTargetText'])},
        'navigation': {'bookTitle': otzaria['bookTitle'], 'workKey': otzaria['workKey'],
            'sectionLocator': otzaria['sectionLocator'], 'tocPath': otzaria['tocPath'],
            'groupID': 'otzaria|book:3764', 'groupTitle': dense[0]['collectiveTitleHe'] or dense[0]['title'],
            'sectionSourceLocators': order}},
    'longCommentary': {'sourceLocator': locator(28, 2160), 'sourceExcerpt': line(28, 2160)['originalReaderText'],
        'targetLocator': locator(3276, 764), 'targetText': long_text,
        'targetPlainText': quotation(long_text), 'selectionQuote': long_quote},
    'fragmentAnnotationUnavailable': {
        'reason': 'No canonical target row in this original fixture has both >1200 UTF16 and multiple real paragraphs; native short text remains fragment0.',
        'scanEvidence': scan_evidence['relativePath'], 'nativeExecuted': False}}

otz_proof = write_json('otzaria-extended-selected-source-proof.json', {
    'kind': 'ORIGINAL_SQLITE_AND_ORIGINAL_READER_CONTRACT_NOT_STUDY_OUTPUT', 'readOnly': True,
    'sourceCommit': '233073f80b5bc4434cc03a99de7999fd279d305d',
    'readingUnitContract': 'Source/Otzaria/Reading/OtzariaReadingUnitService.swift; deepest line_toc mappings, chapter ancestor, sourceLines ordered by lineIndex; TOC718 is not first root child so no held root-title lines attach',
    'tocRows': toc, 'lineTOCMappings': mapping, 'relationshipSQL': SQL,
    'denseRowsInOriginalServiceOrder': dense, 'secondGroupRow': second, 'longTargetRow': long_row,
    'selectedOriginalRows': [raw_rows[k] for k in sorted(raw_rows)],
    'qualificationMode': False})
otzaria['evidence'] += [scan_evidence, otz_proof]

legacy = next(x for x in fixture['cases'] if x['backend'] == 'sefaria')
genesis = json.loads((ROOT / 'sefaria-legacy/Genesis-1-v3.json').read_text())
rashi = json.loads((ROOT / 'sefaria-legacy/Rashi-on-Genesis-1-v3.json').read_text())
sforno_path = OUT / 'Sforno-on-Genesis-1-v3.json'
sforno = json.loads(sforno_path.read_text())
links = json.loads(gzip.decompress((ROOT / 'sefaria-legacy/Genesis-1-related.json.gz').read_bytes()))['links']

def source_version(dto):
    matches = [x for x in dto['versions'] if x.get('isSource')]
    assert len(matches) == 1
    return matches[0]

g = source_version(genesis); ra = source_version(rashi); sf = source_version(sforno)
assert genesis['sectionRef'] == 'Genesis 1' and len(g['text']) == 31
refs = ['Genesis 1:%d' % (i+1) for i, s in enumerate(g['text']) if reader_plain(s)]
legacy_order = ['sefaria|Genesis|ref:' + x for x in refs]
def legacy_anchor(verse):
    return {'sourceLocator': 'sefaria|Genesis|ref:Genesis 1:%d' % verse,
            'sourceExcerpt': excerpt(reader_plain(g['text'][verse-1]))}

def includes(row, ref):
    expanded = row.get('anchorRefExpanded')
    return ref in expanded if expanded else row.get('anchorRef') == ref

legacy_dense = [x for x in links if x.get('index_title') == 'Rashi on Genesis' and includes(x, 'Genesis 1:11')]
assert [x['sourceRef'] for x in legacy_dense] == ['Rashi on Genesis 1:11:%d' % i for i in range(1,6)]
legacy_second = next(x for x in links if x.get('sourceRef') == 'Sforno on Genesis 1:11:1' and includes(x, 'Genesis 1:11'))
legacy_long_link = next(x for x in links if x.get('sourceRef') == 'Rashi on Genesis 1:1:2' and includes(x, 'Genesis 1:1'))
legacy_long = reader_plain(ra['text'][0][1]); legacy_tail = excerpt(legacy_long, tail=True)
assert utf16(legacy_long) > 1200 and legacy_long.count(legacy_tail) == 1
legacy['extendedCoverage'] = {
    'sectionSourceLocators': legacy_order,
    'sectionAnchors': {name: legacy_anchor(verse) for name,verse in [('beginning',1),('middle',16),('end',31)]},
    'secondGroupID': 'sefaria|Sforno on Genesis', 'secondGroupTitle': legacy_second['collectiveTitle']['he'],
    'dense': {**legacy_anchor(11), 'primaryTargets': [
        {'targetLocator': 'sefaria|Rashi on Genesis|ref:' + row['sourceRef'],
         'targetExcerpt': excerpt(reader_plain(ra['text'][10][i]), tail=i==len(legacy_dense)-1)}
        for i,row in enumerate(legacy_dense)],
        'secondGroupTarget': {'targetLocator': 'sefaria|Sforno on Genesis|ref:Sforno on Genesis 1:11:1',
            'targetExcerpt': excerpt(reader_plain(sf['text'][10][0]))}},
    'longCommentary': {**legacy_anchor(1), 'targetLocator': 'sefaria|Rashi on Genesis|ref:Rashi on Genesis 1:1:2',
        'targetText': legacy_long, 'targetPlainText': quotation(legacy_long), 'selectionQuote': legacy_tail},
    'fragmentAnnotationUnavailable': {'reason': 'Retained original Genesis1/Rashi1 and independently fetched Ramban/Sforno/IbnEzra1 default source editions have no genuine multiparagraph target. No synthetic paragraph separators supplied.', 'nativeExecuted': False}}
legacy_proof = write_json('sefaria-extended-selected-source-proof.json', {
    'kind': 'ORIGINAL_SEFARIA_API_RESPONSES_NOT_STUDY_OUTPUT', 'sourceSectionRef': genesis['sectionRef'],
    'sourceVersion': g['versionTitle'], 'primaryTargetVersion': ra['versionTitle'],
    'secondTargetVersion': sf['versionTitle'], 'completeSectionSegmentRefs': refs,
    'denseOriginalRelationshipRows': legacy_dense, 'secondGroupOriginalRelationshipRow': legacy_second,
    'longOriginalRelationshipRow': legacy_long_link,
    'longCanonicalUTF16': utf16(legacy_long), 'longCanonicalSHA256': digest(legacy_long.encode()),
    'qualificationMode': False})
legacy['evidence'] += [evidence(sforno_path), evidence(OUT / (sforno_path.name + '.receipt.json')), legacy_proof]
fixture['status'] = 'PARTIAL_INDEPENDENT_EXTENDED_SOURCE_DRAFT_NOT_NATIVE_QUALIFIED'
fixture['pending'] = ['Merge genuine original embedded provider observation',
    'Native execute original boundary/dense/two-pane/long-text witnesses',
    'A genuine nonzero later-fragment target is absent from the original Otzaria miniTest10 fixture; no such native claim is made']
result = write_json('partial-original-provider-cases-extended.json', fixture)
print(json.dumps({'fixture':result,'sourceCount':len(fixture['cases']),
    'otzaria':{'sectionUnits':len(order),'denseTargets':len(dense),'longUTF16':utf16(long_text),
               'allOriginalRowsScanned':scanned,'multipleParagraphRows':len(multi),
               'longMultipleParagraphRows':sum(x['canonicalUTF16']>1200 for x in multi)},
    'sefaria':{'sectionUnits':len(legacy_order),'denseTargets':len(legacy_dense),'longUTF16':utf16(legacy_long)},
    'nativeQualified':False},ensure_ascii=False))
