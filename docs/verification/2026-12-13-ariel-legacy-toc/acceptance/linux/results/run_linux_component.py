import os, sys, json, time, pathlib, hashlib, shutil, signal, re, datetime, itertools, stat, subprocess, pwd, socket, grp

p=json.loads(sys.argv[1])
assert p['admission_authorized'] is True, 'A new explicit root admission is required'
assert p['operator_agent_id']=='agent-e05932c2d32d4525bb21bfab0958aed7'
assert p['operator_run_id']=='chat-e6c95c25d5424517b8777a2e9d3334a3'
assert p['owner_agent_id']=='agent-51c41cf4128643779f6475bb5c7feb83'
entry_script=pathlib.Path(__file__).read_bytes()
entry_script_allocated=pathlib.Path(__file__).stat().st_blocks*512
assert hashlib.sha256(entry_script).hexdigest()==p['controller_sha256']
assert socket.gethostname()=='development-server'
account=pwd.getpwuid(999)
execution_group=grp.getgrnam('chatgpt-agent')
assert execution_group.gr_gid==1003 and account.pw_name in execution_group.gr_mem
assert pathlib.Path('/mnt/development/projects').stat().st_gid==execution_group.gr_gid
credentials_before={'uid':os.getuid(),'euid':os.geteuid(),'gid':os.getgid(),'groups':os.getgroups()}
inherited_home=os.environ.get('HOME')
if os.geteuid()==0:
    os.setgroups([])
    os.setgid(execution_group.gr_gid)
    os.setuid(999)
assert os.getuid()==os.geteuid()==999
assert os.getgid()==os.getegid()==execution_group.gr_gid
assert os.getgroups()==[], 'Use the approved root Python wrapper solely to drop supplementary groups before entry'
assert os.environ.get('HOME')==inherited_home
credentials_after={'uid':os.getuid(),'euid':os.geteuid(),'gid':os.getgid(),'groups':os.getgroups(),'home_unchanged':True}
existing_group_authority={'name':execution_group.gr_name,'gid':execution_group.gr_gid,'account':account.pw_name,'account_primary_gid':account.pw_gid,'account_is_existing_member':True,'workspace_parent_gid':pathlib.Path('/mnt/development/projects').stat().st_gid,'membership_source':'Local existing grp entry, original root readback before retry; no account/group/ACL mutation'}
root=pathlib.Path('/mnt/development/projects/otz-avner-toc-4cea3c98-linux01')
assert p['root']==str(root)
budget_rss=1024*2**20
budget_new=128*2**20
assert p['own_rss_bytes']==budget_rss and p['own_new_bytes']==budget_new and p['whole_seconds']==120
terminal_reserve_seconds=15
terminal_result_reserve=1024*1024
swiftc='/mnt/development/projects/otz-maya-v2-6302672b/swift633-runtime02/expanded/swift-6.3.3-RELEASE-ubuntu24.04/usr/bin/swiftc'
swift_bin=pathlib.Path(swiftc).parent
expected_toolchain_files={
 'swift-driver':{'sha256':'4cf63a7ca8a5ea0ffe881db4735f517eb1e11de6d420bb2e17d50a48318e2bea','bytes':36934880},
 'swift-frontend':{'sha256':'c5f39b9b571ec3772ab7da8b7023451a2fd0ba56062b7b56143e499c069d7d2d','bytes':210559312}
}
result={'owner':p['owner_agent_id'],'operator_agent_id':p['operator_agent_id'],'operator_run_id':p['operator_run_id'],'platform':'Linux','expected_swift_version':'6.3.3','phases':[],'observed_peak_aggregate_rss_bytes':0,'maximum_budgeted_new_bytes':0,'status':'PREFLIGHT','credentials_before':credentials_before,'credentials_after':credentials_after,'terminal_reserve_seconds':terminal_reserve_seconds}
owned_groups=[]
known_owned={}
phase_groups=set()
controller_group=os.getpgrp()
active=None
workspace_created=False
deadline=0
work_deadline=0
admission={'agent_id':p['owner_agent_id'],'joined_forecasts':p['forecasts'],'joined_foreign_ancestors':p['authorized_foreign_roots'],'disk_floor':p['disk_floor']}
page_bytes=os.sysconf('SC_PAGE_SIZE')

