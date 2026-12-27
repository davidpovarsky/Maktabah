"""Work-level, metadata-only comparison. Run with the pinned CleanRoom snapshot on PYTHONPATH."""
import collections
import csv
import hashlib
import json
import random
import re
import sqlite3
import sys
import unicodedata
from pathlib import Path
from urllib.parse import unquote

from benyehuda.build import EXCERPTS, catalogue, normalized

OPEN, SA, NC, ASK, UNKNOWN = ('open for commercial use', 'share-alike', 'non-commercial',
                               'permission needed', 'unknown')
TERMS = {
    'Dicta': 'CC BY-SA 4.0', 'pninim': 'GFDL 1.3', 'ToratEmet': 'CC BY-NC-SA 2.5',
    'National-Library': 'CC BY-NC-SA 4.0', 'Friedberg': 'CC BY-NC-SA 4.0',
    'Or Breslev': 'CC BY-NC-SA 4.0', 'wikiJewishBooks': 'special permission',
    'tashma': 'all rights reserved', 'yam-HaHachma': 'personal use',
    'Orayta': 'per source', 'OnYourWay': 'per source',
}
EXCLUDED = {'לא רלוונטי', 'לא ממויין', 'לא ממוין', 'בהמתנה', 'לא להכנסה כרגע'}
ORDER = ['PD', 'CC0', 'CC-BY', 'CC-BY-SA', 'CC-BY-NC', 'CC-BY-NC-SA']
VOLUME = re.compile(r'\s*(?:[-–]\s*)?(?:חלק|כרך|חוברת)\s+(?:[א-ת]{1,2}|\d+|ראשון|שני|שלישי|רביעי|חמישי)$')
WORDS = re.compile(r'[^א-תa-z0-9()\-– ]')


def fold(s):
    s = unicodedata.normalize('NFKD', s).lower().replace('־', ' ')
    s = WORDS.sub('', s)
    return ' '.join(s.split())


def stem(s, dicta=False):
    s = VOLUME.sub('', fold(s))
    if dicta:
        s = re.sub(r'\s+(?:[-–]\s*)?[א-ח]$', '', s)
    return s.strip(' -–') or fold(s)


def loose(s):
    s = re.sub(r'\s*\([^()]+\)$', '', stem(s))
    s = re.sub(r'^(?:ספר |מסכת |תלמוד בבלי |בבלי |שות )', '', s)
    return normalized(s.replace('על מסכת ', 'על ').replace('שלחן', 'שולחן').replace('נידה', 'נדה')
                      .replace('חדושי', 'חידושי').replace('תהלים', 'תהילים'))


def otz(path):
    parts = path.split('/')
    source = parts[0].removesuffix('ToOtzaria')
    title = Path(parts[-1]).stem
    sub = parts[parts.index('ספרים')+1:-1]
    flag = next((x for x in sub if x in EXCLUDED), '')
    cat = sub[1] if len(sub) > 1 else ''
    author = parts[-2] if source == 'Ben-Yehuda' and len(sub) > 2 else ''
    # Retain the series and the base work when chapter filenames repeat across folders.
    title = re.sub(r'_(?:conflict|[0-9]+)$', '', title)
    if source != 'Ben-Yehuda' and title.startswith('הערות על '):
        title = title.removeprefix('הערות על ')
    if flag and 'ערוך השולחן - אורח חיים' in sub:
        title = 'ערוך השולחן, אורח חיים'
    elif flag and 'הזוהר המתורגם' in path:
        title = 'הזוהר המתורגם'
    elif 'ירושלמי' in sub and title.startswith('פרק '):
        title = 'תלמוד ירושלמי ' + sub[-1]
    elif 'בבלי - חברותא' in sub:
        title = 'חברותא על ' + title
    elif len(sub) > 2 and 'מפרשי משנה' in sub and ' - ' in title:
        title = sub[2].replace('עיקר תוס יוט', 'עיקר תוספות יום טוב') + ' על משנה ' + title.split(' - ')[1]
    elif len(sub) > 2 and cat in ('מפרשי מקרא', 'ראשונים שס') and ' - ' in title:
        title = sub[2] + ' על ' + title.removeprefix('תלמוד בבלי - ').rsplit(' - ', 1)[0]
    elif 'מדרש רבא' in sub:
        title += ' רבה'
    elif cat == 'משנה' and title.endswith('עדיות') and path.endswith('.pdf'):
        title = 'משנה עדיות'
    elif 'רמבם' in sub and 'משנה תורה' in sub and title.startswith('הלכות '):
        title = 'משנה תורה, ' + title
    elif 'שולחן ערוך' in sub and flag and 'שלחן ערוך - ' in sub[-1]:
        title = sub[-1].replace(' - ', ', ')
    elif cat == 'סידור' and len(sub) > 2 and sub[2].startswith('סידור'):
        title = sub[2]
    elif cat == 'לימוד יומי' and len(sub) > 2:
        title = sub[2].replace('חק לישראל', 'חוק לישראל')
    elif 'קיצור שע ילקוט יוסף החדש' in sub:
        title = 'קיצור שולחן ערוך ילקוט יוסף החדש'
    elif 'קובץ בית אהרן וישראל' in sub:
        title = title.split(' - גליון')[0]
    elif title.startswith('בן איש חי - שנה'):
        title = 'בן איש חי'
    elif title.startswith('מדרש רבה - '):
        title = title.split(' - ')[1]
    elif title.startswith('משנה - '):
        title = title.replace(' - ', ' ')
    elif title.startswith('תלמוד בבלי - '):
        title = title.split(' - ')[1]
    if title.startswith(('פרק ', 'פרשת ', 'הלכות ')) and len(sub) > 2:
        title = sub[-1] + ' ' + title
    return title, author, cat, source, flag


