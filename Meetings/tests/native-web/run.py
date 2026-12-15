"""Finite localhost Swift SDK/browser acceptance; never a production launcher."""
from pathlib import Path
import hashlib
import json
import os
import re
import secrets
import shutil
import signal
import socket
import subprocess
import sys
import time
import urllib.request

ROOT = Path(__file__).resolve().parents[2]
WORK = Path('/Users/m1/builds/itorah-meetings-contract-f3696f61')
NATIVE = WORK / 'SwiftPackage'
SCRATCH = Path('/Users/m1/caches/managed/derived/93895103be7be6895a15d172/SwiftPM')
CACHE = Path('/Users/m1/caches/managed/packages/3dc5b2d02f026cb189bc2482')
SERVER = Path('/Users/m1/builds/itorah-communication-kit-pilot-20261209/bin/livekit-server')
SERVER_SHA = 'e206308e6b2743e176fb1709c87aaad719684cfcaab5e698f1a20f15c3b1a9d4'
NODE = '/opt/homebrew/bin/node'
os.umask(0o077)

def port_free(port, kind=socket.SOCK_STREAM):
    with socket.socket(socket.AF_INET, kind) as probe:
        if kind == socket.SOCK_STREAM:
            probe.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        probe.bind(('127.0.0.1', port))

def readiness(port, process, seconds=12):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        if process.poll() is not None:
            raise RuntimeError('Owned test service exited before readiness')
        try:
            with socket.create_connection(('127.0.0.1', port), timeout=.2):
                return
        except OSError:
            time.sleep(.1)
    raise RuntimeError('Owned test service readiness deadline')

