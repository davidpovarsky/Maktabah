"""Work-level, metadata-only comparison. Run with the pinned CleanRoom snapshot on PYTHONPATH."""
import collections
import csv
import hashlib
import json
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
    admitted = {urlkey(x['url']): x['license'] for x in editions if x['work'].startswith('sefaria:')}
    ledger = load_ledger(stage, admitted)
    responses = dict(map(json.loads, (base/'licenses.jsonl').open()))
    exported = json.loads((stage/'otz-delta-1221-catalog15/books.json').read_bytes())['books']
    if set(responses) != {x['title'] for x in exported if x['language']=='Hebrew'}:
        raise ValueError('Incomplete Sefaria version lookup')
    versions = {(t, row['versionTitle']): row for t, rows in responses.items()
                for row in rows if row['title'] == t}
    def export_name(value):
        return re.sub(r'[:/\\?*"<>|()]', '', value).strip()
    aliases = collections.defaultdict(list)
    for (title, name), record in versions.items():
        aliases[title, export_name(name)].append(record)
    for row in exported:
        if row['language'] != 'Hebrew' or row['versionTitle'] == 'merged':
            continue
        t, v, url = row['title'], row['versionTitle'], urlkey(row['json_url'])
        meta = versions.get((t, v), {})
        choices = aliases[t, export_name(v)]
        if not meta and len(choices) == 1:
            meta = choices[0]
        lic = meta.get('license') or 'unknown'
        if lic == 'Public Domain':
            lic = 'PD'
        status = ledger[url]
        actual = meta.get('actualLanguage') or ''
        if actual != 'he':
            lic = 'unknown'
        if url in admitted:
            status, lic = 'included', admitted[url]
        origin = meta.get('versionSource') or ''
        yield dict(title=t, version=v, license=lic, review=status, matched=int(bool(meta)),
                   source=origin, export=row['json_url'], actual_language=actual, api_license=meta.get('license') or '', api_version=meta.get('versionTitle') or '')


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



def author_tokens(name):
    return {normalized(w) for w in name.split() if len(normalized(w)) >= 3} - {
        'רבי', 'הרב', 'הלוי', 'כהן', 'הכהן', 'ישראל'}


def family(row):
    """Publisher commentary series use the base corpus to disambiguate the byline."""
    c = row['categories']
    collective = row.get('heCollectiveTitle')
    scope = {'Mishnah': 'משנה', 'Tanakh': 'תנך', 'Tosefta': 'תוספתא'}.get(c[0])
    if len(c) > 1 and c[0] in ('Halakhah', 'Talmud'):
        scope = {'Mishneh Torah': 'משנה תורה', 'Shulchan Arukh': 'שולחן ערוך',
                 'Bavli': 'תלמוד בבלי', 'Yerushalmi': 'תלמוד ירושלמי'}.get(c[1])
    if row['heTitle'].startswith('חידושי הרד״ל על ') and c[0]=='Midrash':
        return 'מדרש רבה', 'חידושי הרד״ל'
    if row['heTitle'].startswith('שם הגדולים,'):
        return 'שם הגדולים', ''
    if 'Peninei Halakhah' in c:
        return 'פניני הלכה', ''
    if c[0] == 'Midrash' and 'Midrash Rabbah' in c and collective:
        return 'מדרש רבה', collective
    if collective and scope and row.get('dependence'):
        return scope, collective
    if scope in ('משנה תורה', 'שולחן ערוך') and row['heTitle'].startswith(scope + ','):
        return scope, ''
    if c[0] == 'Tosefta' and row['heTitle'].startswith('תוספתא '):
        return 'תוספתא', ''
    return None


def is_note(path):
    return bool(re.search(r'/(?:הערות|הקדמה|מבוא|תוכן העני+נים|לוח התיקונים|מפתחות)(?:[ .]|$)', path))


