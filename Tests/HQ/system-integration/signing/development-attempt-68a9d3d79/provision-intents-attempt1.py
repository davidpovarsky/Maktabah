from pathlib import Path
import hashlib, json, os, plistlib, re, shlex, signal, subprocess, time, urllib.parse, urllib.request

BASE = Path('/Users/m1/builds/otzaria-system-integration-20261130')
ROOT = BASE / 'verification/signing-development-68a9d3d79'
STAGE = BASE / 'native-r3'
KEYCHAIN = Path(os.environ['APPLE_SIGNING_KEYCHAIN'])
PROFILE_DIRS = [Path.home() / 'Library/MobileDevice/Provisioning Profiles',
                Path.home() / 'Library/Developer/Xcode/UserData/Provisioning Profiles']
EXPECTED_SHA = '68a9d3d79755b263b61c5ba8565098ef98694959'
EXPECTED_DISTRIBUTION = '644940FCF25D1730DBD1BF7596AEBA7229E2B8FD'
RESULT = ROOT / 'automatic-intents-attempt1.json'


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def command(argv, timeout=30):
    result = subprocess.run(argv, capture_output=True, text=True, timeout=timeout, cwd=STAGE)
    require(result.returncode == 0, argv[0] + ' failed: ' + result.stderr[:1500])
    return result.stdout.strip()


