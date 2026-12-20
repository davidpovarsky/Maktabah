"""Launch only inside an isolated, empty, loopback-only namespace as a non-root user."""
import os,socket,subprocess,time,signal,sys,shlex,fcntl
from pathlib import Path
cwd=Path.cwd()
if not (cwd/'rights7/www/pnm/index.html').is_file():raise SystemExit('Missing PNM dist')
if not (cwd.parent/'meet-pnm-build7-dec20/Meetings/apps/meetings/.next/prerender-manifest.json').exists():raise SystemExit('Missing Next manifest')
if os.getuid()==0 or socket.if_nameindex()!=[(1,'lo')] or cwd.name!='meet-pnm-private-dec20':
 raise SystemExit('Use a dedicated loopback-only network namespace without root')
lock=open('.pnm-run.lock','a')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
if Path('pid').exists() and (Path('/proc')/Path('pid').read_text().strip()).exists():
 raise SystemExit('Check the previous runner before relaunch')
if cwd.stat().st_mode & 0o077: raise SystemExit('Private directory required')
os.umask(0o077)
os.environ.update(PATH=f"{cwd}:{cwd}/deps/usr/bin:{cwd}/deps/usr/lib/libreoffice/program:"+os.environ['PATH'],LD_LIBRARY_PATH=f"{cwd}:{cwd}/deps/usr/lib/x86_64-linux-gnu",SSL_CERT_FILE=str(cwd/'cert.pem'),MEETINGS_WEB_ORIGIN='https://localhost:18496',NEXT_TELEMETRY_DISABLED='1')
Path('pid').write_text(str(os.getpid()))
run=cwd/('run-'+str(os.getpid()))
run.mkdir(mode=0o700)
run.chmod(0o700)
procs=[]
def spawn(name,cmd,where=cwd):
 with (run/(name+'.log')).open('xb') as out:
  procs.append(subprocess.Popen(shlex.split(cmd),cwd=where,stdout=out,stderr=subprocess.STDOUT))
signal.signal(signal.SIGTERM,lambda *_: sys.exit(0))
try:
 spawn('db',f'deps/usr/sbin/mariadbd --no-defaults --basedir={cwd}/deps/usr --datadir={cwd}/db --socket={run}/mysql.sock --pid-file={run}/db.pid --bind-address=127.0.0.1 --innodb-buffer-pool-size=32M')
 spawn('redis','redis-server --bind 127.0.0.1')
 spawn('nats','nats-server -c nats.conf')
 spawn('lk','/opt/itorah-communication-staging/livekit-server --config lk.yaml')
 time.sleep(4)
 spawn('pnm','plugnmeet-server -config config.yaml')
 spawn('broker','python3 rights7/serve.py')
 spawn('upload',f'node rights7/pnm-upload-policy.cjs {cwd.parent}/meet-b-20261220/rights')
 conf=Path('rights7/nginx.conf').read_text().replace(str(cwd/'rtc.sock'),str(run/'rtc.sock')).replace(str(cwd/'state.sock'),str(run/'state.sock')).replace('127.0.0.1:4319','127.0.0.1:4317')
 Path('nginx-relaunch.conf').write_text(conf)
 spawn('nginx',f'deps/usr/sbin/nginx -p {cwd} -c nginx-relaunch.conf')
 spawn('ice',f'python3 {cwd}/ice.py',run)
 spawn('next','node_modules/.bin/next start apps/meetings --hostname 127.0.0.1 --port 4317',cwd.parent/'meet-pnm-build7-dec20/Meetings')
 time.sleep(10)
 for path in [*cwd.glob('ticket-*'),run/'ice.sock',run/'rtc.sock',run/'state.sock']:path.chmod(0o600)
 for path in ('/','/pnm/','/study'):
  subprocess.run(['curl','-fsS','--cacert','cert.pem','https://localhost:18496'+path],stdout=subprocess.DEVNULL,check=True)
 for route in ('uploadedFileMerge','uploadBase64EncodedData'):
  code=subprocess.check_output(['curl','--cacert','cert.pem','-sS','-o','/dev/null','-w','%{http_code}','-X','POST','-H','Authorization: invalid-fixture','-d','','https://localhost:18496/pnm/api/'+route]).decode()
  if code!='403':raise RuntimeError(f'gate {route} status {code}')
 print('READY',run.name,flush=True)
 for i in range(1200):
  if any(p.poll() is not None for p in procs):raise RuntimeError('check component logs')
  time.sleep(2)
finally:
 for child in reversed(procs):
  if child.poll() is None:child.terminate()
 for child in procs:child.wait(timeout=12)