def toc(rows):
    for row in rows:
        if 'contents' in row:
            yield from toc(row['contents'])
        elif row.get('title'):
            yield row


def urlkey(url):
    return unquote(url.split('?')[0])


def license_class(value):
    if value in ('PD', 'CC0', 'CC-BY'):
        return OPEN
    if value in ('CC-BY-SA', 'GFDL 1.3', 'CC BY-SA 4.0'):
        return SA
    if 'NC' in value:
        return NC
    if value.startswith('Copyright') or value in ('special permission', 'all rights reserved', 'personal use'):
        return ASK
    return UNKNOWN


def version_rows(base, stage, editions):
    # Review rows are holds, never positive rights evidence. Ignore an incomplete final line.
    ledger = {}
    raw = (stage/'otz-delta-1221-catalog15/ledger.jsonl').read_bytes()
    for line in raw.splitlines(keepends=True):
        if line.endswith(b'\n'):
            entry = json.loads(line)
            ledger[urlkey(entry['url'])] = entry['status']
    admitted = {urlkey(x['url']): x['license'] for x in editions if x['work'].startswith('sefaria:')}
    versions = {(t, row['versionTitle']): row for t, rows in map(json.loads, (base/'licenses.jsonl').open())
                for row in rows if row['title'] == t and row['actualLanguage'] == 'he'}
    for row in json.loads((base/'sefaria.json').read_bytes())['books']:
        if row['language'] != 'Hebrew' or row['versionTitle'] == 'merged':
            continue
        t, v, url = row['title'], row['versionTitle'], urlkey(row['json_url'])
        meta = versions.get((t, v), {})
        lic = meta.get('license') or 'unknown'
        if lic == 'Public Domain':
            lic = 'PD'
        status = ledger.get(url, 'ledger unavailable')
        if url in admitted:
            status, lic = 'included', admitted[url]
        origin = meta.get('versionSource') or ''
        yield dict(title=t, version=v, license=lic, review=status, matched=int(bool(meta)),
                   source=origin, export=row['json_url'])


def wiki_parent(title):
    return re.sub(r' רבה [א-ת]{1,4} [א-ת]{1,4}$', ' רבה', title.split('/')[0])


def save_csv(path, rows):
    with path.open('w', newline='', encoding='utf-8-sig') as f:
        writer = csv.DictWriter(f, fieldnames=rows[0])
        writer.writeheader()
        writer.writerows(rows)


def identity(name):
    return hashlib.sha256(name.encode()).hexdigest()[:20]


def join(values):
    return ' | '.join(sorted(set(filter(None, values))))