def contextual(title, path, groups):
    for scope in ('משנה תורה', 'שולחן ערוך', 'תלמוד בבלי', 'משנה', 'תנך'):
        if '/' + scope + '/' in path:
            for name in [title, title.split(' על ')[0], Path(path).parent.name]:
                ids = groups.get((scope, loose(name)), set())
                if len(ids) == 1 and len(loose(name)) >= 3:
                    return next(iter(ids))
            break
    return None


def otz_series(path, t):
    parts = path.split('/')
    parent = parts[-2]
    for prefix in ('ילקוט מדרשים', 'בתי מדרשות', 'פניני הלכה', 'הלכות טהרת הבית',
                   'קובץ בית אהרן וישראל', 'שולחן ערוך הרב', 'ספר ימי מוהרנת'):
        if prefix in parts:
            return prefix
    if t.startswith('חוות דעת '):
        return 'חוות דעת'
    if t.startswith(('זמרת הארץ ', 'אור יקר על ')):
        return 'זמרת הארץ' if t.startswith('זמרת הארץ ') else 'אור יקר'
    if t.startswith(('קיצור שע ילקוט יוסף', 'קיצור שולחן ערוך ילקוט יוסף')):
        return 'קיצור שולחן ערוך ילקוט יוסף החדש'
    for name in ('חזון איש', 'דור המלקטים', 'ילקוט מעם לועז', 'תורת הגאונים', 'אש דת',
                 'ישועות יעקב', 'יד יהודה', 'וזה לשונו', 'פרי חדש על שולחן ערוך'):
        if t.startswith((name+' ', name+',')):
            return name
    if 'הגהות מיימוניות על הלכות' in t:
        return 'הגהות מיימוניות על משנה תורה'
    if '/תלמוד ירושלמי/' in path and ' על ' in t:
        return t.split(' על ')[0] + ' על תלמוד ירושלמי'
    if '/תלמוד בבלי/' in path or '/משנה/' in path or '/תנך/' in path:
        if ' על ' in t and len(t.split(' על ')[0]) >= 3:
            return t.split(' על ')[0] + ' על ' + parts[parts.index('ספרים') + 2]
        if parent not in ('ראשונים', 'אחרונים', 'מפרשים') and t.startswith(parent + ' '):
            return parent
    return re.sub(r'\s+-\s+[א-ח]$', '', VOLUME.sub('', t)).strip() or t


def sef_author(schema):
    return join(x.get('he') or x.get('en') for x in schema.get('authors') or [] if isinstance(x, dict))


def link_publisher(works, t, author):
    key, level, candidates = works.choose(t, '', {'Sefaria'})
    if key:
        byline = works.items[key]['author']
        if not (author_tokens(author) & author_tokens(byline)):
            return None, 'unclear', {key}
        level = 'likely'
    return key, level, candidates


