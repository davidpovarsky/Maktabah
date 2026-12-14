import os, sys, json, time, subprocess, pathlib, hashlib, signal, datetime
root = pathlib.Path(sys.argv[1]).resolve()
assert root.name == 'zayit-noam-v5-macos-6f82546a-7f1757a3-build01'
admission = json.loads((root / 'ADMISSION.json').read_text())
result = {'scope': 'Original Gradle command and finite identity-bound private daemon settlement', 'started_utc': datetime.datetime.now(datetime.timezone.utc).isoformat()}
known_owned = {}
phase_groups = set()
owned_groups = []
controller_group = os.getpgrp()
active = None
def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def process_rows():
    observer = subprocess.Popen(["/bin/ps", "-axo", "pid=,ppid=,pgid=,rss=,lstart=,comm="], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    try:
        text, stderr = observer.communicate(timeout=2)
    except BaseException:
        # Only this Popen probe is ours. A timed-out observation is not evidence
        # that children are absent, and must not leave a probe running behind us.
        try: observer.kill()
        except ProcessLookupError: pass
        try: observer.communicate(timeout=1)
        except subprocess.TimeoutExpired as exc:
            raise RuntimeError("owned_ps_probe_could_not_be_reaped:"+str(observer.pid)) from exc
        raise
    if observer.returncode != 0:
        raise RuntimeError("owned_ps_probe_failed:"+json.dumps({"pid":observer.pid,"returncode":observer.returncode,"stderr":stderr[:500]}))
    rows=[];seen=set()
    for line in text.splitlines():
        if not line.strip(): continue
        fields=line.strip().split(None,9)
        if len(fields)!=10: raise RuntimeError("ps_snapshot_malformed_field_count")
        try: pid,ppid,pgid,rss=map(int,fields[:4])
        except ValueError as exc: raise RuntimeError("ps_snapshot_malformed_numeric_field") from exc
        if min(pid,ppid,pgid,rss)<0 or pid in seen: raise RuntimeError("ps_snapshot_invalid_or_duplicate_identity")
        seen.add(pid)
        rows.append({"pid":pid,"ppid":ppid,"pgid":pgid,"rss":rss*1024,"started":" ".join(fields[4:9]),"comm":fields[9],"observer":pid==observer.pid})
    if os.getpid() not in seen: raise RuntimeError("ps_snapshot_missing_controller")
    return rows

def owned_rows(rows, phase_pid=None):
    # The controller itself plus all current transitive descendants, including
    # Swift frontends that create a separate process group. Remember observed
    # PID/start pairs and safely owned groups through short reparenting gaps.
    ids={os.getpid()}
    for row in rows:
        if known_owned.get(row["pid"])==row["started"]:
            ids.add(row["pid"])
        elif row["pid"]==phase_pid and row["ppid"]==os.getpid():
            ids.add(row["pid"])
    # A remembered group ID alone cannot authenticate a later reused PID/PG.
    active_groups={row["pgid"] for row in rows if row["pid"] in ids and row["pgid"] in phase_groups}
    changed=True
    while changed:
        changed=False
        for row in rows:
            if (row["ppid"] in ids or row["pgid"] in active_groups) and row["pid"] not in ids:
                ids.add(row["pid"]);changed=True
            if row["pid"] in ids and row["pgid"]>1 and row["pgid"]!=controller_group:
                if row["pgid"] in ids and row["pgid"] not in active_groups:
                    active_groups.add(row["pgid"]);changed=True
    selected=[row for row in rows if row["pid"] in ids]
    for row in selected:
        if row["pid"]!=os.getpid() and not row["observer"]: known_owned[row["pid"]]=row["started"]
    # Never adopt a shared controller/Sentinel or unowned group.
    for row in selected:
        if row["pid"]!=os.getpid() and row["pgid"]>1 and row["pgid"]!=controller_group:
            if row["pgid"] in ids or row["pgid"] in phase_groups:
                phase_groups.add(row["pgid"])
                if row["pgid"] not in owned_groups: owned_groups.append(row["pgid"])
    return selected

def assert_no_ambiguous_phase_groups(rows):
    # A recorded group can outlive its last observed PID/birth anchor. Do not
    # silently advance, adopt its remaining members, or signal a reused group.
    # Keep the attempt open for independent closure and explicit owner review.
    authenticated={row['pid'] for row in owned_rows(rows)}
    ambiguous=[row for row in rows if row['pgid'] in phase_groups and row['pid'] not in authenticated]
    if ambiguous:
        result.setdefault('ownership_ambiguous_phase_groups',[]).append({'utc':now(),'members':ambiguous})
        raise RuntimeError('ownership_ambiguous_recorded_phase_group; no adoption or signal by PG alone')

def stop_owned(proc):
    if proc is None: return
    def live_groups():
        current=owned_rows(process_rows(),proc.pid)
        return {row["pgid"] for row in current if row["pid"]!=os.getpid() and not row["observer"] and row["pgid"] in phase_groups and row["pgid"]!=controller_group and row["pgid"]>1}
    # At most two identity-bound process snapshots, one1s TERM grace and one2s
    # reap. The separate15s reserve is within, not after, the whole240s budget.
    try: groups=live_groups()
    except BaseException as exc:
        # A failed snapshot cannot authenticate reparented descendants. We can
        # still stop our unreaped direct child and its own new-session group.
        if proc.poll() is None:
            try:
                if os.getpgid(proc.pid)==proc.pid:os.killpg(proc.pid,signal.SIGKILL)
                else:proc.kill()
            except ProcessLookupError:pass
        proc.wait(timeout=2)
        raise RuntimeError("owned_cleanup_process_snapshot_failed; descendant closure unknown") from exc
    for group in groups:
        try: os.killpg(group,signal.SIGTERM)
        except ProcessLookupError: pass
    try: proc.wait(timeout=1)
    except subprocess.TimeoutExpired: pass
    for group in live_groups():
        try: os.killpg(group,signal.SIGKILL)
        except ProcessLookupError: pass
    proc.wait(timeout=2)
from NpmProvenance import NpmProvenance
npm_provenance = NpmProvenance(root)
setup = pathlib.Path('/Users/m1/builds/zayit-noam-v5-macos-6f82546a-7f1757a3-toolchains01')
assert hashlib.sha256((setup/'RESULT.json').read_bytes()).hexdigest() == '958a31e94dd1ac156f2cc9d1886156221a09f626b38600fcdc6638314590c7cb'
assert hashlib.sha256((setup/'INDEPENDENT-CLOSURE.json').read_bytes()).hexdigest() == '13da3feb5032f1394f7457979c78f8498a7a153c9573d534ad3f435d1604b6cc'
tools=json.loads((setup/'RESULT.json').read_text())['toolchains']
homes={k:pathlib.Path(v['tool_home']) for k,v in tools.items()}
assert os.getuid()==501 and os.getgid()==20
# The OS HOME is retained. All Java user state, Maven, Gradle and temporary
# paths are explicitly private; credentials and external upload settings are
# not inherited into this single child environment.
assert os.environ.get('HOME') == '/Users/m1'
env = {k:os.environ[k] for k in ['HOME','USER','LOGNAME'] if k in os.environ}
env.update({
 'PATH':':'.join(str(homes[k]/'bin') for k in ['nik','node','jbr'])+':/usr/bin:/bin:/usr/sbin:/sbin',
 'LANG':'en_US.UTF-8','LC_ALL':'en_US.UTF-8','CI':'true',
 'DEVELOPER_DIR':'/Applications/Xcode.app/Contents/Developer',
 'JAVA_HOME':str(homes['nik']),'GRAALVM_HOME':str(homes['nik']),
 'GRADLE_USER_HOME':str(root/'gradle-home'),
 'JAVA_TOOL_OPTIONS':'-XX:-UsePerfData -Duser.home='+str(root/'user-home')+' -Djava.io.tmpdir='+str(root/'tmp')+' -Dmaven.repo.local='+str(root/'maven-local')+' -Dkotlin.daemon.options=runFilesPath='+str(root/'kotlin-daemon'),
 'TMPDIR':str(root/'tmp'),'CLANG_MODULE_CACHE_PATH':str(root/'cache'),
 'NATIVE_IMAGE_OPTIONS':'-J-Xmx10g','NUCLEUS_PUBLISH_MODE':'never',
 'ZAYIT_BUILD_ROOT':str(root),
 'GIT_TERMINAL_PROMPT':'0','GIT_CONFIG_GLOBAL':str(root/'gitconfig'),
 'NPM_CONFIG_CACHE':str(root/'npm-cache'),'NPM_CONFIG_PREFIX':str(root/'npm-prefix'),
 'NPM_CONFIG_USERCONFIG':str(root/'npm-userconfig'),'NPM_CONFIG_GLOBALCONFIG':str(root/'npm-globalconfig'),
 'ELECTRON_BUILDER_CACHE':str(root/'electron-builder-cache'),
 'XDG_CACHE_HOME':str(root/'xdg-cache'),'XDG_CONFIG_HOME':str(root/'xdg-config'),
 'CSC_IDENTITY_AUTO_DISCOVERY':'false',
})
command=[str(root/'source/gradlew'),':SeforimApp:packageGraalvmDmg','--no-daemon','--info','--init-script',str(root/'private-build.init.gradle'),'-Pcompose.desktop.mac.sign=false','-Pcompose.electronBuilder.publishMode=never']
result['command']=command
result['effective_environment']={k:v for k,v in env.items() if k not in ['HOME','USER','LOGNAME']}
result['credentials_in_child']={k:k in env for k in ['SENTRY_AUTH_TOKEN','GH_TOKEN','GITHUB_TOKEN','CSC_LINK','CSC_KEY_PASSWORD','APPLE_ID','APPLE_APP_SPECIFIC_PASSWORD','APPLE_API_KEY','APPLE_API_ISSUER']}
result['os_home_unchanged']=env.get('HOME')==os.environ.get('HOME')
(root/'EFFECTIVE-ENVIRONMENT.json').write_text(json.dumps(result,indent=2)+'\n')
try:
 active=subprocess.Popen(command,cwd=root/'source',env=env,start_new_session=True)
 phase_groups.add(active.pid);owned_groups.append(active.pid)
 result['pid']=active.pid;result['pgid']=active.pid
 while active.poll() is None:
  rows=process_rows();owned_rows(rows,active.pid);assert_no_ambiguous_phase_groups(rows)
  if time.time()>admission['deadline_epoch']-45:
   raise RuntimeError('driver_deadline_before_original_terminal_reserve')
  npm_provenance.sample()
  time.sleep(0.1)
 npm_provenance.sample(force=True)
 result['original_gradle_returncode']=active.returncode
 # Single-use Gradle and Kotlin daemons remain our private descendants, never
 # another build's processes. Keep the phase parent alive while authenticating
 # and terminating only such leftovers with the original cleanup function.
 remaining=[r for r in owned_rows(process_rows(),active.pid) if r['pid']!=os.getpid() and not r['observer']]
 result['post_gradle_owned_descendants']=remaining
 if remaining:
  stop_owned(active)
 for index in [1,2]:
  rows=process_rows();assert_no_ambiguous_phase_groups(rows)
  remaining=[r for r in owned_rows(rows,active.pid) if r['pid']!=os.getpid() and not r['observer']]
  result['closure_observation_'+str(index)]={'utc':now(),'remaining':remaining}
  if remaining:raise RuntimeError('private_daemon_lifecycle_not_closed')
 active=None
 result['status']='ORIGINAL_COMMAND_CLOSED' if result['original_gradle_returncode']==0 else 'ORIGINAL_COMMAND_FAILED_CLOSED'
except BaseException as exc:
 result['status']='DRIVER_REFUSED_OR_ABORTED';result['error']=str(exc)
finally:
 if active is not None:
  try:stop_owned(active)
  except BaseException as exc:result['cleanup_error']=str(exc)
 result['known_owned_pid_start']=known_owned;result['owned_phase_groups']=owned_groups
 result['completed_utc']=now()
 try:result['npm_provenance_records']=len(npm_provenance.finish()['records'])
 except BaseException as exc:result['npm_provenance_error']=str(exc);result['status']='DRIVER_REFUSED_OR_ABORTED'
 (root/'GRADLE-LIFECYCLE.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps({'driver_status':result['status'],'original_gradle_returncode':result.get('original_gradle_returncode'),'receipt':str(root/'GRADLE-LIFECYCLE.json')}),flush=True)
sys.exit(0 if result['status']=='ORIGINAL_COMMAND_CLOSED' else 1)