class Works:
    def __init__(self):
        self.items = {}
        self.exact = collections.defaultdict(set)
        self.relaxed = collections.defaultdict(set)
        self.sources = []

    def add(self, key, title, author, category, kind, ref, confidence='exact', **extra):
        item = self.items.setdefault(key, dict(title=title, author=author, category=category,
                                               records=[], editions=[], candidates=set()))
        if not item['author'] or (kind == 'Dicta' and author):
            item['author'] = author
        record = dict(id=identity(key), source=kind, reference=ref, title=title, author=author,
                      category=category, confidence=confidence, folder='', excluded='', terms='')
        record.update(extra)
        item['records'].append(record)
        self.sources.append(record)
        self.exact[normalized(title)].add(key)
        self.relaxed[loose(title)].add(key)
        return key

    def choose(self, title, author, kinds):
        def eligible(keys):
            return {k for k in keys if any(r['source'] in kinds for r in self.items[k]['records'])}
        exact = eligible(self.exact.get(normalized(title), ()))
        broader = eligible(self.relaxed.get(loose(title), ()))
        possible = exact or broader
        if author and possible:
            a = normalized(author).removeprefix('רבי')
            compatible = {k for k in possible if a and a in normalized(self.items[k]['author'])}
            if compatible:
                possible = compatible
            elif all(self.items[k]['author'] for k in possible):
                return None, 'unclear', possible
        if len(possible) == 1 and len(normalized(title)) >= 2:
            k = next(iter(possible))
            if k in exact:
                return k, 'exact', set()
            if '(' not in title and '(' not in self.items[k]['title']:
                return k, 'likely', set()
        return None, 'unclear' if possible else 'exact', possible


def build(base, stage, listing):
    editions = json.loads((base/'editions.json').read_bytes())
    versions = list(version_rows(base, stage, editions))
    sef = {v['title']: v for v in toc(json.loads((base/'bucket.json').read_bytes()))}
    ben = catalogue(base/'ben')
    dicta = json.loads((base/'books.json').read_bytes())
    assert len({x['fileName'] for x in dicta}) == 1205
    assert 'https://creativecommons.org/licenses/by-sa/4.0/' in (base/'dicta.md').read_text()
    works = Works()
    lookup = {}
    titles = {x['title'] for x in json.loads((base/'sefaria.json').read_bytes())['books']}
    for name in sorted(titles):
        row = sef[name]
        t = row['heTitle']
        key = 's:' + (stem(t) if VOLUME.search(fold(t)) else fold(t))
        lookup[name] = works.add(key, t, row.get('heCommentator', ''), row['categories'][0],
                                 'Sefaria', name)
    for row in dicta:
        t, author, ref = row['displayName'], row['author'], row['fileName']
        key, level, uncertain = works.choose(t, '', {'Sefaria'})
        # Commentary corpora, responsa and Hasidic works can have identical short names.
        if key and (len(normalized(t)) < 6 or works.items[key]['title'] in {
                'אור המאיר', 'אמרי בינה', 'בית אהרן', 'חיים וחסד', 'מגן אבות', 'נחלת יעקב',
                'שקל הקדש', 'שפתי חכמים', 'פרי הארץ', 'באר יצחק', 'אמרי שפר', 'דרך המלך'}):
            uncertain, key, level = {key}, None, 'unclear'
        key = key or 'd:' + stem(t, True) + '|' + normalized(author)
        lookup['dicta:' + ref] = works.add(key, t, author, row['category'], 'Dicta', ref, level)
        works.items[key]['candidates'].update(uncertain)
    for row in ben:
        ref = 'benyehuda:' + row['ID']
        _, _, suspects = works.choose(row['title'], row['authors'], {'Dicta', 'Sefaria'})
        suspects |= {k for k in works.exact.get(normalized(row['title']), ()) if k.startswith(('d:', 's:'))}
        lookup[ref] = works.add(ref, row['title'], row['authors'], row['genre'].split('.')[-1],
                                'Ben-Yehuda', row['ID'])
        works.items[ref]['candidates'].update(suspects)
    for ed in editions:
        wid, name = ed['work'], ed['title']
        if wid.startswith('he-wiki:'):
            t = wiki_parent(name)
            key, level, uncertain = works.choose(t, '', {'Sefaria', 'Dicta'})
            key = key or 'w:' + t
            works.add(key, t, '', 'Wikisource', 'Wikisource', wid, level)
            works.items[key]['candidates'].update(uncertain)
        else:
            key = lookup[name if wid.startswith('sefaria:') else wid]
        works.items[key]['editions'].append(ed)
        ed['id'] = identity(key)
    # A tractate filename under an omnibus publisher volume is weak evidence, never an absence.
    series = collections.defaultdict(set)
    for r in works.sources:
        if r['source'] == 'Dicta':
            words = fold(r['title']).split()
            for i in range(2, len(words)+1):
                series[normalized(' '.join(words[:i]))].add(lookup['dicta:' + r['reference']])
    ignored = []
    for path in listing.read_text(encoding='utf-8-sig').splitlines():
        if not path.endswith(('.pdf', '.txt')) or '/אודות התוכנה/' in path:
            ignored.append(path)
            continue
        t, a, c, folder, flag = otz(path)
        kinds = {'Sefaria', 'Dicta', 'Wikisource', 'Otzaria'}
        if folder == 'Ben-Yehuda':
            kinds = {'Ben-Yehuda'}
        key, level, uncertain = works.choose(t, a, kinds)
        if folder == 'Dicta':
            direct, conf, possible = works.choose(t, '', {'Dicta'})
            if direct:
                key, level, uncertain = direct, conf, possible
            elif not key:
                words = fold(t).removeprefix('שות ').split()
                for i in range(len(words), 1, -1):
                    related = series.get(normalized(' '.join(words[:i])))
                    if related:
                        uncertain.update(related)
                        break
                level = 'unclear'
        if not key:
            key = 'o:' + (normalized(stem(t)) or t) + '|' + normalized(a)
        works.add(key, t, a, c, 'Otzaria', path, level, folder=folder, excluded=flag,
                  terms=TERMS.get(folder, 'unknown'))
        works.items[key]['candidates'].update(uncertain - {key})
    (base/'excluded-files.txt').write_text('\n'.join(ignored)+'\n')
    return works, versions, editions