def load_ledger(stage, admitted):
    path = stage/'otz-delta-1221-catalog15'
    ledger = {}
    for name, pin in [('ledger.jsonl','8c448ee84215b79574fd9eb444632affb2e2e4f85e654107c3fa65820677fbb9'),
                      ('supplemental.json','816e0a866c54ab43d318e3a261d4515dab4cbb95c5ec2a6b0c2d94b88b2bcbb4')]:
        data = (path/name).read_bytes()
        if hashlib.sha256(data).hexdigest() != pin:
            raise ValueError(name)
        if name.endswith('jsonl'):
            for r in map(json.loads, data.splitlines()):
                ledger[urlkey(r['url'])] = r['status']
        else:
            for r in json.loads(data):
                p = r['provenance']
                assert p['approved'] and admitted[urlkey(p['source_url'])] == p['license']
    assert len(ledger) == 7338
    assert {k for k,v in ledger.items() if v == 'included'} == set(admitted)
    return ledger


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
    index = stage/'otz-delta-1221-catalog15/books.json'
    titles = {x['title'] for x in json.loads(index.read_bytes())['books']}
    schemas = {x['title']: x for x in map(json.loads, (base/'schemas.jsonl').open())}
    if not titles <= schemas.keys():
        raise ValueError('Incomplete Sefaria schema lookup')
    groups = collections.defaultdict(set)
    families = collections.Counter(family(sef[n]) for n in titles)
    for name in sorted(titles):
        row = sef[name]
        t = row['heTitle']
        schema = schemas.get(name, {})
        fam = family(row)
        key = 's:' + name
        label = t
        if fam and families[fam] > 1:
            scope, cycle = fam
            key = 'series:' + scope + '|' + cycle
            label = cycle + ' על ' + scope if cycle else scope
            if cycle:
                groups[scope, loose(cycle)].add(key)
        elif VOLUME.search(fold(t)):
            key = 'vol:' + stem(t)
            label = VOLUME.sub('', t)
        lookup[name] = works.add(key, t, sef_author(schema), row['categories'][0], 'Sefaria', name)
        works.items[key]['title'] = label
        for alias in schema.get('heTitleVariants') or []:
            if len(normalized(alias)) >= 4 and alias != t:
                works.relaxed[loose(alias)].add(key)
    for row in dicta:
        t, author, ref = row['displayName'], row['author'], row['fileName']
        key, level, uncertain = link_publisher(works, t, author)
        key = key or 'd:' + stem(t, True) + '|' + normalized(author)
        lookup['dicta:' + ref] = works.add(key, t, author, row['category'], 'Dicta', ref, level)
        works.items[key]['candidates'].update(uncertain)
    held_ben = {e['work'] for e in editions if e['work'].startswith('benyehuda:')}
    for row in ben:
        ref = 'benyehuda:' + row['ID']
        _, _, suspects = works.choose(row['title'], row['authors'], {'Dicta', 'Sefaria'})
        suspects |= {k for k in works.exact.get(normalized(row['title']), ()) if k.startswith(('d:', 's:'))}
        key = ref
        compatible = [k for k in suspects if len(author_tokens(works.items[k]['author']) &
                      author_tokens(row['authors'])) >= 2]
        if ref in held_ben and len(compatible) == 1:
            key = compatible[0]
            suspects = set()
        lookup[ref] = works.add(key, row['title'], row['authors'], row['genre'].split('.')[-1],
                                'Ben-Yehuda', row['ID'])
        works.items[key]['candidates'].update(suspects)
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
        ed['publisher_era'] = (schemas.get(name, {}).get('era') or '') if wid.startswith('sefaria:') else ''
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
            works.add('asset:'+path, Path(path).name, '', 'auxiliary', 'Otzaria', path,
                      folder=path.split('/')[0].removesuffix('ToOtzaria'), terms='unknown')
            continue
        t, a, c, folder, flag = otz(path)
        if is_note(path):
            works.add('note:'+path, Path(path).stem, a, c, 'Otzaria', path, folder=folder,
                      excluded=flag, terms=TERMS.get(folder, 'unknown'))
            continue
        kinds = {'Sefaria', 'Dicta', 'Wikisource'}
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
        if folder not in ('Dicta', 'Ben-Yehuda'):
            # These publisher identities are supported by Catalog14 section refs or title and author.
            if fold(t) == 'אגרת תימן':
                key = lookup['Iggerot HaRambam']
                level, uncertain = 'likely', set()
                works.add(key, t, a, c, 'Otzaria', path, level, folder=folder, excluded=flag,
                          terms=TERMS.get(folder, 'unknown'))
                continue
            series_key = contextual(t, path, groups)
            if '/פניני הלכה/' in path and 'series:פניני הלכה|' in works.items:
                series_key = 'series:פניני הלכה|'
            if series_key:
                key, level, uncertain = series_key, 'likely', set()
            elif key:
                categories = {r['category'] for r in works.items[key]['records'] if r['source'] != 'Otzaria'}
                # Require corroborating corpus context for a bare filename.
                scope = {'תלמוד בבלי':'Talmud', 'גמרא':'Talmud', 'משנה':'Mishnah',
                         'תנך':'Tanakh', 'מקרא':'Tanakh', 'מדרש':'Midrash', 'מדרשים':'Midrash',
                         'מחשבה':'Jewish Thought', 'מפרשי מקרא':'Tanakh', 'מפרשי משנה':'Mishnah', 'ראשונים שס':'Talmud',
                         'הלכה':'Halakhah', 'קבלה':'Kabbalah', 'חסידות':'Chasidut',
                         'שות':'Responsa', 'ספרי מוסר':'Musar'}.get(c)
                if not (scope in categories or ('Wikisource' in categories and folder=='wikisource')):
                    uncertain, key, level = {key}, None, 'unclear'
                else:
                    level = 'likely'
        if not key:
            title = otz_series(path, t) if folder not in ('Dicta','Ben-Yehuda') else t
            key = 'o:' + (normalized(title) or t) + '|' + normalized(a) + '|' + c
            if folder == 'Ben-Yehuda':
                level = 'unclear'
        else:
            title = works.items[key]['title']
        works.add(key, t, a, c, 'Otzaria', path, level, folder=folder, excluded=flag,
                  terms=TERMS.get(folder, 'unknown'))
        works.items[key]['title'] = title
        works.items[key]['candidates'].update(uncertain - {key})
    (base/'excluded-files.txt').write_text('\n'.join(ignored)+'\n')
    disambiguate(works)
    return works, versions, editions



