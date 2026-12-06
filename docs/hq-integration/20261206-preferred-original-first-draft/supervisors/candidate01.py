
import sys,os,json,subprocess,time,fcntl,types,hashlib
from pathlib import Path
sys.dont_write_bytecode=True
os.environ['DEVELOPER_DIR']='/Applications/Xcode.app/Contents/Developer'
base=Path('/Users/m1/builds/otz-integration-preferred-first-draft-82e3b3e5');source=base/'source'
phase=base/'candidate01-supervisor';assert not phase.exists();phase.mkdir()
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as m
m.init();plan=m.plan(types.SimpleNamespace(workspace=str(base),project='Maktabah / Otzaria',profile='preferred-first-draft-candidate01-82e3b3e5',dependency_file=[]))
lock=open(m.STATE/'locks'/plan['workspace_lock_key'],'a');fcntl.flock(lock.fileno(),fcntl.LOCK_EX|fcntl.LOCK_NB)
own=512*1024**2;peers=[x for x in m.leases() if x.get('workspace')!=str(base)];free=m.free();required=sum(x.get('estimate_incremental_bytes',0) for x in peers)+own+4*1024**3
(phase/'ADMISSION.json').write_text(json.dumps({'plan':plan,'free_bytes':free,'required_bytes':required,'own_bytes':own,'peers':peers,'time':m.utc()},indent=2)+'\n')
assert free>=required,('insufficient original storage',free,required)
lease={**plan,'state':'running','pid':os.getpid(),'started':m.utc(),'estimate_incremental_bytes':own,'before_bytes':free,'command_kind':'focused-swift-regression'};leasepath=m.STATE/'leases'/(plan['job_key']+'.json')
m.atomic(leasepath,lease);m.log({'event':'preferred-first-draft-candidate01-started','lease':lease});rc=1
try:
 p=source/'Source/ChavrusaText/Annotations/UnifiedEditors/AnnotationEditorChoiceUI.swift';before=p.read_bytes();assert hashlib.sha256(before).hexdigest()=='1836352b5398ff385f7add606af539e652963e0254cc1ad627f5269ebfc113e9'
 edits=[
 ('.task(id: AutomaticOpen(scope: scope, editor: preferred, ready: isReady)) {',
  '.task(id: AutomaticOpen(scope: scope, editor: preferred, ready: isReady,\n                                available: canChoose(preferred))) {'),
 ('''            if rememberForNote, let scope {
                do { try preferences.setEditor(editor, for: scope); message = nil }
                catch { showPreferenceError() }
            }
            return''',
  '''            if rememberForNote, let scope {
                do { try preferences.setEditor(editor, for: scope); message = nil }
                catch { showPreferenceError() }
            } else if rememberForNote, annotation.id == nil {
                // A manual quick-editor choice wins over a queued default.
                // This is only chooser state, never a saved-note preference.
                automaticAttempt = attemptID(for: preferred, scope: nil)
            }
            return'''),
 ('            if let scope { automaticAttempt = attemptID(for: editor, scope: scope) }',
  '            automaticAttempt = attemptID(for: editor, scope: scope)'),
 ('''        guard isReady, let scope, preferred != .local else { return }
        let attempt = attemptID(for: preferred, scope: scope)''',
  '''        guard isReady, preferred != .local, canChoose(preferred),
              let attempt = attemptID(for: preferred, scope: scope) else { return }'''),
 ('''    private func attemptID(for editor: AnnotationEditorKind, scope: AnnotationEditorPreferenceScope) -> String {
        scope.profileID.uuidString + "/" + scope.documentID + "/" + editor.rawValue
    }''',
  '''    private func attemptID(for editor: AnnotationEditorKind, scope: AnnotationEditorPreferenceScope?) -> String? {
        if let scope {
            return scope.profileID.uuidString + "/" + scope.documentID + "/" + editor.rawValue
        }
        guard annotation.id == nil else { return nil }
        // First-Save identity still belongs to the original factory. This key
        // only deduplicates openings during this captured chooser's lifetime.
        return "unsaved/" + editor.rawValue
    }'''),
 ('''    private struct AutomaticOpen: Hashable {
        let scope: AnnotationEditorPreferenceScope?
        let editor: AnnotationEditorKind
        let ready: Bool
    }''',
  '''    private struct AutomaticOpen: Hashable {
        let scope: AnnotationEditorPreferenceScope?
        let editor: AnnotationEditorKind
        let ready: Bool
        let available: Bool
    }''')
 ]
 t=before.decode()
 for old,new in edits:
  assert t.count(old)==1,old;t=t.replace(old,new)
 inverse=t
 for old,new in reversed(edits):
  assert inverse.count(new)==1,new;inverse=inverse.replace(new,old)
 assert inverse.encode()==before
 p.write_text(t)
 (phase/'PRODUCT-INVERSE.json').write_text(json.dumps({'path':str(p.relative_to(source)),'before_sha256':hashlib.sha256(before).hexdigest(),'after_sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'exact_inverse':True,'edits':[{'before':a,'after':b}for a,b in edits]},indent=2)+'\n')
 subprocess.run(['git','diff','--check'],cwd=source,check=True)
 argv=['/opt/homebrew/opt/python@3.12/libexec/bin/python3','-B',str(source/'Tests/HQ/unified-editors/preferred_original_editor_opening_controls.py'),'--source',str(source),'--output',str(base/'raw/candidate01')]
 (phase/'command.json').write_text(json.dumps({'argv':argv,'cwd':str(source),'DEVELOPER_DIR':os.environ['DEVELOPER_DIR']},indent=2)+'\n')
 with (phase/'stdout.log').open('wb')as out,(phase/'stderr.log').open('wb')as err:
  child=subprocess.Popen(argv,cwd=source,stdout=out,stderr=err);lease['child_pid']=child.pid;m.atomic(leasepath,lease);rc=child.wait()
 print(json.dumps({'returncode':rc,'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'result_path':str(base/'raw/candidate01/RESULT.json'),'stdout':(phase/'stdout.log').read_text()[-7000:],'stderr':(phase/'stderr.log').read_text()[-3000:]}))
finally:
 lease.update(state='finished',exit_code=rc,finished=m.utc(),after_bytes=m.free(),estimate_incremental_bytes=0)
 m.atomic(leasepath,lease);m.log({'event':'preferred-first-draft-candidate01-finished','lease':lease});(phase/'STATUS.json').write_text(json.dumps(lease,indent=2)+'\n');fcntl.flock(lock.fileno(),fcntl.LOCK_UN)