def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def proc_row(pid):
    data=(pathlib.Path('/proc')/str(pid)/'stat').read_text()
    opening=data.find('('); closing=data.rfind(')')
    if opening<0 or closing<opening:raise RuntimeError('Malformed live /proc stat identity')
    before=data[:opening].strip(); fields=data[closing+1:].split()
    if int(before)!=pid or len(fields)<22:raise RuntimeError('Malformed live /proc stat fields')
    ppid=int(fields[1]);pgid=int(fields[2]);birth=int(fields[19]);rss_pages=int(fields[21])
    if min(pid,ppid,pgid,birth,rss_pages)<0:raise RuntimeError('Invalid live /proc numeric fields')
    return {'pid':pid,'ppid':ppid,'pgid':pgid,'rss':rss_pages*page_bytes,'started':'ticks:'+str(birth),'start_ticks':birth,'comm':data[opening+1:closing],'observer':False}

def process_rows():
    rows=[];seen=set()
    for directory in pathlib.Path('/proc').iterdir():
        if not directory.name.isdecimal():continue
        pid=int(directory.name)
        try:row=proc_row(pid)
        except (FileNotFoundError,ProcessLookupError):continue
        if pid in seen:raise RuntimeError('Duplicate /proc PID')
        seen.add(pid);rows.append(row)
    if os.getpid() not in seen:raise RuntimeError('Live /proc snapshot omitted our controller')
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

def allocation_snapshot():
    total=0;seen=set()
    if workspace_created:
        for path in itertools.chain([root],root.rglob('*')):
            try:
                info=path.lstat();identity=(info.st_dev,info.st_ino)
                if identity not in seen:total+=info.st_blocks*512;seen.add(identity)
            except FileNotFoundError:pass
    result['maximum_observed_workspace_allocated_bytes']=max(result.get('maximum_observed_workspace_allocated_bytes',0),total)
    actual=total+entry_script_allocated
    return {'workspace_allocated_bytes':total,'charged_transport_script_allocated_bytes':entry_script_allocated,'actual_allocated_bytes':actual,'budgeted_bytes':actual+terminal_result_reserve}

def allocated():return allocation_snapshot()['budgeted_bytes']

def physical_memory():
    values={}
    for line in pathlib.Path('/proc/meminfo').read_text().splitlines():
        fields=line.split()
        if len(fields)>=2 and fields[0] in ('MemTotal:','MemAvailable:','SwapTotal:','SwapFree:'):
            if len(fields)!=3 or fields[2]!='kB':raise RuntimeError('Unexpected /proc meminfo units')
            values[fields[0][:-1]]=int(fields[1])*1024
    if not 0<=values['MemAvailable']<=values['MemTotal']:raise RuntimeError('Invalid physical memory observation')
    return values