def main():
    assert sys.platform == 'darwin', 'This specific runner requires the assigned Mac workspace'
    assert str(ROOT).startswith(str(WORK / 'native-web/candidate/'))
    assert shutil.disk_usage(WORK).free > 12 * 1024**3
    assert hashlib.sha256(SERVER.read_bytes()).hexdigest() == SERVER_SHA
    version = subprocess.check_output([str(SERVER), '--version'], text=True).strip()
    assert '1.13.11' in version
    assert (ROOT / 'apps/meetings/.next/BUILD_ID').exists(), 'Build the exact reviewed web source first'
    native_receipt_path = NATIVE / 'chat-source-receipt.json'
    compiled_receipt = json.loads((NATIVE / 'chat-test-result.json').read_text())
    native_sources = json.loads(native_receipt_path.read_text())
    assert compiled_receipt['exitCode'] == 0 and compiled_receipt['sourceUnchanged']
    assert hashlib.sha256(Path(compiled_receipt['log']).read_bytes()).hexdigest() == compiled_receipt['logSHA256']
    sdk_source = ROOT.parent / 'Vendor/iTorahCommunicationKit'
    for source in native_sources:
        for base in [NATIVE, sdk_source]:
            assert hashlib.sha256((base / source['name']).read_bytes()).hexdigest() == source['sha256'], 'Native source differs from the compiled receipt'
    required_native = {'Sources/iTorahCommunicationKit/MeetingChat.swift',
        'Sources/iTorahCommunicationKit/MeetingChatPanel.swift',
        'Tests/iTorahCommunicationKitTests/NativeWebInteropTests.swift'}
    assert required_native.issubset({item['name'] for item in native_sources})
    compiled_swift_files = {item['name'] for item in native_sources if item['name'].endswith('.swift')}
    actual_swift_files = {str(item.relative_to(NATIVE)) for folder in ['Sources', 'Tests'] for item in (NATIVE / folder).rglob('*.swift')}
    assert compiled_swift_files - {'Package.swift'} == actual_swift_files
    web_receipt = json.loads((WORK / 'native-web/web-build-result.json').read_text())
    assert web_receipt['exitCode'] == 0 and web_receipt['sourceUnchanged']
    assert web_receipt['buildID'] == (ROOT / 'apps/meetings/.next/BUILD_ID').read_text().strip()
    web_sources = json.loads((Path(web_receipt['log']).parent / 'source-receipt.json').read_text())
    web_inputs = {name:digest for name,digest in web_sources.items()
        if name.startswith(('Meetings/apps/', 'Meetings/packages/'))
        or (len(Path(name).parts) == 2 and Path(name).suffix in {'.json', '.yaml', '.yml', '.mjs'})}
    assert len(web_inputs) > 20
    for name, digest in web_inputs.items():
        assert hashlib.sha256((ROOT.parent / name).read_bytes()).hexdigest() == digest, 'Web input differs from the built receipt'
    subprocess.run([NODE, 'scripts/verify-upstream.mjs'], cwd=ROOT, check=True, capture_output=True)
    for port in [4317, 4318, 18496, 18497, 18498]:
        port_free(port)
    port_free(18499, socket.SOCK_DGRAM)
    run = WORK / 'native-web/runs' / str(int(time.time() * 1000))
    run.mkdir(mode=0o700, parents=True)
    certificate_config = run / 'fixture-certificate.cnf'
    certificate_config.write_text('[req]\ndistinguished_name=dn\nx509_extensions=extensions\nprompt=no\n'
        '[dn]\nCN=localhost\n[extensions]\nsubjectAltName=DNS:localhost,IP:127.0.0.1\n'
        'basicConstraints=CA:FALSE\nkeyUsage=digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\n')
    subprocess.run(['openssl','req','-x509','-newkey','rsa:2048','-nodes','-days','1',
        '-config',str(certificate_config),'-keyout',str(run/'tls-key.pem'),'-out',str(run/'tls-cert.pem')],
        check=True, capture_output=True, timeout=15)
    key, secret = 'fixture_' + secrets.token_hex(12), secrets.token_urlsafe(36)
    (run / 'livekit.yaml').write_text(
        'port: 18497\nbind_addresses:\n  - 127.0.0.1\nrtc:\n  tcp_port: 18498\n'
        '  udp_port: 18499\n  use_external_ip: false\n  node_ip: 127.0.0.1\n'
        '  enable_loopback_candidate: true\nkeys:\n  ' + key + ': ' + secret + '\nlogging:\n  level: error\n')
    (run / 'broker.json').write_text(json.dumps({'mode':'private-staging', 'key':key, 'secret':secret,
        'url':'wss://localhost:18496', 'adminURL':'http://127.0.0.1:18497', 'allowLocalhost':True,
        'origins':['http://127.0.0.1:4317'], 'pathPrefix':'', 'maxFileBytes':20971520,
        'maxRoomBytes':104857600, 'roomTTL':3600}))
    env = os.environ.copy()
    env.update({'ITC_NATIVE_WEB_RUN_DIRECTORY':str(run),
        'ITC_NATIVE_WEB_PYTHON':sys.executable,
        'PLAYWRIGHT_BROWSERS_PATH':str(WORK / 'native-web/browsers'),
        'MEETINGS_BROKER_ORIGIN':'http://127.0.0.1:4318',
        'MEETINGS_WEB_ORIGIN':'http://127.0.0.1:4317', 'MEETINGS_DEPLOYMENT':'staging'})
    processes, logs = [], []
    report = {'scope':'Finite localhost Swift SDK and actual browser application', 'startedAtUnix':time.time(),
        'physicalDevice':False, 'fullOtzariaApp':False, 'publicInternet':False, 'productionChanged':False,
        'pythonVersion':sys.version.split()[0],
        'tlsScope':'Self-signed loopback browser fixture; native SDK uses the same SFU through loopback ws; public TLS is not accepted here',
        'serverVersion':version, 'serverSHA256':SERVER_SHA,
        'nativeCompileCommit':compiled_receipt['commit'],
        'nativeSourceReceiptSHA256':hashlib.sha256(native_receipt_path.read_bytes()).hexdigest(),
        'nativeCompileLogSHA256':compiled_receipt['logSHA256'],
        'webCompileCommit':web_receipt['commit'], 'verifiedWebInputCount':len(web_inputs),
        'webBuildID':(ROOT / 'apps/meetings/.next/BUILD_ID').read_text().strip(),
        'candidateCommit':subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT,text=True).strip(),
        'status':'RUNNING', 'resourceSamples':[], 'cleanup':{}, 'runDirectory':run.name}
    def spawn(name, argv, cwd=ROOT):
        log = (run / (name + '.private.log')).open('w')
        logs.append(log)
        process = subprocess.Popen(argv, cwd=cwd, env=env, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
        processes.append((name, process))
        (run / 'processes.private.json').write_text(json.dumps([{'name':n,'pid':p.pid} for n,p in processes]))
        return process
    def stop(process):
        if process.poll() is None:
            os.killpg(process.pid, signal.SIGTERM)
            try:
                process.wait(timeout=6)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL)
                process.wait(timeout=3)
    previous_term = signal.getsignal(signal.SIGTERM)
    def interrupted(_signum, _frame):
        signal.signal(signal.SIGTERM, signal.SIG_IGN)
        raise RuntimeError('Finite acceptance runner interrupted')
    signal.signal(signal.SIGTERM, interrupted)
    try:
        sfu = spawn('livekit', [str(SERVER),'--config',str(run/'livekit.yaml')])
        readiness(18497, sfu)
        tls = spawn('tls', [sys.executable,'tests/e2e/tls-proxy.py',str(run/'tls-cert.pem'),str(run/'tls-key.pem')])
        readiness(18496, tls)
        broker = spawn('broker', [sys.executable,'server/broker.py','--db',str(run/'state.sqlite3'),
            'serve','--config',str(run/'broker.json'),'--storage',str(run/'content'),'--port','4318'])
        readiness(4318, broker)
        web = spawn('web', [NODE,'node_modules/next/dist/bin/next','start','apps/meetings','--hostname','127.0.0.1','--port','4317'])
        readiness(4317, web)
        with urllib.request.urlopen('http://127.0.0.1:4317/',timeout=5) as response:
            assert response.status == 200
        browser = spawn('browser', [NODE,'tests/native-web/browser.mjs'])
        deadline = time.monotonic() + 50
        while not (run/'native-config.json').exists():
            if browser.poll() is not None or time.monotonic() > deadline:
                raise RuntimeError('Browser did not prepare its authorized native participant')
            time.sleep(.15)
        native = spawn('native', ['/usr/bin/swift','test','--package-path',str(NATIVE),
            '--scratch-path',str(SCRATCH),'--cache-path',str(CACHE),'--skip-build',
            '--filter','NativeWebInteropTests/testActualBrowserAndNativeSDKStudyChatAndShutdown'])
        deadline = time.monotonic() + 220
        while browser.poll() is None or native.poll() is None:
            if time.monotonic() > deadline:
                raise RuntimeError('Native/browser integration deadline')
            if browser.poll() not in (None,0) or native.poll() not in (None,0):
                raise RuntimeError('A native/browser acceptance participant failed')
            sample = subprocess.run(['ps','-p',str(sfu.pid),'-o','%cpu=,rss='],capture_output=True,text=True,timeout=2).stdout.split()
            if len(sample) == 2:
                report['resourceSamples'].append({'atUnix':time.time(),'sfuCPUPercent':float(sample[0]),'sfuRSSKiB':int(sample[1])})
            time.sleep(.4)
        report['browserExit'] = browser.returncode; report['nativeExit'] = native.returncode
        native_text = (run/'native.private.log').read_text(errors='replace')
        assert re.search(r'Executed 1 test, with 0 failures', native_text), 'Native target must execute once and pass'
        assert not re.search(r'\b1 test skipped\b|\b1 test,.*1 test skipped', native_text)
        browser_result = json.loads((run/'browser-result.json').read_text())
        assert browser_result['status'] == 'PASS' and len(browser_result['steps']) == 7
        assert browser_result['errors'] == [] and all(step['status'] == 'PASS' for step in browser_result['steps'])
        assert (run/'native-complete.json').exists()
        report['status'] = 'PASS'
    except Exception as error:
        report['status'] = 'FAIL'; report['failure'] = str(error)[:1200]
    finally:
        for name, process in reversed(processes):
            try: stop(process)
            except Exception as error: report['cleanup'][name] = type(error).__name__
        for log in logs: log.close()
        report['cleanup']['allOwnedProcessesExited'] = all(p.poll() is not None for _,p in processes)
        released = {}
        for port, kind in [(4317,socket.SOCK_STREAM),(4318,socket.SOCK_STREAM),(18496,socket.SOCK_STREAM),(18497,socket.SOCK_STREAM),
                           (18498,socket.SOCK_STREAM),(18499,socket.SOCK_DGRAM)]:
            try: port_free(port,kind); released[str(port)] = True
            except OSError: released[str(port)] = False
        report['cleanup']['portsReleased'] = released
        report['finishedAtUnix'] = time.time()
        if not report['cleanup']['allOwnedProcessesExited'] or not all(released.values()): report['status'] = 'FAIL'
        (run/'runner-result.json').write_text(json.dumps(report,indent=2))
        known_private_values = []
        config_file = run / 'native-config.json'
        if config_file.exists():
            config = json.loads(config_file.read_text())
            known_private_values = [config[key] for key in ['sessionToken', 'mediaToken'] if isinstance(config.get(key), str)]
        for name in ['native','browser']:
            source = run/(name+'.private.log')
            if source.exists():
                text = source.read_text(errors='replace')
                for private_value in sorted(known_private_values, key=len, reverse=True):
                    text = text.replace(private_value, '[redacted token]')
                text = re.sub(r'eyJ[A-Za-z0-9_.-]{30,}', '[redacted token]', text)
                text = re.sub(r'(Bearer\s+)[^\s"\'<>]+', r'\1[redacted]', text, flags=re.I)
                (run/(name+'.log')).write_text(text)
        signal.signal(signal.SIGTERM, previous_term)
        print(json.dumps({'status':report['status'],'runDirectory':str(run),'failure':report.get('failure'),
            'cleanup':report['cleanup'],'publicInternet':False,'fullOtzariaApp':False}))
    return 0 if report['status'] == 'PASS' else 1

if __name__ == '__main__':
    raise SystemExit(main())