def disambiguate(works):
    """Do not infer absence across a possible omnibus edition or a conflicting attribution."""
    def core(title):
        return loose(re.split(r' על |, | - | \(', title)[0])

    def tokens(title):
        words = fold(title).split()
        return tuple(sorted(x for x in words if x not in ('על', 'ספר', 'של', 'ביאור', 'קונטרס', 'מסכת')))
    represented = collections.defaultdict(list)
    alternate = collections.defaultdict(set)
    prefixes = collections.defaultdict(set)
    def short(t):
        # Catalogues omit articles, final forms and punctuation in abbreviations.
        words = re.sub('^(ספר|שות|קונטרס|פירוש|ביאור|מאמר) ', '', fold(t)).split()
        return ' '.join(w.removeprefix('ה') if len(w)>3 else w for w in words[:2]).translate(
            str.maketrans('םןףךץ','מנפכצ'))
    for key, item in works.items.items():
        if item['editions']:
            represented[core(item['title'])].append(key)
            for r in item['records']:
                if r['source'] != 'Otzaria':
                    alternate[tokens(r['title'])].add(key)
                    prefixes[short(r['title'])].add(key)
                    for sub in re.split('[:;]',r['title'])[1:]:
                        alternate[tokens(sub)].add(key)
    for key, item in works.items.items():
        if item['editions'] or key.startswith(('benyehuda:', 'note:', 'asset:')):
            continue
        title = item['title']
        if not any(r['source'] == 'Sefaria' or r['folder'] != 'Ben-Yehuda' for r in item['records']):
            continue
        for r in item['records']:
            words = tokens(r['title'])
            if len(words) >= 2:
                item['candidates'].update(alternate[words])
        probe = short(title)
        if len(probe) > 4 and ' ' in probe:
            for alt in prefixes[probe]:
                other = works.items[alt]
                if ' על ' in title and ' על ' in other['title'] and title != other['title']:
                    continue
                if item['author'] and other['author'] and not author_tokens(item['author']) & author_tokens(other['author']):
                    continue
                item['candidates'].add(alt)
        simple = re.sub('^קונטרס | (חושן משפט|אבן העזר|יורה דעה|אורח חיים)$', '', title)
        for alt in represented[core(simple)]:
            other = works.items[alt]
            t = other['title']
            if title == t or loose(title) == loose(t):
                item['candidates'].add(alt)
                continue
            if item['author'] and other['author'] and not author_tokens(item['author']) & author_tokens(other['author']):
                continue
            if ' על ' in title and ' על ' in t:
                if not ('תלמוד בבלי' in title and other['category'] in ('Talmud','תלמוד ומפרשיו')):
                    continue
            item['candidates'].add(alt)