def sanitized(value):
    value = str(value)
    for key in ('ASC_KEY_ID', 'ASC_ISSUER_ID', 'ASC_KEY_PATH'):
        if os.environ.get(key):
            value = value.replace(os.environ[key], '<existing ' + key + '>')
    value = re.sub(r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+', '<redacted JWT>', value)
    value = re.sub(r'-----BEGIN [^-]*PRIVATE KEY-----.*?-----END [^-]*PRIVATE KEY-----',
                   '<redacted private key>', value, flags=re.S)
    return value


def write():
    RESULT.write_text(json.dumps(report, indent=2) + '\n')


def stop_owned_process(process):
    for sig, seconds in ((signal.SIGINT, 10), (signal.SIGTERM, 5), (signal.SIGKILL, 5)):
        if process.poll() is not None:
            return
        os.killpg(process.pid, sig)
        try:
            process.wait(timeout=seconds)
            return
        except subprocess.TimeoutExpired:
            continue
    raise RuntimeError('Owned native process group did not stop')


def current_source():
    admission = json.loads((ROOT / 'ADMISSION.json').read_bytes())
    return {'sourceCommit': command(['git', 'rev-parse', 'HEAD']),
            'files': {p: sha(STAGE / p) for p in admission['files']},
            'gitStatus': command(['git', 'status', '--porcelain']),
            'gitDiffSHA256': hashlib.sha256(subprocess.check_output(['git', 'diff', 'HEAD', '--binary'], cwd=STAGE)).hexdigest()}


def installed_profiles():
    return {str(p): sha(p) for folder in PROFILE_DIRS if folder.exists()
            for p in folder.glob('*.mobileprovision') if p.is_file() and not p.is_symlink()}


def identities():
    rows = []
    for path in sorted((Path.home() / 'Library/Keychains').glob('*')):
        if path.is_file() and (path.name.endswith('.keychain') or path.name.endswith('.keychain-db')):
            rows.append({'keychain': str(path), 'identities': command(['security', 'find-identity', '-v', '-p', 'codesigning', str(path)])})
    return rows


def get(path):
    url = 'https://api.appstoreconnect.apple.com' + path
    request = urllib.request.Request(url, headers={'Authorization': 'Bearer ' + token})
    with urllib.request.urlopen(request, timeout=30) as response:
        require(response.status == 200, 'Unexpected documented API read status')
        return json.load(response)


def certificates():
    query = urllib.parse.urlencode({'limit': '200', 'fields[certificates]':
        'name,certificateType,displayName,serialNumber,platform,expirationDate,activated,certificateContent'})
    data = get('/v1/certificates?' + query)
    require(not data.get('links', {}).get('next'), 'Certificate inventory requires another admitted page')
    import base64
    return [{'id': x['id'], 'type': x['attributes'].get('certificateType'),
             'serial': x['attributes'].get('serialNumber'), 'expirationDate': x['attributes'].get('expirationDate'),
             'activated': x['attributes'].get('activated'),
             'sha1': hashlib.sha1(base64.b64decode(x['attributes']['certificateContent'])).hexdigest().upper()}
            for x in data['data']]


def bundle_profiles():
    data = get('/v1/bundleIds/WCBDK3H87K/profiles?limit=200')
    require(not data.get('links', {}).get('next'), 'Profile inventory requires another admitted page')
    return [{'id': x['id'], **{key: x['attributes'].get(key) for key in
        ('uuid', 'name', 'profileType', 'profileState', 'createdDate', 'expirationDate')}} for x in data['data']]


report = {'schemaVersion': 1, 'status': 'PREPARING', 'sourceCommit': EXPECTED_SHA,
          'target': 'MaktabahSystemIntents', 'timeoutSeconds': 240,
          'purpose': 'Original-target automatic Development provisioning and group-association observation',
          'nativeRuntimeTestsExecuted': 0, 'archiveOrExportExecuted': False, 'uploaded': False}
require(not RESULT.exists(), 'Retain every prior attempt')
default_before = shlex.split(command(['security', 'default-keychain', '-d', 'user']))
require(len(default_before) == 1, 'Expected one exact prior default keychain')
report['defaultKeychainBefore'] = default_before[0]
report['sourceBefore'] = current_source()
admission = json.loads((ROOT / 'ADMISSION.json').read_bytes())
require(report['sourceBefore']['sourceCommit'] == EXPECTED_SHA and
        report['sourceBefore']['files'] == admission['files'] and
        report['sourceBefore']['gitDiffSHA256'] == admission['gitDiffSHA256'], 'Native inputs changed after admission')
free = int(command(['df', '-k', '/System/Volumes/Data']).splitlines()[-1].split()[3]) * 1024
report['diskFreeBeforeBytes'] = free
require(free >= admission['estimatedIncrementalBytes'] + admission['osMarginBytes'], 'Fresh incremental disk budget is not admitted')
auth = subprocess.run(['xcrun', 'altool', '--generate-jwt', '--api-key', os.environ['ASC_KEY_ID'],
    '--api-issuer', os.environ['ASC_ISSUER_ID'], '--p8-file-path', os.environ['ASC_KEY_PATH'],
    '--output-format', 'json'], capture_output=True, text=True, timeout=45)
require(auth.returncode == 0, 'Existing JWT generation failed; credential output not retained')
tokens = re.findall(r'(?<![A-Za-z0-9_-])eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+', auth.stdout + '\n' + auth.stderr)
require(len(tokens) == 1, 'Existing JWT output not identified; nothing retained')
token = tokens[0]
report['certificatesBefore'] = certificates()
report['identitiesBefore'] = identities()
report['profilesBefore'] = installed_profiles()
report['apiProfilesBefore'] = bundle_profiles()
require([x['sha1'] for x in report['certificatesBefore'] if x['type'] == 'DISTRIBUTION'] == [EXPECTED_DISTRIBUTION],
        'Existing Distribution certificate inventory differs')

original = json.loads((BASE / 'verification/r4-68a9d3d79/native-spotlight-preview-68a9d3d79-attempt1.json').read_bytes())['command']
argv = [x for x in original if x != 'CODE_SIGNING_ALLOWED=NO']
argv[argv.index('-scheme') + 1] = 'MaktabahSystemIntents'
argv[argv.index('-resultBundlePath') + 1] = str(ROOT / 'automatic-intents-attempt1.xcresult')
require(argv[-1] == 'build', 'Unexpected original action')
argv[-1:-1] = ['DEVELOPMENT_TEAM=NA6HPWARQ2', 'CHAVRUSATEXT_CODE_SIGN_STYLE=Automatic',
    'CHAVRUSATEXT_CODE_SIGN_IDENTITY=Apple Development', 'MAKTABAH_INTENTS_PROFILE_SPECIFIER=',
    'OTHER_CODE_SIGN_FLAGS=--keychain ' + str(KEYCHAIN), '-allowProvisioningUpdates',
    '-authenticationKeyPath', os.environ['ASC_KEY_PATH'], '-authenticationKeyID', os.environ['ASC_KEY_ID'],
    '-authenticationKeyIssuerID', os.environ['ASC_ISSUER_ID']]
environment = os.environ.copy()
environment.update(PROJECT_ROOT=str(STAGE / 'Vendor/SefariaMobile/Upstream'),
    GOOGLE_SERVICES_FILE=str(STAGE / 'Source/GoogleService-Info.plist'),
    NODE_PATH=str(STAGE / 'Vendor/SefariaMobile/Upstream/node_modules'),
    RCT_NO_LAUNCH_PACKAGER='1', SKIP_BUNDLING='1', FAIL_ON_MISSING_BUNDLE='1')
environment.pop('NODE_OPTIONS', None)
environment['PATH'] = '/Users/m1/.gem/ruby/3.3.0/bin:' + environment.get('PATH', '')
report['command'] = [sanitized(x) for x in argv]
report['sourceEnvironment'] = {k: environment[k] for k in ('PROJECT_ROOT', 'GOOGLE_SERVICES_FILE', 'NODE_PATH',
    'RCT_NO_LAUNCH_PACKAGER', 'SKIP_BUNDLING', 'FAIL_ON_MISSING_BUNDLE')}
report['nodeOptionsPresent'] = 'NODE_OPTIONS' in environment
report['status'] = 'RUNNING'
report['startedUnix'] = time.time()
write()
private = Path.home() / '.config/apple-signing/provisioning-receipts/68a9d3d79'
private.mkdir(parents=True, exist_ok=False, mode=0o700)
raw_log = private / 'automatic-intents-attempt1.raw.log'
started = time.monotonic()
try:
    command(['security', 'default-keychain', '-d', 'user', '-s', str(KEYCHAIN)])
    require(shlex.split(command(['security', 'default-keychain', '-d', 'user'])) == [str(KEYCHAIN)],
            'Approved keychain was not selected')
    with raw_log.open('xb') as log:
        os.chmod(raw_log, 0o600)
        process = subprocess.Popen(argv, cwd=STAGE, env=environment, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
        report['processID'] = process.pid
        write()
        try:
            report['exitCode'] = process.wait(timeout=240)
        except subprocess.TimeoutExpired:
            report['timedOut'] = True
            stop_owned_process(process)
            report['exitCode'] = process.returncode
        except BaseException:
            stop_owned_process(process)
            raise
    report['status'] = 'BUILD_SUCCEEDED' if report['exitCode'] == 0 else 'BUILD_FAILED'
except BaseException as error:
    report['status'] = 'ERROR'
    report['error'] = sanitized(type(error).__name__ + ': ' + str(error))
finally:
    report['durationSeconds'] = time.monotonic() - started
    try:
        command(['security', 'default-keychain', '-d', 'user', '-s', default_before[0]])
        report['defaultKeychainAfter'] = shlex.split(command(['security', 'default-keychain', '-d', 'user']))[0]
        report['defaultKeychainRestored'] = report['defaultKeychainAfter'] == default_before[0]
        require(report['defaultKeychainRestored'], 'Exact previous keychain default was not restored')
    except BaseException as error:
        report['defaultKeychainRestored'] = False
        report['restorationError'] = sanitized(str(error))
        report['status'] = 'RESTORATION_FAILED'
    write()
    report['sourceAfter'] = current_source()
    report['sourceUnchanged'] = report['sourceAfter'] == report['sourceBefore']
    report['identitiesAfter'] = identities()
    report['profilesAfter'] = installed_profiles()
    report['preexistingProfilesUnchanged'] = all(report['profilesAfter'].get(p) == h for p, h in report['profilesBefore'].items())
    try:
        report['certificatesAfter'] = certificates()
        report['apiProfilesAfter'] = bundle_profiles()
        before = {x['id']: x for x in report['certificatesBefore']}
        after = {x['id']: x for x in report['certificatesAfter']}
        report['preexistingCertificatesUnchanged'] = all(after.get(i) == item for i, item in before.items())
        report['newCertificates'] = [item for i, item in after.items() if i not in before]
        report['identityMutationWithinAuthorization'] = report['preexistingCertificatesUnchanged'] and \
            len(report['newCertificates']) <= 1 and all(x['type'] in ('DEVELOPMENT', 'IOS_DEVELOPMENT') for x in report['newCertificates'])
    except BaseException as error:
        report['inventoryAfterError'] = sanitized(str(error))
        report['identityMutationWithinAuthorization'] = False
    report['diskFreeAfterBytes'] = int(command(['df', '-k', '/System/Volumes/Data']).splitlines()[-1].split()[3]) * 1024
    if raw_log.exists():
        text = sanitized(raw_log.read_text(errors='replace'))
        public_log = ROOT / 'automatic-intents-attempt1.log'
        public_log.write_text(text)
        report['logSHA256'] = sha(public_log)
        report['diagnostics'] = [x for x in text.splitlines() if re.search(r'error:|BUILD (FAILED|SUCCEEDED)|certificate.*(maximum|limit|revo)|provisioning profile|No profiles', x, re.I)][:70]
    report['finishedUnix'] = time.time()
    if not all(report.get(k) is True for k in ('defaultKeychainRestored', 'sourceUnchanged',
            'preexistingProfilesUnchanged', 'identityMutationWithinAuthorization')):
        report['status'] = 'INVARIANT_FAILED'
    write()
print(json.dumps({k: report.get(k) for k in ('status', 'exitCode', 'durationSeconds', 'defaultKeychainRestored',
    'sourceUnchanged', 'preexistingProfilesUnchanged', 'preexistingCertificatesUnchanged', 'newCertificates',
    'identityMutationWithinAuthorization', 'diagnostics')}, indent=2))