def capacity(rows=None,allocation=None):
    if rows is None:rows=process_rows()
    if allocation is None:allocation=allocation_snapshot()
    memory=physical_memory();free_disk=shutil.disk_usage(root.parent).free
    owners=admission['joined_forecasts']['owners']
    if not owners:raise RuntimeError('No live named resource join')
    if len({(f['owner'],f['scope'])for f in owners})!=len(owners):raise RuntimeError('Duplicate forecast scope')
    for forecast in owners:
        if not forecast['source_ref'] or not forecast['scope'] or type(forecast['ram_bytes'])is not int or type(forecast['disk_bytes'])is not int or min(forecast['ram_bytes'],forecast['disk_bytes'])<0:raise RuntimeError('Unbound resource forecast')
    os_rows=[f for f in owners if f['owner']=='OS']
    own_rows=[f for f in owners if f['owner']==admission['agent_id']]
    if len(os_rows)!=1 or len(own_rows)!=1:raise RuntimeError('Explicit OS and own forecasts required')
    os_forecast=os_rows[0];own=own_rows[0]
    if os_forecast['ram_bytes']<int(1.5*2**30) or os_forecast['disk_bytes']<4*2**30:raise RuntimeError('Original OS1.5GiB/4GiB profile must be retained')
    if own['ram_bytes']!=budget_rss or own['disk_bytes']!=budget_new:raise RuntimeError('Wrong predeclared own platform budget')
    floor=admission['disk_floor']
    if type(floor['bytes'])is not int or floor['bytes']<0 or not floor['source_ref']:raise RuntimeError('Explicit additional disk-floor source is required, including zero')
    full_ram=sum(f['ram_bytes']for f in owners)
    full_disk=sum(f['disk_bytes']for f in owners)+max(0,floor['bytes']-os_forecast['disk_bytes'])
    observed_rss=sum(row['rss']for row in owned_rows(rows))
    charged_ram=min(budget_rss,observed_rss)
    charged_disk=min(budget_new,allocation['actual_allocated_bytes'])
    required_ram=full_ram-charged_ram
    required_disk=full_disk-charged_disk
    snap={'utc':now(),'memory':memory,'disk_free_bytes':free_disk,'full_forecast_ram_bytes':full_ram,'full_forecast_disk_bytes':full_disk,'required_remaining_ram_bytes':required_ram,'required_remaining_disk_bytes':required_disk,'own_observed_rss_bytes':observed_rss,'own_observed_disk_bytes':allocation['actual_allocated_bytes'],'own_remaining_ram_bytes':budget_rss-charged_ram,'own_remaining_new_bytes':budget_new-charged_disk,'foreign_and_os_forecasts_unchanged':True,'disk_floor':floor}
    if memory['MemAvailable']<required_ram or free_disk<required_disk:raise RuntimeError('capacity_gate_failed:'+json.dumps(snap))
    return snap

def assert_foreign_compiler_join(rows):
    ours={r['pid']for r in owned_rows(rows)}
    anchors=admission.get('joined_foreign_ancestors',[])
    owners={f['owner']for f in admission['joined_forecasts']['owners']}
    for anchor in anchors:
        if anchor['owner']not in owners or not anchor['source_ref'] or int(anchor['pid'])<=1 or int(anchor['start_ticks'])<=0:raise RuntimeError('Unbound foreign process ancestry')
    roots={int(a['pid']):int(a['start_ticks'])for a in anchors}
    descendants={r['pid']for r in rows if roots.get(r['pid'])==r['start_ticks']}
    changed=True
    while changed:
        prior=len(descendants)
        descendants.update(r['pid']for r in rows if r['ppid']in descendants)
        changed=len(descendants)!=prior
    def compiler(name):
        return name in {'swiftc','swift-driver','swift-frontend','rustc','cargo','go','compile','asm','link','clang','clang++','cc','c++','gcc','g++','cc1','cc1plus','ld','ld.lld','lld'} or name.startswith(('clang-','clang++-','gcc-','g++-'))
    unknown=[r for r in rows if compiler(r['comm'])and r['pid']not in ours and r['pid']not in descendants]
    if unknown:raise RuntimeError('unjoined_foreign_compiler:'+json.dumps(unknown))