def permission(version):
    desc = (version['version'] + ' ' + version['source']).lower()
    if version['review'] == 'friedberg-review-only' or 'friedberg' in desc or 'fjms.' in desc:
        return 'Friedberg / FJMS'
    if re.search(r'torat[ -]?emet|toratemet|-- te\b', desc):
        return 'Torat Emet'
    if re.search(r'on ?your ?way|\boyw\b|mobiletorah', desc):
        return 'On Your Way / original publisher'
    if re.search('daat[.]ac|-- daat| - daat|wikisource', desc) and version['review'] != 'included':
        return 'Sefaria provenance review'
    if 'davidson' in desc:
        return 'Koren / Steinsaltz (confirm holder)'
    if version['review'] not in ('unreviewed', 'included'):
        return 'Sefaria provenance review'
    if license_class(version['license']) in (NC, UNKNOWN, ASK):
        return 'Sefaria / named edition publisher'
    return ''


def decision(status, available, sources, versions):
    if status != 'missing':
        return 'skip', ''
    if available:
        return 'can add now', ''
    contacts = {permission(v) for v in versions if permission(v) and license_class(v['license']) != UNKNOWN}
    contacts.update(r['folder'] for r in sources if not r['excluded'] and r['folder']
                    and license_class(r['terms']) in (NC, ASK))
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
    if re.search('מורה נבוכים|תשובות הרמב|פרי מגדים על|נקודות הכסף|חידושי הרד|אור זרוע$|השגות הראב|כסף משנה על משנה תורה|אור שמח על משנה תורה|ברטנורא על משנה|חברותא על תלמוד|ביאור שטיינזלץ על תלמוד|משנה ברורה$|פניני הלכה$', title):
        score += 40
    return score + min(6, (count-1)*3)



def classify(key, row, records, versions):
    t = row['title_he']
    refs = [x['reference'] for x in records if x['folder']]
    if row['ours_editions']:
        return 'present'
    if key.startswith(('note:', 'asset:')) or re.search(r'^(הערות|מבוא |מפתח |הקדמה |הקדמת |מפתחות |לוח )', t):
        return 'notes_or_auxiliary_file'
    if key.startswith('benyehuda:') or row['otzaria_folders'] == 'Ben-Yehuda':
        return 'unclear' if any(r['category'] in ('reference', 'lexicon', 'ספרי עיון') for r in records) else 'non_torah'
    if re.search(r'_(?:conflict|[2-9])\.', ' '.join(refs)) and not versions:
        return 'duplicate'
    if re.search('מפתחות|הערות|מראי מקומות|מילואים ל|תמצית|השלמות ל|נספח|הוספות ל', t+' '+' '.join(Path(p).stem for p in refs)):
        return 'notes_or_auxiliary_file'
    if '/מראי מקומות/' in ' '.join(refs) or re.match('^(כללי ספר |השלמות |קיצור של |לוח |רשימת )',t):
        return 'notes_or_auxiliary_file'
    if 'הלכה ואגדה' == t or 'גילוי וכיסוי בלשון' in t or 'תולדות ישו' in t:
        return 'non_torah'
    if re.search('מסודר על פי|מסודר לפי|דפוס |מהדורת ', t):
        return 'variant_or_other_edition'
    if re.search(r'^(שם הגדולים, מערכת|שדי חמד |אגודת אזוב |נר מצוה ותורה אור;|פרקי |לקוטי תנינא)',t):
        return 'volume_or_part'
    if re.search('משנה ראשונה לספר|; שער |מתוך |פרשת |ריש משפטים|הלכות שבת ועירובין', t):
        return 'volume_or_part'
    if re.search('מתורגם|תרגום אנגלי|מהדורה|נוסח|שניים מקרא|לפי פרקים', t+' '+' '.join(refs)):
        return 'variant_or_other_edition'
    if re.search(r'(^| )(?:פרק|פרשת|סימן|גליון|חלק|כרך) [א-ת0-9]+$|קטעים מ| - [א-ט]$', fold(t)):
        return 'volume_or_part'
    if t in ('כתבי הרמבם','אגרת תימן','כתבי הרמב״ם','דברי תורה','שער הגמול - רמב\'\'ן','יושר דברי אמת','פתיל תכלת','ספר ההגיון','ספר המליצה') and not row['ours_editions']:
        return 'unclear'
    if row['sefaria']=='yes' and (not versions or not any(v['actual_language']=='he' for v in versions)):
        return 'unclear'
    if (not versions and any(token in t for token in (' - ', 'תמצית', 'מתוך', 'ליקוטים', 'מסודר', 'פרקים'))):
        return 'unclear'
    if row['confidence']=='unclear' or (not versions and all('/לא ברור/' in p for p in refs)):
        return 'unclear'
    if not versions and not row['other_open_source'] and not row['otzaria_unflagged_files']:
        return 'unclear'
    if re.match(r'^(?:פרק|פרשת|סימן|חלק|שער|גליון|הלכות) ', fold(t)) and not versions:
        return 'volume_or_part'
    return 'missing_torah_work'


