"""Explicit finite test stack. Starts no scheduled tasks and touches no production services.
HTTP/signaling uses loopback; actual RTC private/wildcard bindings are recorded separately.
Generated credentials remain in ignored mode-0700 storage. This fixture does not prove network isolation.
Run stop when the active test phase ends. No tokens or owner tickets are printed.
"""
import argparse, hashlib, json, os, pathlib, secrets, signal, socket, subprocess, sys, time
ROOT=pathlib.Path(__file__).resolve().parents[2]
STATE=ROOT/'.runtime/acceptance'
os.umask(0o077)
def alive(pid,start):
    try:
        parts = pathlib.Path('/proc',str(pid),'stat').read_text().rsplit(')',1)[1].split()
        return parts[19]==start and parts[0]!='Z'
    except (FileNotFoundError,ProcessLookupError):
        return False
def stop():
    f=STATE/'processes.json'
    if not f.exists():
        print(json.dumps({'stopped':False,'reason':'no owned stack'}));return
    jobs=json.loads(f.read_text())
    for job in reversed(jobs):
        if alive(job['pid'],job['start']):
            os.killpg(job['pid'],signal.SIGTERM)
    deadline=time.monotonic()+8
    while any(alive(j['pid'],j['start']) for j in jobs) and time.monotonic()<deadline:
        time.sleep(.1)
    remaining=[j['name'] for j in jobs if alive(j['pid'],j['start'])]
    print(json.dumps({'stopped':not remaining,'remaining':remaining,'pidCount':len(jobs)}))
    if remaining:raise SystemExit(1)
    f.rename(STATE/'closed-processes.json')