def permission(version):
    desc = (version['version'] + ' ' + version['source']).lower()
    if 'friedberg' in desc or 'fjms.' in desc:
        return 'Friedberg / FJMS'
    if re.search(r'torat[ -]?emet|toratemet|-- te\b', desc):
        return 'Torat Emet'
    if re.search(r'on ?your ?way|\boyw\b|mobiletorah', desc):
        return 'On Your Way / original publisher'
    if re.search('daat[.]ac|-- daat| - daat|wikisource', desc) and version['review'] != 'included':
        return 'Sefaria provenance review'
    if 'davidson' in desc:
        return 'Koren / Steinsaltz (confirm holder)'
    if version['review'] == 'ledger unavailable':
        return 'Sefaria provenance review'
    if version['review'] not in ('unreviewed', 'included', 'ledger unavailable'):
        return 'Sefaria provenance review'
    if license_class(version['license']) in (NC, UNKNOWN, ASK):
        return 'Sefaria / named edition publisher'
    return ''


def decision(status, available, sources, versions):
    if status != 'missing':
        return 'skip', ''
    if available:
        return 'can add now', ''
    contacts = {permission(v) for v in versions if permission(v)}
    contacts.update(r['folder'] for r in sources if not r['excluded'] and r['folder']
                    and license_class(r['terms']) in (NC, ASK, SA))
    return ('ask for permission', join(contacts)) if contacts else ('skip', '')


def rank(title, cats, count):
    # Preference for daily study, classic commentaries, then reference. No readership data.
    score = 0
    for n, pattern in [(50, 'Talmud|Halakhah|Mishnah|Tanakh|תלמוד|הלכה|משנה|תנך'),
                       (40, 'Tosefta|Midrash|Responsa|מדרש|שות|שאלות ותשובות'),
                       (30, 'Musar|Chasidut|Liturgy|Jewish Thought|מוסר|חסידות|מחשבה'),
                       (20, 'Reference|reference|Kabbalah|קבלה|ספרות עזר')]:
        if re.search(pattern, cats):
            score = n
            break
    if re.search('משנה תורה|שולחן ערוך|תלמוד |חברותא על|רש"י על|תוספות על|משנה ברורה|ילקוט יוסף', title):
        score += 10
    return score + min(6, (count-1)*3)