def annotate(row, key, records, versions, ed, clear):
    group = classify(key, row, records, versions)
    row['class'] = group
    row['status'] = 'present' if ed else 'missing' if group == 'missing_torah_work' else group
    row['source_group'] = ('both' if row['sefaria']=='yes' else 'Otzaria only') if row['otzaria_listed_files'] else (
        'Sefaria only' if row['sefaria']=='yes' else 'other')
    licenses = {x['license'] for x in ed + clear if license_class(x['license']) in (OPEN, SA)}
    for r in records:
        if r['source']=='Dicta':
            licenses.add('CC BY-SA 4.0')
        if r['source']=='Ben-Yehuda':
            licenses.add('PD')
    row['open_license'] = join(licenses)
    if licenses:
        status = 'open'
    elif any(license_class(x['license']) in (ASK, NC) or x['review'] in (
            'friedberg-review-only','restrictive-origin') for x in versions) or any(
            license_class(r['terms']) in (ASK, NC) for r in records):
        status = 'permission_needed'
    else:
        status = 'unknown'
    row['license_status'] = status
    if status == 'unknown':
        row['license_class'] = UNKNOWN
    if status == 'permission_needed' and row['license_class'] != NC:
        row['license_class'] = ASK
    if group != 'missing_torah_work' or status == 'unknown':
        row['next_step'] = 'skip'
    if group == 'missing_torah_work' and status == 'permission_needed':
        row['next_step'] = 'ask for permission'
        row['contact'] = row['contact'] or 'original publisher'
    if group == 'unclear':
        row['confidence'] = 'unclear'
    row['matched_sefaria_titles'] = len({x['title'] for x in ed if x['work'].startswith('sefaria:')})
    row['unrepresented_sections'] = join(r['reference'] for r in records if r['source']=='Sefaria'
                                         and ed and r['reference'] not in {x['title'] for x in ed})
    for r in records:
        if r['folder'] and (is_note(r['reference']) or r['category']=='auxiliary'):
            r['class'] = 'notes_or_auxiliary_file'
        elif r['source']=='Otzaria' and r['reference'].endswith('.pdf'):
            r['class'] = 'variant_or_other_edition'
        elif len(records)>1 and (VOLUME.search(fold(r['title'])) or (key.startswith('series:') and r['title']!=row['title_he'])):
            r['class'] = 'volume_or_part'
        elif r['source']=='Otzaria' and re.search(r'_(?:conflict|[2-9])\.',r['reference']):
            r['class'] = 'duplicate'
        else:
            r['class'] = group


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
        annotate(rows[-1], key, src, vs, ed, clear)
    return sorted(rows, key=lambda x: (-x['priority'], x['title_he'], x['id']))



