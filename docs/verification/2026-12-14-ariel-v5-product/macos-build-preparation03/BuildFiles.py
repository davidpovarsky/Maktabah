import hashlib, json, os, pathlib, re, stat, subprocess, sys

root = pathlib.Path(sys.argv[1]).resolve()
source = root / 'source'
expected = json.loads((root / 'ORIGINAL-SOURCE-OBJECTS.json').read_text())

def sha256(path):
    digest = hashlib.sha256()
    with path.open('rb') as stream:
        for block in iter(lambda: stream.read(65536), b''):
            digest.update(block)
    return digest.hexdigest()

def git(args, cwd=source):
    return subprocess.check_output(['/usr/bin/git', *args], cwd=cwd, text=True, timeout=20)

def entries(cwd):
    result = []
    raw = subprocess.check_output(['/usr/bin/git', 'ls-tree', '-rz', 'HEAD'], cwd=cwd, timeout=20)
    for row in raw.split(b'\0'):
        if not row: continue
        header, name = row.split(b'\t', 1)
        mode, kind, oid = header.decode().split()
        result.append({'path': os.fsdecode(name), 'mode': mode, 'type': kind, 'oid': oid})
    return result

def verify_repo(cwd, revision, manifest=None):
    assert git(['rev-parse', 'HEAD'], cwd).strip() == revision
    actual = entries(cwd)
    if manifest is not None: assert actual == manifest
    proof = []
    for entry in actual:
        p = cwd / entry['path']
        assert p.parent.resolve().is_relative_to(root)
        if entry['type'] == 'commit':
            proof.append({'path': entry['path'], 'gitlink': entry['oid'], 'submodule': verify_repo(p, entry['oid'])})
            continue
        assert entry['type'] == 'blob'
        info = p.lstat()
        if entry['mode'] == '120000':
            assert stat.S_ISLNK(info.st_mode)
            data = os.fsencode(os.readlink(p))
        else:
            assert stat.S_ISREG(info.st_mode)
            data = p.read_bytes()
            assert bool(info.st_mode & stat.S_IXUSR) == (entry['mode'] == '100755')
        blob = hashlib.sha1(b'blob ' + str(len(data)).encode() + b'\0' + data).hexdigest()
        assert blob == entry['oid'], str(p)
        proof.append({'path': entry['path'], 'git_blob_sha': blob, 'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest()})
    assert not git(['status', '--porcelain', '--untracked-files=no'], cwd).strip()
    return {'revision': revision, 'tree': git(['rev-parse', 'HEAD^{tree}'], cwd).strip(), 'files': proof}

def verify_source(label):
    receipt = verify_repo(source, expected['head'], expected['entries'])
    assert receipt['tree'] == expected['tree']
    assert sha256(source / 'gradle.properties') == '9f3bf5fc02f1123c9839f94005299cd7e6051b025a22126e4672a99c20897ef7'
    assert sha256(source / 'SeforimApp/build.gradle.kts') == '440a1a7fe2703bddec1b182db47c82a7a416b2b436007b105deca3b3e23065ff'
    p = root / ('SOURCE-' + label + '.json')
    with p.open('x') as stream: json.dump(receipt, stream, indent=2); stream.write('\n')
    print(json.dumps({'source': label, 'head': receipt['revision'], 'tree': receipt['tree'], 'receipt_sha256': sha256(p)}))

def verify_artifacts():
    graph = json.loads((root / 'EFFECTIVE-GRADLE-GRAPH.json').read_text())
    assert graph['publishMode'] == 'never' and graph['sentry']['telemetry'] is False
    assert graph['sentry']['autoUploadSourceContext'] is False
    text = (root / 'gradle-package.stdout.log').read_text(errors='replace') + (root / 'gradle-package.stderr.log').read_text(errors='replace')
    invocations = [line for line in text.splitlines() if 'Running electron-builder:' in line]
    assert invocations and all('--publish never' in line for line in invocations)
    assert 'BUILD SUCCESSFUL' in text
    image_options = [line for line in text.splitlines() if ('Picked up NATIVE_IMAGE_OPTIONS:' in line and '-J-Xmx10g' in line) or ('memory' in line.lower() and ('10.00GB' in line or '10.00 GB' in line or '10737418240' in line))]
    assert image_options, 'Native builder limit requires actual log evidence'
    preserved = json.loads((root / 'NPM-PROVENANCE.json').read_text())
    packages, locks = [], []
    for item in preserved['records']:
        path = pathlib.Path(item['copy'])
        assert path.parent.resolve() == (root / 'npm-provenance').resolve()
        assert not path.is_symlink() and sha256(path) == item['sha256']
        data = json.loads(path.read_text())
        if item['kind'] == 'package':
            assert data['name'] == 'electron-builder' and data['version'] == item['entry']['version']
            packages.append({'path': str(path), 'original': item['source'], 'version': data['version'], 'sha256': item['sha256']})
        else:
            entry = data['packages']['node_modules/electron-builder']
            assert entry == item['entry'] and entry.get('integrity') and entry.get('resolved', '').startswith('https://')
            locks.append({'path': str(path), 'original': item['source'], 'sha256': item['sha256'], 'electronBuilder': entry})
    assert packages and locks, 'Actual unpinned npm resolution must be preserved'
    assert {p['version'] for p in packages} == {p['electronBuilder']['version'] for p in locks}
    actual_versions = re.findall(r'electron-builder\s+version=([^\s]+)', text)
    assert actual_versions and set(actual_versions).issubset({p['version'] for p in packages}), 'Actual electron-builder log version must match preserved npm package and integrity'
    artifacts = []
    for path in (source / 'SeforimApp/build').rglob('*.dmg'):
        assert path.is_file() and not path.is_symlink() and path.resolve().is_relative_to(root)
        artifacts.append({'path': str(path), 'bytes': path.stat().st_size, 'sha256': sha256(path)})
    assert artifacts and all(p['bytes'] > 0 for p in artifacts)
    receipt = {'scope': 'Original local macOS packaging only; no installation, UI acceptance, notarization, Developer ID signing or publishing', 'artifacts': artifacts, 'electronBuilderPackages': packages, 'electronBuilderLocks': locks, 'actualElectronBuilderVersionsFromLog': actual_versions, 'originalInvocations': invocations, 'nativeBuilderLogEvidence': image_options, 'effectiveGraphSha256': sha256(root / 'EFFECTIVE-GRADLE-GRAPH.json')}
    with (root / 'ARTIFACTS.json').open('x') as stream: json.dump(receipt, stream, indent=2); stream.write('\n')
    print(json.dumps(receipt, indent=2))

if sys.argv[2] in ['BEFORE', 'AFTER']: verify_source(sys.argv[2])
elif sys.argv[2] == 'artifacts': verify_artifacts()
else: raise SystemExit('Unknown original source/artifact operation')