def write_result():
    # Keep the payload reserve inside the original128MiB. Do not rely on a terminal
    # write succeeding merely because an earlier sample was below the cap.
    snap=allocation_snapshot()
    unit=max(4096,os.statvfs(root).f_frsize)
    result["result_write_preflight"]={"utc":now(),"scope":snap,"reserved_payload_bytes":terminal_result_reserve,"filesystem_unit_bytes":unit,"directory_growth_allowance_bytes":unit}
    encoded=b""
    for _ in range(3):
        encoded=(json.dumps(result,indent=2)+"\n").encode()
        payload_blocks=((len(encoded)+unit-1)//unit)*unit+unit
        previous=result["result_write_preflight"].get("required_payload_allocation_bytes")
        result["result_write_preflight"]["required_payload_allocation_bytes"]=payload_blocks
        if previous==payload_blocks: break
    encoded=(json.dumps(result,indent=2)+"\n").encode()
    needed=((len(encoded)+unit-1)//unit)*unit+unit
    if needed>terminal_result_reserve or snap["budgeted_bytes"]>budget_new or shutil.disk_usage(root).free<needed:
        raise RuntimeError("result_write_reserved_headroom_unavailable")
    (root/"RESULT.json").write_bytes(encoded)

def stop_owned(proc):
    if proc is None: return
    def live_groups():
        current=owned_rows(process_rows(),proc.pid)
        return {row["pgid"] for row in current if row["pid"]!=os.getpid() and not row["observer"] and row["pgid"] in phase_groups and row["pgid"]!=controller_group and row["pgid"]>1}
    # At most two identity-bound process snapshots, one1s TERM grace and one2s
    # reap. The separate15s reserve is within, not after, the whole120s budget.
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

def run_phase(name,command,max_seconds,group_deadline=None):
    global active
    if time.time()>=work_deadline: raise RuntimeError("whole_deadline_before_"+name)
    before_rows=process_rows()
    assert_no_ambiguous_phase_groups(before_rows)
    cap=capacity(before_rows)
    assert_foreign_compiler_join(before_rows)
    if time.time()>=work_deadline: raise RuntimeError("terminal_reserve_reached_before_"+name)
    if group_deadline is not None:
        max_seconds=min(max_seconds,group_deadline-time.monotonic())
        if max_seconds<=0:raise RuntimeError("combined_producer_restart_5s_budget_before_"+name)
    out=root/(name+".stdout.log");err=root/(name+".stderr.log")
    begin=time.monotonic()
    rec={"name":name,"command":command,"started_utc":now(),"capacity":cap,"max_seconds":max_seconds}
    result["phases"].append(rec)
    with out.open("wb") as stdout,err.open("wb") as stderr:
        active=subprocess.Popen(command,cwd=root,stdout=stdout,stderr=stderr,start_new_session=True,
                                env={**os.environ,"TMPDIR":str(root/"tmp"),"TMP":str(root/"tmp"),"TEMP":str(root/"tmp"),"CLANG_MODULE_CACHE_PATH":str(root/"cache"),"SWIFT_MODULE_CACHE_PATH":str(root/"cache")})
        identity=proc_row(active.pid)
        if identity["ppid"]!=os.getpid() or identity["pgid"]!=active.pid:raise RuntimeError("Owned phase did not enter its private process group")
        known_owned[active.pid]=identity["started"]
        rec["start_ticks"]=identity["start_ticks"]
        phase_groups.add(active.pid)
        if active.pid not in owned_groups: owned_groups.append(active.pid)
        rec.update(pid=active.pid,pgid=active.pid)
        while active.poll() is None:
            rows=process_rows()
            sample=owned_rows(rows,active.pid)
            assert_no_ambiguous_phase_groups(rows)
            assert_foreign_compiler_join(rows)
            rss=sum(r["rss"] for r in sample)
            rec["maximum_observed_owned_process_count"]=max(rec.get("maximum_observed_owned_process_count",0),len(sample))
            allocation=allocation_snapshot()
            disk=allocation["budgeted_bytes"]
            latest_capacity=capacity(rows,allocation)
            rec["last_physical_capacity_sample"]=latest_capacity
            result["observed_peak_aggregate_rss_bytes"]=max(result["observed_peak_aggregate_rss_bytes"],rss)
            result["maximum_budgeted_new_bytes"]=max(result["maximum_budgeted_new_bytes"],disk)
            if rss>budget_rss or disk>budget_new:
                stop_owned(active);active=None;raise RuntimeError("owned_resource_budget_exceeded:"+name)
            if time.monotonic()-begin>max_seconds or time.time()>work_deadline:
                stop_owned(active);active=None;raise RuntimeError("owned_deadline_exceeded:"+name)
            time.sleep(0.1)
        rec["returncode"]=active.returncode
    rec["elapsed_seconds"]=time.monotonic()-begin
    rec["completed_utc"]=now()
    rec["new_bytes_scope"]="Private root/directory/file/symlink blocks with inode deduplication plus actual entry script blocks and1MiB reserved RESULT write within128MiB; no preferences/database fixture"
    rec["stdout_sha256"]=hashlib.sha256(out.read_bytes()).hexdigest()
    rec["stderr_sha256"]=hashlib.sha256(err.read_bytes()).hexdigest()
    if name.endswith("run"):
        try:rec["case_result"]=json.loads(out.read_text())
        except json.JSONDecodeError:rec["case_result"]=None
    after_rows=process_rows()
    assert_no_ambiguous_phase_groups(after_rows)
    remaining=[r for r in owned_rows(after_rows,active.pid) if r["pid"]!=os.getpid() and not r["observer"]]
    if remaining:
        stop_owned(active)
        active=None
        raise RuntimeError("owned_descendant_remaining_after_"+name)
    active=None
    write_result()
    return rec

def file_pin(path):
    before=path.stat();digest=hashlib.sha256()
    with path.open('rb')as stream:
        while True:
            chunk=stream.read(1024*1024)
            if not chunk:break
            digest.update(chunk)
    after=path.stat()
    def identity(info):return (info.st_dev,info.st_ino,info.st_size,info.st_mtime_ns,info.st_ctime_ns)
    if identity(before)!=identity(after):raise RuntimeError('Toolchain changed while reading original binary')
    return {'path':str(path),'sha256':digest.hexdigest(),'bytes':after.st_size,'device':after.st_dev,'inode':after.st_ino,'mtime_ns':after.st_mtime_ns,'ctime_ns':after.st_ctime_ns,'uid':after.st_uid,'gid':after.st_gid,'mode':stat.S_IMODE(after.st_mode)}

def stage():
    global workspace_created,deadline,work_deadline
    if root.exists()or root.is_symlink():raise RuntimeError('REFUSED_existing_owned_namespace')
    if time.time()>=p['entry_before_epoch']:raise RuntimeError('Fresh root admission window required')
    if not p['grant_ref']or not p['toolchain_custody_source']or not p['root_version_witness']:raise RuntimeError('Explicit grant and original read-only toolchain custody required')
    sources={
     '/mnt/development/projects/otz-maya-v2-6302672b/inspector35-45-linux01/note-pair02/TOOLCHAIN-RECEIPT.json':'4fdd1329c224b4c340d0b67d7d88a3365a05447a216b540badaf2bfe7edb7f3b',
     '/mnt/development/projects/otz-maya-v2-6302672b/inspector35-45-linux01/note-pair02/TOOLCHAIN-CLOSURE.json':'9b130cb6af48736da0db67b15e06c96b16c3589a12cca7c13e14e9c553b41a06'
    }
    for name,expected in sources.items():
        if hashlib.sha256(pathlib.Path(name).read_bytes()).hexdigest()!=expected:raise RuntimeError('Original toolchain custody receipt changed')
    link=pathlib.Path(swiftc)
    if not link.is_symlink()or os.readlink(link)!='swift-driver':raise RuntimeError('Unexpected swiftc executable identity')
    pins={}
    for name,expected in expected_toolchain_files.items():
        pin=file_pin(swift_bin/name)
        if pin['sha256']!=expected['sha256']or pin['bytes']!=expected['bytes']:raise RuntimeError('Existing toolchain binary does not match original custody')
        pins[name]=pin
    for key,item in p['inputs'].items():
        data=item['content'].encode()
        if hashlib.sha256(data).hexdigest()!=item['sha256']or hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()!=item['git_blob_sha']:raise RuntimeError('Source input hash mismatch:'+key)
    if len(p['inputs'])!=9 or sum(len(v['content'].encode())for v in p['inputs'].values())!=94457:raise RuntimeError('Frozen nine original inputs required')
    expected_blobs={'book_product_baseline':'85015e1dd74b9b66e79b6eb3b9827df6012f6b0d','book_product_candidate':'4cea3c986f76766709e3e81ba92eb736b800a984','models':'3c121c137f133fbeae5ef9548e2ad369a84273ff','toc':'142876f716f486643edb03e8c7cf46182bfe6a83','node':'668ad222bef31e2c6cad0a87e6b92260c5cd44f4','digits':'5c5330f4b64a55e29a8d05ad200e1945653706d6'}
    for key,pin in expected_blobs.items():
        if p['inputs'][key]['git_blob_sha']!=pin:raise RuntimeError('Wrong original product/model input')
    if p['inputs']['driver']['sha256']!='780bc83329797a65297f8009bfa2ae63af91fee0746b88237f6a2c394c2b8b17':raise RuntimeError('Original seven-case driver changed')
    selectors=['    nonisolated(unsafe) static let tocTreeCache:','    func buildTOCTree(from flatTOCs:','    private func attachTOCNodesToParents(','    private func calculateTOCEndIDs(','    static func invalidateTOC(']
    def declaration(source,marker):
        if source.count(marker)!=1:raise RuntimeError('Original declaration selector not unique')
        begin=source.index(marker);opening=source.index('{',begin);depth=0
        for index in range(opening,len(source)):
            if source[index]=='{':depth+=1
            elif source[index]=='}':depth-=1
            if depth==0:
                end=index+1
                if marker==selectors[0]:
                    if source[end:end+2]!='()':raise RuntimeError('Cache closure changed')
                    end+=2
                return source[begin:end]
        raise RuntimeError('Unterminated original declaration')
    for variant in ['baseline','candidate']:
        source=p['inputs']['book_product_'+variant]['content'];members=[declaration(source,marker)for marker in selectors]
        compiled='import Foundation\n\nfinal class BookConnection: Sendable {\n'+'\n\n'.join(members[:3])+'\n\n    #if os(iOS)\n'+members[3]+'\n    #endif\n\n'+members[4]+'\n}\n'
        if compiled!=p['inputs']['book_'+variant]['content']:raise RuntimeError('Whole original declarations do not match compiled receiver')
    expected_files={'BookProduct_baseline.txt':'book_product_baseline','BookProduct_candidate.txt':'book_product_candidate','BookConnection_baseline.swift':'book_baseline','BookConnection_candidate.swift':'book_candidate','LibraryBackendModels.swift':'models','TOC.swift':'toc','TOCNode.swift':'node','String+ArabicDigits.swift':'digits','Driver.swift':'driver'}
    if {v['target']:k for k,v in p['inputs'].items()}!=expected_files:raise RuntimeError('Frozen compile input paths required')
    if p['case_count']!=7 or p['assertions']!=30 or len(p['case_names'])!=7:raise RuntimeError('Original result declaration changed')
    rows=process_rows();assert_foreign_compiler_join(rows);gate=capacity(rows)
    if time.time()>=p['entry_before_epoch']:raise RuntimeError('Admission expired before first allocation')
    controller=next(r for r in rows if r['pid']==os.getpid())
    entry=time.time();deadline=entry+120;work_deadline=deadline-terminal_reserve_seconds
    os.umask(0o077)
    root.mkdir(mode=0o700);workspace_created=True
    if root.stat().st_uid!=999 or root.stat().st_gid!=execution_group.gr_gid:raise RuntimeError('Owned namespace identity mismatch')
    for name in ['cache','tmp']:(root/name).mkdir(mode=0o700)
    for name,key in expected_files.items():(root/name).write_bytes(p['inputs'][key]['content'].encode())
    (root/'run_linux_component.py').write_bytes(entry_script)
    admission.update({'owner_run_id':p['owner_run_id'],'operator_agent_id':p['operator_agent_id'],'operator_run_id':p['operator_run_id'],'entry_utc':datetime.datetime.fromtimestamp(entry,datetime.timezone.utc).isoformat(),'deadline_epoch':deadline,'whole_seconds':120,'terminal_reserve_seconds':15,'root':str(root),'source_head':p['source_head'],'integrated_head':p['integrated_head'],'controller_identity':controller,'controller_sha256':p['controller_sha256'],'toolchain_pins':pins,'toolchain_custody_source':p['toolchain_custody_source'],'root_version_witness':p['root_version_witness'],'grant_ref':p['grant_ref'],'credentials_before':credentials_before,'credentials_after':credentials_after,'existing_group_authority':existing_group_authority,'gate':gate,'source_files':expected_files,'inputs':{k:{a:v[a]for a in ['sha256','git_blob_sha']}for k,v in p['inputs'].items()},'case_names':p['case_names'],'case_count':7,'assertions':30,'aggregate_rss_budget':budget_rss,'new_bytes_budget':budget_new,'charged_transport_script_allocated_bytes':entry_script_allocated,'compiler_uid':999,'compiler_gid':execution_group.gr_gid,'home_unchanged':True,'platform':'Linux','qualification':'Original Foundation algorithm component only; no Apple/app/SDK/native/physical/TestFlight claim'})
    (root/'ADMISSION.json').write_text(json.dumps(admission,indent=2)+'\n')
    result.update({'entry_utc':admission['entry_utc'],'runner_pid':os.getpid(),'runner_start_ticks':controller['start_ticks'],'status':'ENTERED','original_inputs':9,'case_count':7,'assertions':30})
    print(json.dumps({'event':'ENTERED','entry_utc':admission['entry_utc'],'root':str(root),'controller_pid':os.getpid(),'controller_start_ticks':controller['start_ticks'],'gate':gate,'compiler_uid':999,'compiler_gid':execution_group.gr_gid}),flush=True)

try:stage()
except BaseException as exc:
    print(json.dumps({'status':'STAGING_FAILED'if workspace_created else'REFUSED_BEFORE_STAGING','error':str(exc),'workspace_created':workspace_created,'root':str(root),'compiler_started':False,'tests_started':False,'uid':os.getuid(),'gid':os.getgid(),'stage_pid':os.getpid(),'stage_start_ticks':proc_row(os.getpid())['start_ticks']}),flush=True)
    raise SystemExit(1)

try:
    result["runner_capacity"]=capacity()
    if time.time()>=work_deadline:raise RuntimeError("whole_deadline_expired")
    start_rows=process_rows();assert_foreign_compiler_join(start_rows)
    result['foreign_compiler_join_at_start']=[r for r in start_rows if r['comm']in {'swiftc','swift-driver','swift-frontend','clang','clang++','rustc','gcc','g++','go','compile','asm','link'}]
    for label in ["baseline","candidate"]:
        command=[swiftc,"-parse-as-library","-swift-version","6","-strict-concurrency=complete","-j","1","-module-cache-path",str(root/"cache"),"LibraryBackendModels.swift","TOC.swift","TOCNode.swift","String+ArabicDigits.swift","BookConnection_"+label+".swift","Driver.swift","-o",str(root/(label+"-toc"))]
        compiled=run_phase(label+"-compile",command,45)
        if compiled["returncode"]!=0:
            result["status"]="COMPILE_FAILED";break
        run=run_phase(label+"-run",[str(root/(label+"-toc"))],5)
        value=run.get("case_result")
        if not value or value.get("caseCount")!=7 or value.get("assertions")!=30:
            result["status"]="COMPONENT_SETUP_OR_COUNT_FAILED";break
        cases=value.get("cases",[])
        checks=[check for case in cases for check in case.get("checks",[])]
        if len(cases)!=7 or len(checks)!=30 or [case.get("name") for case in cases]!=admission["case_names"] or any(type(check.get("passed")) is not bool for check in checks):
            result["status"]="COMPONENT_ORACLE_COUNT_MISMATCH";break
        passed_cases=sum(all(check["passed"] for check in case["checks"]) for case in cases)
        passed_checks=sum(check["passed"] for check in checks)
        if value.get("passed")!=passed_cases or value.get("failed")!=7-passed_cases or value.get("passedAssertions")!=passed_checks or value.get("failedAssertions")!=30-passed_checks:
            result["status"]="COMPONENT_SUMMARY_MISMATCH";break
        if run["returncode"] not in (0,1) or (run["returncode"]==0)!=(passed_cases==7):
            result["status"]="COMPONENT_EXIT_RESULT_MISMATCH";break
        result.setdefault("variants",{})[label]={"cases":7,"assertions":30,"passed":passed_cases,"failed":7-passed_cases,"passed_assertions":passed_checks,"failed_assertions":30-passed_checks}
    else:
        b=result["variants"]["baseline"];c=result["variants"]["candidate"]
        result["status"]="RED_GREEN" if b["failed"]>0 and c["failed"]==0 else "RESULT_REQUIRES_REVIEW"

except BaseException as exc:
    result["status"]="REFUSED_OR_ABORTED"
    result["error"]=str(exc)
finally:
    terminal_errors=[]
    if active is not None:
        try:stop_owned(active)
        except BaseException as exc:terminal_errors.append("owned_stop_failed:"+str(exc))
    def closure_observation():
        try:return {"utc":now(),"remaining":[r for r in process_rows() if r["pgid"] in owned_groups or known_owned.get(r["pid"])==r["started"]]}
        except BaseException as exc:
            terminal_errors.append("closure_snapshot_failed:"+str(exc))
            return {"utc":now(),"remaining":None,"error":str(exc),"absence_proven":False}
    result["closure_observation_1"]=closure_observation()
    try:
        result["final_budgeted_new_bytes"]=allocated()
    except BaseException as exc:terminal_errors.append("allocation_observation_failed:"+str(exc))
    result["terminal_result_reserve_bytes"]=terminal_result_reserve
    result["disk_free_after_bytes"]=shutil.disk_usage(root.parent).free
    result["rss_monitor_scope"]="100ms Linux /proc snapshots of controller, transitive descendants, remembered PID/start_ticks and authenticated phase groups; MemAvailable/disk checked at every active sample; sampled peak is not continuous maximum"
    result["known_owned_pid_start"]=known_owned
    result["owned_phase_groups"]=owned_groups
    try:result["source_input_sha256"]={name:hashlib.sha256((root/name).read_bytes()).hexdigest() for name in admission["source_files"]}
    except BaseException as exc:terminal_errors.append("input_hash_readback_failed:"+str(exc))
    result["closure_observation_2"]=closure_observation()
    result['toolchain_metadata_unchanged']={}
    for name,pin in admission['toolchain_pins'].items():
        try:
            info=(swift_bin/name).stat()
            same=all([info.st_dev==pin['device'],info.st_ino==pin['inode'],info.st_size==pin['bytes'],info.st_mtime_ns==pin['mtime_ns'],info.st_ctime_ns==pin['ctime_ns']])
            result['toolchain_metadata_unchanged'][name]=same
            if not same:terminal_errors.append('toolchain_binary_metadata_changed:'+name)
        except BaseException as exc:terminal_errors.append('toolchain_terminal_stat_failed:'+str(exc))
    result["completed_utc"]=now()
    result["whole_budget_seconds"]=120
    result["completed_within_whole_budget"]=time.time()<=deadline
    result["component_execution_status"]=result["status"]
    result["terminal_errors"]=terminal_errors
    if terminal_errors or not result["completed_within_whole_budget"] or result["closure_observation_1"]["remaining"] or result["closure_observation_2"]["remaining"] or result.get("final_budgeted_new_bytes",budget_new+1)>budget_new:
        result["status"]="RESOURCE_OR_CLOSURE_REQUIRES_REVIEW"
    try:write_result()
    except BaseException as exc:
        result["terminal_result_write_refused"]=str(exc)
        result["status"]="RESOURCE_OR_CLOSURE_REQUIRES_REVIEW"
    print(json.dumps(result,indent=2),flush=True)
    for phase in result["phases"]:
        if phase["name"].endswith("compile") and phase.get("returncode")!=0:
            print("COMPILER_DIAGNOSTIC",phase["name"],(root/(phase["name"]+".stderr.log")).read_text()[:8000],flush=True)


raise SystemExit(0 if result["status"] == "RED_GREEN" else 1)