def health_report(base, rows, editions):
    info = json.loads((base/'checks.json').read_bytes())
    groups = collections.defaultdict(list)
    titles = collections.defaultdict(set)
    for e in editions:
        groups[e['id']].append(e)
        titles[normalized(e['title'])].add(e['work'])
    held = [x for x in rows if x['ours_editions']]
    short = [x for x in editions if x['chars'] < 200]
    by_work = collections.Counter(x['work'] for x in editions)
    save_csv(base/'short.csv', short)
    found = []
    details = []
    def section(label, seq, unit='editions'):
        examples = []
        for x in seq:
            name = x.get('title_he',x.get('title'))
            if name not in examples and len(examples)<3:
                examples.append(name)
            details.append(dict(flag=label, id=x['id'], title=name, edition=x.get('edition','')))
        found.append(dict(check=label, count=len(seq), unit=unit, examples=' | '.join(examples)))
    section('empty', [x for x in editions if not x['chars'] or not x['segments']])
    section('under 200 trimmed characters including markup', short)
    section('1 to 3 segments', [x for x in editions if 1 <= x['segments'] <= 3])
    section('no category', [x for x in editions if not x['category']])
    section('source label only', [x for x in editions if x['category'][0] in ('sefaria','wikisource','dicta','benyehuda')])
    for key in ('author','era','license','attribution','approved'):
        section('no structured '+key,[x for x in editions if not x[key]])
    section('no author after publisher join',[x for x in held if not x['author']], 'groups')
    section('no publisher era code',[x for x in editions if not x['publisher_era']])
    section('invalid or repeated segment ref or semantic mismatch',
            [x for x in editions if x['blank_refs'] or x['repeat_refs'] or x['semantic_mismatch']])
    hashes = collections.Counter(x['segment_hash'] for x in editions)
    section('duplicate segment payload',[x for x in editions if hashes[x['segment_hash']]>1])
    section('same normalized source title across IDs',[x for x in editions if len(titles[normalized(x['title'])])>1])
    section('multiple editions for one ID',[x for x in {e['work']:e for e in editions}.values()
                                           if by_work[x['work']]>1], 'source IDs')
    section('several source work IDs',[x for x in held if x['ours_work_ids']>1], 'groups')
    section('multiple publishers',[x for x in held if len({e['work'].split(':')[0] for e in groups[x['id']]})>1], 'groups')
    section('only one short edition per raw work ID',[x for x in short if by_work[x['work']]==1], 'source IDs')
    section('only one short edition after grouping',[x for x in held if x['ours_editions']==1
                                                    and groups[x['id']][0]['chars']<200], 'groups')
    section('one edition and at most 3 segments after grouping',[x for x in held if x['ours_editions']==1
                                               and groups[x['id']][0]['segments']<=3], 'groups')
    section('explicit excerpt or chapter only',[x for x in held if x['ours_editions']==1 and
            (groups[x['id']][0]['work'] in {'benyehuda:'+str(i) for i in EXCERPTS}
             or re.search('קטעים מתוך|פרק ראשון$|\\(קטעים\\)', x['title_he']))], 'groups')
    section('only some publisher sections represented',[x for x in held if x['unrepresented_sections']
            and x['matched_sefaria_titles']], 'groups')
    section('one edition of a multi-section series',[x for x in held if x['unrepresented_sections']
            and x['matched_sefaria_titles'] and x['ours_editions']==1], 'groups')
    section('only subpages without parent edition',[x for x in held if all(
        e['work'].startswith('he-wiki:') and wiki_parent(e['title'])!=e['title'] for e in groups[x['id']])], 'groups')
    save_csv(base/'health.csv',found)
    save_csv(base/'health-details.csv',details)
    assert info['segments'] == sum(x['segments'] for x in editions)
    assert info['edition_count'] == len(editions) == sum(x['ours_editions'] for x in rows)


def write(base, rows, sources, versions, editions):
    health_report(base, rows, editions)
    save_csv(base/'catalogue.csv', rows)
    save_csv(base/'sources.csv', sources)
    save_csv(base/'versions.csv', versions)
    save_csv(base/'lookup-exceptions.csv', [x for x in versions if not x['matched'] or
                                           x['actual_language'] != 'he' or x['api_license'] in ('','unknown')])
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
        if selected:
            save_csv(base/(label+'.csv'), selected)


if __name__ == '__main__':
    base, stage, listing = map(Path, sys.argv[1:])
    works, versions, editions = build(base, stage, listing)
    rows = summarize(works, versions)
    write(base, rows, works.sources, versions, editions)
    print(collections.Counter((x['status'], x['next_step']) for x in rows))