def start():
    STATE.mkdir(parents=True,exist_ok=True)
    if (STATE/'processes.json').exists():raise SystemExit('Owned stack receipt exists; inspect or stop before restart')
    for port in [18496,18497,18498,18499,4318]:
        with socket.socket(socket.AF_INET,socket.SOCK_STREAM) as probe:
            probe.bind(('127.0.0.1',port))
    key='test_'+secrets.token_hex(12);secret=secrets.token_urlsafe(36)
    config={'mode':'private-staging','key':key,'secret':secret,
      'url':'wss://localhost:18496','adminURL':'http://127.0.0.1:18497','allowLocalhost':True,
      'origins':['http://127.0.0.1:4317','http://localhost:4317'],'pathPrefix':'',
      'maxFileBytes':20971520,'maxRoomBytes':104857600,'roomTTL':86400}
    (STATE/'broker.json').write_text(json.dumps(config))
    yaml='port: 18497\nbind_addresses:\n  - 127.0.0.1\nrtc:\n  tcp_port: 18498\n  udp_port: 18499\n  use_external_ip: false\n  node_ip: 127.0.0.1\n  enable_loopback_candidate: true\nkeys:\n  '+key+': '+secret+'\nlogging:\n  level: error\n'
    (STATE/'livekit.yaml').write_text(yaml)
    if not (STATE/'tls-key.pem').exists():
        r=subprocess.run(['openssl','req','-x509','-newkey','ec','-pkeyopt','ec_paramgen_curve:P-256',
            '-nodes','-keyout',str(STATE/'tls-key.pem'),'-out',str(STATE/'tls-cert.pem'),'-days','1',
            '-subj','/CN=localhost','-addext','subjectAltName=DNS:localhost,IP:127.0.0.1'],
            stdout=subprocess.DEVNULL,stderr=subprocess.PIPE,timeout=15)
        if r.returncode:raise SystemExit('Local TLS test certificate generation failed')
    commands=[
      ('livekit',[str(ROOT/'.runtime/bin/livekit-1.14.0/livekit-server'),'--config',str(STATE/'livekit.yaml')]),
      ('tls',[sys.executable,str(ROOT/'tests/e2e/tls-proxy.py'),str(STATE/'tls-cert.pem'),str(STATE/'tls-key.pem')]),
      ('broker',[sys.executable,str(ROOT/'server/broker.py'),'--db',str(STATE/'meetings.sqlite3'),
                 'serve','--config',str(STATE/'broker.json'),'--storage',str(STATE/'content'),'--port','4318'])]
    jobs=[]
    try:
        for name,cmd in commands:
            with (STATE/(name+'.log')).open('w') as log:
                proc=subprocess.Popen(cmd,cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
            time.sleep(.1)
            if proc.poll() is not None:
                raise RuntimeError(name+' failed to start; inspect the scoped log')
            jobs.append({'name':name,'pid':proc.pid,'start':pathlib.Path('/proc',str(proc.pid),'stat').read_text().rsplit(')',1)[1].split()[19]})
            (STATE/'processes.json').write_text(json.dumps(jobs,indent=2))
        deadline=time.monotonic()+8
        pending={18496,18497,4318}
        while pending and time.monotonic()<deadline:
            for port in list(pending):
                try:
                    with socket.create_connection(('127.0.0.1',port),timeout=.2):pending.remove(port)
                except OSError:pass
            time.sleep(.1)
        if pending:raise RuntimeError('Test endpoints failed readiness: '+str(sorted(pending)))
        print(json.dumps({'started':True,'services':[j['name'] for j in jobs],
             'broker':'http://127.0.0.1:4318','signaling':'wss://localhost:18496',
             'testCertificateOnly':True,'productionChanged':False,'pidCount':len(jobs)}))
    except BaseException:
        stop();raise
def restart_broker():
    f=STATE/'processes.json'
    jobs=json.loads(f.read_text())
    targets=[j for j in jobs if j['name']=='broker']
    if len(targets)!=1 or not all(alive(j['pid'],j['start']) for j in jobs):
        raise SystemExit('Expected all three owned test processes alive')
    old=targets[0]
    os.killpg(old['pid'],signal.SIGTERM)
    deadline=time.monotonic()+8
    while alive(old['pid'],old['start']) and time.monotonic()<deadline:time.sleep(.1)
    if alive(old['pid'],old['start']):raise SystemExit('Owned broker did not stop')
    cmd=[sys.executable,str(ROOT/'server/broker.py'),'--db',str(STATE/'meetings.sqlite3'),
         'serve','--config',str(STATE/'broker.json'),'--storage',str(STATE/'content'),'--port','4318']
    with (STATE/'broker.log').open('a') as log:
        proc=subprocess.Popen(cmd,cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
    time.sleep(.2)
    if proc.poll() is not None:raise SystemExit('Replacement broker failed; inspect owned log')
    new={'name':'broker','pid':proc.pid,'start':pathlib.Path('/proc',str(proc.pid),'stat').read_text().rsplit(')',1)[1].split()[19]}
    jobs=[new if j['name']=='broker' else j for j in jobs]
    f.write_text(json.dumps(jobs,indent=2))
    deadline=time.monotonic()+8
    while True:
        try:
            with socket.create_connection(('127.0.0.1',4318),timeout=.3):break
        except OSError:
            if time.monotonic()>=deadline:raise SystemExit('Replacement broker failed readiness')
            time.sleep(.1)
    print(json.dumps({'brokerRestarted':True,'otherOwnedProcessesUnchanged':True,'productionChanged':False}))
def stop_web():
    f=STATE/'processes.json'
    jobs=json.loads(f.read_text())
    owned=[j for j in jobs if j['name']=='web']
    if len(owned)!=1:raise SystemExit('Expected exactly one owned frontend receipt')
    old=owned[0]
    if alive(old['pid'],old['start']):os.killpg(old['pid'],signal.SIGTERM)
    deadline=time.monotonic()+8
    while alive(old['pid'],old['start']) and time.monotonic()<deadline:time.sleep(.1)
    if alive(old['pid'],old['start']):raise SystemExit('Owned frontend did not stop')
    (STATE/('web-stopped-'+str(int(time.time()))+'.json')).write_text(json.dumps(old))
    f.write_text(json.dumps([j for j in jobs if j['name']!='web'],indent=2))
    print(json.dumps({'frontendStopped':True,'otherOwnedProcessesUnchanged':True,'productionChanged':False}))
def start_web():
    f=STATE/'processes.json'
    jobs=json.loads(f.read_text())
    if any(j['name']=='web' for j in jobs):raise SystemExit('Owned frontend receipt already exists')
    with socket.socket() as probe:probe.bind(('127.0.0.1',4317))
    env=os.environ.copy();env['MEETINGS_WEB_ORIGIN']='http://127.0.0.1:4317'
    with (STATE/'web.log').open('a') as log:
        proc=subprocess.Popen(['/usr/local/bin/node','node_modules/next/dist/bin/next','start','apps/meetings','--hostname','127.0.0.1','--port','4317'],cwd=ROOT,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
    time.sleep(.1)
    jobs.append({'name':'web','pid':proc.pid,'start':pathlib.Path('/proc',str(proc.pid),'stat').read_text().rsplit(')',1)[1].split()[19]})
    f.write_text(json.dumps(jobs,indent=2))
    import urllib.request
    deadline=time.monotonic()+10
    while True:
        try:
            response=urllib.request.urlopen('http://127.0.0.1:4317/',timeout=1)
            if response.status==200:break
        except OSError:
            if time.monotonic()>deadline:raise SystemExit('Owned frontend readiness deadline')
            time.sleep(.1)
    print(json.dumps({'frontendReady':True,'httpStatus':200,'productionChanged':False}))
def owner():
    if not (STATE/'processes.json').exists():raise SystemExit('Start the isolated stack first')
    dest=STATE/('owner-'+secrets.token_hex(6)+'.json')
    proc=subprocess.run([sys.executable,str(ROOT/'server/broker.py'),'--db',str(STATE/'meetings.sqlite3'),
                         'issue-owner','--output',str(dest)],capture_output=True,text=True,timeout=5)
    if proc.returncode:raise SystemExit('Owner ticket creation failed; no credential printed')
    print(json.dumps({'path':str(dest),'permissions':oct(dest.stat().st_mode & 0o777)}))
def status():
    f=STATE/'processes.json'
    jobs=json.loads(f.read_text()) if f.exists() else []
    print(json.dumps({'ownedProcesses':[{'name':j['name'],'running':alive(j['pid'],j['start'])} for j in jobs]}))
parser=argparse.ArgumentParser();parser.add_argument('action',choices=['start','stop','status','issue-owner','restart-broker','start-web','stop-web'])
args=parser.parse_args();{'start':start,'stop':stop,'status':status,'issue-owner':owner,'restart-broker':restart_broker,'start-web':start_web,'stop-web':stop_web}[args.action]()
