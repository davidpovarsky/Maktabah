
import sys,os,json,subprocess,time,fcntl,types,hashlib
from pathlib import Path
sys.dont_write_bytecode=True
os.environ['DEVELOPER_DIR']='/Applications/Xcode.app/Contents/Developer'
base=Path('/Users/m1/builds/otz-integration-preferred-first-draft-82e3b3e5')
source=base/'source'
phase=base/'baseline01-supervisor'
assert not phase.exists()
phase.mkdir()
sys.path.insert(0,'/Users/m1/.local/share/mac-storage')
import mac_storage as m
m.init()
plan=m.plan(types.SimpleNamespace(workspace=str(base),project='Maktabah / Otzaria',profile='preferred-first-draft-baseline01-82e3b3e5',dependency_file=[]))
lock=open(m.STATE/'locks'/plan['workspace_lock_key'],'a')
fcntl.flock(lock.fileno(),fcntl.LOCK_EX|fcntl.LOCK_NB)
own=512*1024**2
peers=[x for x in m.leases() if x.get('workspace')!=str(base)]
free=m.free();required=sum(x.get('estimate_incremental_bytes',0) for x in peers)+own+4*1024**3
admission={'plan':plan,'free_bytes':free,'required_bytes':required,'own_bytes':own,'peers':peers,'time':m.utc()}
(phase/'ADMISSION.json').write_text(json.dumps(admission,indent=2)+'\n')
assert free>=required,('insufficient original storage',free,required)
lease={**plan,'state':'running','pid':os.getpid(),'started':m.utc(),'estimate_incremental_bytes':own,'before_bytes':free,'command_kind':'focused-swift-regression'}
leasepath=m.STATE/'leases'/(plan['job_key']+'.json')
m.atomic(leasepath,lease);m.log({'event':'preferred-first-draft-baseline01-started','lease':lease})
rc=1
try:
    fixture=source/'Tests/HQ/unified-editors/PreferredOriginalEditorOpeningControls.swift'
    text=fixture.read_text()
    assert text.count('    var lastTaskIdentity: AutomaticOpen?')==1
    text=text.replace('    var lastTaskIdentity: AutomaticOpen?','    private var lastTaskIdentity: AutomaticOpen?')
    fixture.write_text(text)
    product=source/'Source/ChavrusaText/Annotations/UnifiedEditors/AnnotationEditorChoiceUI.swift'
    assert hashlib.sha256(product.read_bytes()).hexdigest()=='1836352b5398ff385f7add606af539e652963e0254cc1ad627f5269ebfc113e9'
    argv=['/opt/homebrew/opt/python@3.12/libexec/bin/python3','-B',str(source/'Tests/HQ/unified-editors/preferred_original_editor_opening_controls.py'),'--source',str(source),'--output',str(base/'raw/baseline01')]
    (phase/'command.json').write_text(json.dumps({'argv':argv,'cwd':str(source),'DEVELOPER_DIR':os.environ['DEVELOPER_DIR']},indent=2)+'\n')
    with (phase/'stdout.log').open('wb') as out,(phase/'stderr.log').open('wb') as err:
        child=subprocess.Popen(argv,cwd=source,stdout=out,stderr=err)
        lease['child_pid']=child.pid;m.atomic(leasepath,lease)
        rc=child.wait()
    print(json.dumps({'returncode':rc,'result_path':str(base/'raw/baseline01/RESULT.json'),'stdout':(phase/'stdout.log').read_text()[-6000:],'stderr':(phase/'stderr.log').read_text()[-3000:]}))
finally:
    lease.update(state='finished',exit_code=rc,finished=m.utc(),after_bytes=m.free(),estimate_incremental_bytes=0)
    m.atomic(leasepath,lease);m.log({'event':'preferred-first-draft-baseline01-finished','lease':lease})
    (phase/'STATUS.json').write_text(json.dumps(lease,indent=2)+'\n')
    fcntl.flock(lock.fileno(),fcntl.LOCK_UN)