def summarize(works, versions):
    grouped = collections.defaultdict(list)
    for v in versions:
        v['contact'] = permission(v)
        grouped[v['title']].append(v)
    rows = []
    for key, item in works.items.items():
        src, ed = item['records'], item['editions']
        sef = [r['reference'] for r in src if r['source'] == 'Sefaria']
        vs = [v for name in sef for v in grouped[name]]
        for v in vs:
            v['id'] = identity(key)
        folders = [r for r in src if r['folder']]
        candidates = item['candidates'] - {key}
        confidence = 'unclear' if candidates or any(
            r['confidence'] == 'unclear' for r in src if not r['excluded']) else ('likely' if any(
            r['confidence'] == 'likely' for r in src) else 'exact')
        status = ('present' if ed else 'unclear' if confidence == 'unclear' else 'missing')
        best = min((v['license'] for v in vs), key=lambda x: ORDER.index(x) if x in ORDER else 99,
                   default='no Hebrew version' if sef else '')
        direct = [r['source'] + ':' + r['reference'] for r in src if r['source'] in ('Dicta', 'Ben-Yehuda')]
        clear = [v for v in vs if not v['contact'] and license_class(v['license']) in (OPEN, SA)]
        available = direct + ['Sefaria:' + v['title'] + ' / ' + v['version'] for v in clear]
        classes = [license_class(x['license']) for x in ed + clear]
        classes.extend(OPEN if r.startswith('Ben-Yehuda:') else SA for r in direct)
        if not classes:
            classes.extend(license_class(r['terms']) for r in folders)
            for v in vs:
                if v['contact'] and license_class(v['license']) in (OPEN, SA):
                    classes.append(ASK)
                else:
                    classes.append(license_class(v['license']))
        action, contact = decision(status, available, folders, vs)
        categories = join(r['category'] for r in src)
        active = [r for r in folders if not r['excluded']]
        score = rank(item['title'], categories, len({r['source'] for r in src if not r['excluded']}) or 1)
        rows.append(dict(id=identity(key), title_he=item['title'], author=item['author'], category=categories,
                         ours_editions=len(ed), ours_work_ids=len({x['work'] for x in ed}), status=status,
                         confidence=confidence, alternatives=join(identity(c) for c in candidates),
                         sefaria='yes' if sef else 'no', sefaria_titles=join(sef), best_hebrew_license=best,
                         otzaria_folders=join(r['folder'] for r in folders),
                         otzaria_terms=join(r['folder']+' / '+r['terms'] for r in folders),
                         otzaria_exclusions=join(r['excluded'] for r in folders),
                         otzaria_listed_files=len(folders), otzaria_unflagged_files=len(active),
                         other_open_source=join(direct), eligible_editions=join(available),
                         license_class=next((v for v in [OPEN, SA, NC, ASK] if v in classes), UNKNOWN),
                         next_step=action, contact=contact, priority=score))
    return sorted(rows, key=lambda x: (-x['priority'], x['title_he'], x['id']))


def write(base, rows, sources, versions, editions):
    save_csv(base/'catalogue.csv', rows)
    with sqlite3.connect(base/'catalogue.sqlite') as db:
        for name, data in [('sources', sources), ('versions', versions), ('editions', editions), ('catalogue', rows)]:
            db.execute('drop table if exists ' + name)
        db.execute('pragma foreign_keys=on')
        for name, data in [('catalogue', rows), ('sources', sources), ('versions', versions), ('editions', editions)]:
            cols = list(data[0])
            spec = [k + (' integer' if isinstance(data[0][k], int) else ' text') for k in cols]
            spec.append('primary key(id)' if name == 'catalogue' else 'foreign key(id) references catalogue(id)')
            db.execute('create table ' + name + '(' + ','.join(spec) + ')')
            db.executemany('insert into '+name+' values ('+','.join('?' for _ in cols)+')',
                           ([json.dumps(x[k], ensure_ascii=False) if isinstance(x[k], list) else x[k]
                             for k in cols] for x in data))
            if name != 'catalogue':
                db.execute(f'create index {name}_id on {name}(id)')
        assert db.execute('pragma integrity_check').fetchall() == [('ok',)]
        assert not db.execute('pragma foreign_key_check').fetchall()
    for label, step in [('open', 'can add now'), ('permission', 'ask for permission')]:
        selected = [r for r in rows if r['next_step'] == step]
        if label == 'permission':
            selected.sort(key=lambda r: r['contact'])
        save_csv(base/(label+'.csv'), selected)
    for label in ('present', 'missing'):
        pool = sorted([r for r in rows if r['status'] == label], key=lambda x: x['id'])
        save_csv(base/('sample-'+label+'.csv'), random.Random(20261227).sample(pool, 100))


if __name__ == '__main__':
    base, stage, listing = map(Path, sys.argv[1:])
    works, versions, editions = build(base, stage, listing)
    rows = summarize(works, versions)
    write(base, rows, works.sources, versions, editions)
    print(collections.Counter((x['status'], x['next_step']) for x in rows))
