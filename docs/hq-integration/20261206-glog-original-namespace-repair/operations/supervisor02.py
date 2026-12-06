import os,sys
PY='/opt/homebrew/opt/python@3.12/bin/python3.12'
if sys.executable!=PY: os.execv(PY,[PY,'-B',__file__])
import datetime,fcntl,hashlib,json,pathlib,re,shlex,shutil,signal,subprocess,time,traceback,types
P=pathlib.Path
W=P('/Users/m1/builds/otz-integration-prepared-source-82e3b3e5/source')
R=P('/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer')
O=P('/Users/m1/builds/otz-glog-modulemap-e4c21e0a/native02')
O.mkdir(parents=True,exist_ok=False)
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def save(n,v):(O/n).write_text(json.dumps(v,indent=2,sort_keys=True)+'\n')
def run(a,cwd=W,timeout=30,env=None):
 p=subprocess.run(a,cwd=cwd,env=env,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True,timeout=timeout)
 return {'argv':a,'cwd':str(cwd),'exit_code':p.returncode,'stdout':p.stdout,'stderr':p.stderr}
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(W),project='Maktabah / Otzaria',profile='glog-original-generator-native02-e4c21e0a',dependency_file=[]))
lock=(storage.STATE/'locks'/plan['workspace_lock_key']).open('a')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
lease=storage.STATE/'leases'/(plan['job_key']+'.json')
rec={**plan,'owner':'/root/build_release','pid':os.getpid(),'child_pid':None,'state':'preparing','started':now(),'estimate_incremental_bytes':512*1024**2,'scope':'Exact original CocoaPods glog producer plus actual27.2 failed-command delta only; no full app/UI/link ownership credit'}
rc=1;child=None;t=time.monotonic()
try:
 peers=storage.leases();free=shutil.disk_usage(W).free;required=512*1024**2+4*1024**3+sum(max(0,int(x.get('estimate_incremental_bytes',0))) for x in peers)
 ps=subprocess.check_output(['ps','-axo','pid,ppid,etime,command'],text=True)
 native=[x for x in ps.splitlines() if any(z in x for z in ['/usr/bin/xcodebuild','/usr/bin/swift-frontend','/usr/bin/swiftc','/usr/bin/clang -cc1'])]
 vm=subprocess.check_output(['vm_stat'],text=True);page=int(re.search(r'page size of (\d+) bytes',vm).group(1))
 ram=sum(int(re.search(r'^'+re.escape(n)+r':\s+(\d+)\.',vm,re.M).group(1))*page for n in ['Pages free','Pages inactive','Pages speculative'])
 save('ADMISSION.json',{'at':now(),'peers':peers,'free_bytes':free,'required_bytes':required,'own_bytes':512*1024**2,'margin_bytes':4*1024**3,'actual_native':native,'reclaimable_ram_bytes':ram,'minimum_ram_bytes':1024**3})
 assert free>=required and ram>=1024**3 and not native,'CAPACITY_OR_ACTUAL_NATIVE_HOLD'
 assert run(['git','rev-parse','HEAD'])['stdout'].strip()=='38f90968eb4962ae39b1a01b672c8ad9f87e65cc'
 assert run(['git','status','--porcelain'])['stdout'].splitlines()==['?? Scripts/CI/glog-textual-headers.rb','?? Scripts/CI/test-glog-textual-headers.rb']
 assert run(['git','branch','--show-current'])['stdout'].strip()=='otz/glog-textual-original-e4c21e0a'
 assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=R,text=True).strip()=='cfd745723ca6ed532b6c7b39e01c34c922bb42e1'
 rec.update(state='running',before_bytes=free);storage.atomic(lease,rec);save('RUNNING.json',rec)
 assert not (W/'Podfile').exists(); raw_podfile=subprocess.check_output(['git','show','HEAD:Podfile'],cwd=W); assert hashlib.sha256(raw_podfile).hexdigest()=='46233d34117a2197c7aaa1e5ca3d702b7f3b80af51b6e4d39be3948a6e5bffb4'; (W/'Podfile').write_bytes(raw_podfile)
 helper_name='Scripts/CI/glog-textual-headers.rb'; test_name='Scripts/CI/test-glog-textual-headers.rb'
 (W/helper_name).write_text("# Preserve glog 0.3.5's namespace-scoped textual includes in the original\n# CocoaPods module-map generator. No dependency header or generated map is edited.\nrequire 'cocoapods'\nrequire 'digest'\n\nmodule MaktabahGlogTextualHeaders\n  HEADERS = {\n    'log_severity.h' => '4d208e76bfd345e6b198ccb24a864bc11bb3a151d13964caeb4fb9fcd81feeb6',\n    'logging.h' => '1944e35b4e6cbfcff30a6bb529eac8afd0fc6fafff669d1ea6b7acf58715b5f8',\n    'raw_logging.h' => '6b3983c4060871e11b8d07d6be67dc98e1a531f7140dbdb827a1e4064cc9397e',\n    'stl_logging.h' => '89e50e53b13c55ac22b80aa042e1a165667173fa9c3cc76f247f727f0199bdda',\n    'vlog_is_on.h' => '92a505b7cb93e0b0eccaf766564123eafccea5c122f7ca2f5f50bbfb95e01c7a'\n  }.freeze\n  PRODUCERS = {\n    'third-party-podspecs/glog.podspec' => 'e3cc7c91f410be121dd1cdb9609ac3af2cd7aaaea084ab9606de3f686eda2533',\n    'scripts/ios-configure-glog.sh' => '710ca5c73b626067b69a2e24a75681cb830d32fb5e2bf7938b55009da13c97b4'\n  }.freeze\n  TEXTUAL = %w[log_severity.h vlog_is_on.h].freeze\n  SOURCE = { 'git' => 'https://github.com/google/glog.git', 'tag' => 'v0.3.5' }.freeze\n  SOURCE_FILES = %w[src/glog/*.h src/demangle.cc src/logging.cc src/raw_logging.cc\n                    src/signalhandler.cc src/symbolize.cc src/utilities.cc src/vlog_is_on.cc].freeze\n\n  def self.require!(condition, message)\n    raise \"Original glog module-map input changed: #{message}\" unless condition\n  end\n\n  def self.regular_bytes!(path, expected)\n    require!(path.file? && !path.symlink? && path.realpath == path.expand_path, path.to_s)\n    raw = path.binread\n    require!(Digest::SHA256.hexdigest(raw) == expected, path.to_s)\n    raw\n  end\n\n  def self.headers(target)\n    spec = target.root_spec\n    attributes = spec.to_hash\n    require!(Pod::VERSION == '1.17.0', 'CocoaPods version')\n    require!(spec.name == 'glog' && spec.version.to_s == '0.3.5' &&\n             attributes.fetch('source').transform_keys(&:to_s) == SOURCE, 'source Git/tag')\n    require!(target.product_module_name == 'glog' && !target.build_as_framework? &&\n             attributes.fetch('module_name') == 'glog' &&\n             attributes.fetch('header_dir') == 'glog' &&\n             attributes.fetch('source_files') == SOURCE_FILES, 'original static module/header declaration')\n    pod_root = target.sandbox.pod_dir('glog').expand_path\n    require!(pod_root.directory? && !pod_root.symlink? && pod_root.realpath == pod_root, 'pod root')\n    declaration_root = pod_root.join('src/glog')\n    require!(declaration_root.directory? && declaration_root.realpath == declaration_root, 'declaration root')\n    require!(declaration_root.children.select { |p| p.extname == '.h' }.map { |p| p.basename.to_s }.sort ==\n             HEADERS.keys.sort, 'complete exported header inventory')\n    HEADERS.each { |name, sha| regular_bytes!(declaration_root.join(name), sha) }\n    rn = target.sandbox.root.parent.join('Vendor/SefariaMobile/Upstream/node_modules/react-native')\n    PRODUCERS.each { |name, sha| regular_bytes!(rn.join(name), sha) }\n    # Both fragments deliberately acquire google's namespace and integer typedefs\n    # from logging.h. A separate inferred module import is invalid at that point.\n    TEXTUAL.map { |name| Pod::Generator::ModuleMap::Header.new(\"glog/#{name}\", nil, nil, true) }\n  end\n\n  module Generator\n    def initialize(target)\n      super\n      if target.respond_to?(:root_spec) && target.root_spec.name == 'glog'\n        headers.concat(MaktabahGlogTextualHeaders.headers(target))\n      end\n    end\n  end\nend\n\nunless Pod::Generator::ModuleMap.ancestors.include?(MaktabahGlogTextualHeaders::Generator)\n  Pod::Generator::ModuleMap.prepend(MaktabahGlogTextualHeaders::Generator)\nend\n")
 (W/test_name).write_text("#!/usr/bin/env ruby\n# Focused original-CocoaPods generator controls; no app/runtime acceptance.\nrequire 'cocoapods'\nrequire 'json'\nrequire 'pathname'\nrequire 'fileutils'\nrequire 'tmpdir'\nrequire 'digest'\n\ninput = Pathname.new(ARGV.fetch(0)).realpath\noutput = Pathname.new(ARGV.fetch(1)).realpath\nhelper = Pathname.new(ARGV.fetch(2)).realpath\nSandbox = Struct.new(:root) do\n  def pod_dir(name); root.join(name); end\nend\nTarget = Struct.new(:root_spec, :sandbox, :product_module_name, :framework, :umbrella_header_path) do\n  def build_as_framework?; framework; end\nend\ndef target(root)\n  spec = Pod::Specification.from_file(root.join('Pods/Local Podspecs/glog.podspec.json'))\n  Target.new(spec, Sandbox.new(root.join('Pods')), 'glog', false,\n             root.join('Pods/Target Support Files/glog/glog-umbrella.h'))\nend\noriginal_initializer = Pod::Generator::ModuleMap.instance_method(:initialize)\noriginal_target = target(input)\noriginal = Pod::Generator::ModuleMap.new(original_target).generate\nraise 'Original CocoaPods map differs from captured HQ09 map' unless\n  original == input.join('Pods/Target Support Files/glog/glog.modulemap').binread\nrequire helper.to_s\n\nresults = []\ncheck = lambda do |name, &body|\n  begin\n    body.call\n    results << { name: name, status: 'PASS' }\n  rescue Exception => e\n    results << { name: name, status: 'FAIL', error: \"#{e.class}: #{e.message}\" }\n  end\nend\nraise_unless = lambda { |value, reason| raise reason unless value }\ncandidate = Pod::Generator::ModuleMap.new(original_target).generate\nexpected = original.sub('  umbrella header \"glog-umbrella.h\"',\n  \"  umbrella header \\\"glog-umbrella.h\\\"\\n  textual header \\\"glog/log_severity.h\\\"\\n  textual header \\\"glog/vlog_is_on.h\\\"\")\ncheck.call('exact_original_generator_two_textual_headers_only') {\n  raise_unless.call(candidate == expected, 'Non-textual map byte changed')\n}\ncheck.call('all_original_umbrella_exports_and_inference_preserved') {\n  raise_unless.call(candidate.lines.reject { |l| l.include?('  textual header ') }.join == original,\n                    'Original map was weakened')\n}\ncheck.call('original_dependency_headers_unchanged') {\n  MaktabahGlogTextualHeaders::HEADERS.each { |name, sha|\n    raise_unless.call(Digest::SHA256.file(input.join('Pods/glog/src/glog', name)).hexdigest == sha, name)\n  }\n}\ncheck.call('other_pod_generation_unchanged') {\n  t = target(input)\n  t.root_spec.name = 'OtherPod'\n  t.product_module_name = 'OtherPod'\n  plain = Pod::Generator::ModuleMap.allocate\n  original_initializer.bind(plain).call(t)\n  raise_unless.call(Pod::Generator::ModuleMap.new(t).generate == plain.generate, 'Other Pod changed')\n}\ncheck.call('repeat_generation_has_no_duplicate_entries') {\n  3.times { raise_unless.call(Pod::Generator::ModuleMap.new(original_target).generate == candidate, 'Duplicate') }\n}\nnegative = lambda do |name, mutation|\n  check.call(name) {\n    Dir.mktmpdir('glog-control-', output.to_s) do |temporary|\n      root = Pathname.new(temporary).realpath\n      FileUtils.cp_r(input.children.map(&:to_s), root)\n      t = target(root)\n      mutation.call(root, t)\n      failed = false\n      begin\n        Pod::Generator::ModuleMap.new(t).generate\n      rescue RuntimeError => e\n        failed = e.message.start_with?('Original glog module-map input changed:')\n      end\n      raise 'Changed input was admitted' unless failed\n    end\n  }\nend\nnegative.call('wrong_glog_version_rejected', ->(_r,t) { t.root_spec.version = '0.3.6' })\nnegative.call('wrong_git_pin_rejected', ->(_r,t) { t.root_spec.source = {git: 'https://github.com/google/glog.git', tag: 'v0.4.0'} })\nnegative.call('wrong_remote_rejected', ->(_r,t) { t.root_spec.source = {git: 'https://example.invalid/glog.git', tag: 'v0.3.5'} })\nnegative.call('framework_context_rejected', ->(_r,t) { t.framework = true })\nnegative.call('wrong_module_name_rejected', ->(_r,t) { t.product_module_name = 'glogOther' })\nnegative.call('changed_header_declaration_rejected', ->(_r,t) { t.root_spec.header_dir = 'other' })\nnegative.call('changed_source_glob_rejected', ->(_r,t) { t.root_spec.source_files = ['src/**/*.h'] })\nMaktabahGlogTextualHeaders::HEADERS.each_key do |name|\n  negative.call(\"changed_#{name}_rejected\", ->(r,_t) { r.join('Pods/glog/src/glog',name).open('ab') { |f| f.write(\"\\n\") } })\nend\nnegative.call('missing_textual_header_rejected', ->(r,_t) { r.join('Pods/glog/src/glog/log_severity.h').unlink })\nnegative.call('extra_public_header_rejected', ->(r,_t) { r.join('Pods/glog/src/glog/new.h').write(\"// drift\\n\") })\nnegative.call('aliased_header_rejected', ->(r,_t) {\n  p=r.join('Pods/glog/src/glog/log_severity.h'); q=p.sub_ext('.retained');p.rename(q);p.make_symlink(q.basename)\n})\nnegative.call('aliased_pod_root_rejected', ->(r,_t) {\n  p=r.join('Pods/glog');q=r.join('Pods/glog-retained');p.rename(q);p.make_symlink(q.basename)\n})\nMaktabahGlogTextualHeaders::PRODUCERS.each_key do |name|\n  negative.call(\"changed_#{File.basename(name)}_producer_rejected\", ->(r,_t) {\n    r.join('Vendor/SefariaMobile/Upstream/node_modules/react-native',name).open('ab') { |f| f.write(\"\\n\") }\n  })\nend\noutput.join('original.modulemap').binwrite(original)\noutput.join('candidate.modulemap').binwrite(candidate)\nresult = {\n  scope: 'FOCUSED_ORIGINAL_COCOAPODS_GENERATOR_ONLY', original_cocoapods: Pod::VERSION,\n  helper_sha256: Digest::SHA256.file(helper).hexdigest,\n  original_map_sha256: Digest::SHA256.hexdigest(original),\n  candidate_map_sha256: Digest::SHA256.hexdigest(candidate),\n  controls: results, passed: results.count { |x| x[:status] == 'PASS' },\n  failed: results.count { |x| x[:status] != 'PASS' }, app_acceptance: false, binary_ownership_acceptance: false\n}\noutput.join('GENERATOR-RESULT.json').write(JSON.pretty_generate(result)+\"\\n\")\nputs JSON.generate(result)\nexit(result[:failed] == 0 ? 0 : 1)\n")
 p=W/'Podfile';data=p.read_text();first="require_relative 'Scripts/CI/system-extension-pods'\n";assert data.count(first)==1
 p.write_text(data.replace(first,first+"require_relative 'Scripts/CI/glog-textual-headers'\n",1))
 p=W/'Scripts/CI/prepared_native_host_source.py';data=p.read_text();needle='PRODUCERS = (HQ, "Scripts/CI/original_expo_provider_generation.py",';assert data.count(needle)==1
 p.write_text(data.replace(needle,needle+'\n             "Scripts/CI/glog-textual-headers.rb",',1))
 p=W/'Scripts/CI/reviewed_selected15_vendor.py';data=p.read_text();needle='    "Scripts/CI/original_expo_provider_generation.py"\n]';assert data.count(needle)==1
 p.write_text(data.replace(needle,'    "Scripts/CI/original_expo_provider_generation.py",\n    "Scripts/CI/glog-textual-headers.rb"\n]',1))
 files=['Podfile',helper_name,test_name,'Scripts/CI/prepared_native_host_source.py','Scripts/CI/reviewed_selected15_vendor.py']
 save('CANDIDATE-SOURCE.json',{'baseline':'38f90968eb4962ae39b1a01b672c8ad9f87e65cc','consumer':'cfd745723ca6ed532b6c7b39e01c34c922bb42e1','files':{f:{'sha256':digest(W/f),'bytes':(W/f).stat().st_size} for f in files},'native_acceptance':False})
 snap=O/'source-inputs';snap.mkdir()
 inputs=['Pods/Target Support Files/glog/glog.modulemap','Pods/Target Support Files/glog/glog-umbrella.h','Pods/Local Podspecs/glog.podspec.json']+['Pods/glog/src/glog/'+n for n in ['log_severity.h','logging.h','raw_logging.h','stl_logging.h','vlog_is_on.h']]+['Vendor/SefariaMobile/Upstream/node_modules/react-native/'+n for n in ['third-party-podspecs/glog.podspec','scripts/ios-configure-glog.sh']]
 identities={}
 for f in inputs:
  src=R/f;raw=src.read_bytes();identities[f]={'path':str(src),'sha256':hashlib.sha256(raw).hexdigest(),'bytes':len(raw)}
  dst=snap/f;dst.parent.mkdir(parents=True,exist_ok=True);dst.write_bytes(raw)
 log=R/'build/hq-stage2/simulator-build-for-testing.log';lograw=log.read_bytes();lines=lograw.decode().splitlines()
 candidates=[l.strip() for l in lines if l.startswith('/Applications/Xcode_27.2.app/') and 'swift-frontend -frontend -emit-pcm -module-name glog ' in l]
 assert len(candidates)==1
 errors=[{'line':i+1,'text':l} for i,l in enumerate(lines) if 'error:' in l]
 save('ORIGINAL-FAILURE.json',{'raw_log':str(log),'bytes':len(lograw),'sha256':hashlib.sha256(lograw).hexdigest(),'errors':errors,'failed_argv':shlex.split(candidates[0]),'source_inputs':identities,'reused_without_reexecution':True})
 gen=O/'generator';gen.mkdir()
 ruby='/opt/homebrew/opt/ruby@3.3/bin/ruby'
 syntax=run([ruby,'-c',str(W/helper_name)]);save('RUBY-SYNTAX.json',syntax);assert syntax['exit_code']==0
 check=run([ruby,str(W/test_name),str(snap),str(gen),str(W/helper_name)],cwd=O,timeout=40)
 save('GENERATOR-COMMAND.json',check);assert check['exit_code']==0,check['stderr']
 source_before={f:digest(R/f) for f in inputs}
 view=O/'candidate-headers';(view/'glog').mkdir(parents=True)
 for n in ['log_severity.h','logging.h','raw_logging.h','stl_logging.h','vlog_is_on.h']:shutil.copyfile(snap/'Pods/glog/src/glog'/n,view/'glog'/n)
 shutil.copyfile(snap/'Pods/Target Support Files/glog/glog-umbrella.h',view/'glog-umbrella.h')
 shutil.copyfile(gen/'candidate.modulemap',view/'glog.modulemap')
 oldmap=str(R/'Pods/Headers/Public/glog/glog.modulemap');oldroot=str(R/'Pods/Headers/Public/glog')
 argv=shlex.split(candidates[0]);oldout=argv[argv.index('-o')+1];pcm=O/'glog.pcm'
 changes=[]
 for i,a in enumerate(argv):
  replacement= str(view/'glog.modulemap') if a==oldmap else str(view) if a==oldroot else str(pcm) if a==oldout else a
  if replacement!=a:changes.append({'index':i,'before':a,'after':replacement});argv[i]=replacement
 assert len([x for x in changes if x['before']==oldmap])==2 and len([x for x in changes if x['before']==oldroot])==1 and len([x for x in changes if x['before']==oldout])==1
 save('PCM-COMMAND.json',{'argv':argv,'cwd':str(O),'only_relocations':changes,'source_header_bytes_unchanged':True})
 env=os.environ.copy();env['DEVELOPER_DIR']='/Applications/Xcode_27.2.app/Contents/Developer';env['SDKROOT']='/Applications/Xcode_27.2.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/SDKs/iPhoneSimulator27.2.sdk';env['PYTHONDONTWRITEBYTECODE']='1'
 def native_run(name,args):
  global child
  start=time.monotonic()
  with (O/(name+'.stdout.log')).open('xb') as out,(O/(name+'.stderr.log')).open('xb') as err:
   child=subprocess.Popen(args,cwd=O,env=env,stdout=out,stderr=err,start_new_session=True)
   rec['child_pid']=child.pid;storage.atomic(lease,rec)
   while child.poll() is None:
    assert shutil.disk_usage(O).free>=4*1024**3,'OS_MARGIN_REACHED'
    if time.monotonic()-start>90:raise TimeoutError(name)
    time.sleep(.25)
  value={'argv':args,'exit_code':child.returncode,'elapsed_seconds':round(time.monotonic()-start,4),'stderr_sha256':digest(O/(name+'.stderr.log')),'stderr_bytes':(O/(name+'.stderr.log')).stat().st_size}
  save(name+'-RESULT.json',value);rec['child_pid']=None;storage.atomic(lease,rec)
  return value
 pcm_result=native_run('PCM',argv);assert pcm_result['exit_code']==0,(O/'PCM.stderr.log').read_text()
 assert pcm.is_file() and pcm.stat().st_size>0
 probe=O/'NAMESPACE-PROBE.mm';probe.write_text('#import "glog-umbrella.h"\nconstexpr int GLOG_INFO = -1;\nstatic_assert(GLOG_INFO == -1);\nstatic_assert(google::GLOG_INFO == 0 && google::GLOG_WARNING == 1 && google::GLOG_ERROR == 2 && google::GLOG_FATAL == 3);\nstatic_assert(sizeof(google::LogSeverity) == sizeof(int));\nvoid (*init_logging)(const char*) = &google::InitGoogleLogging;\nint (*set_vlog)(const char*, int) = &google::SetVLOGLevel;\nvoid original_logging_macros() { LOG(INFO) << "namespace check"; VLOG(1) << "vlog check"; }\n')
 cc1=[argv[i+1] for i,a in enumerate(argv[:-1]) if a=='-Xcc']
 cc1=[('-fsyntax-only' if a=='-emit-module' else str(probe) if a==str(view/'glog.modulemap') else a) for a in cc1 if a!='-fmodule-name=glog']
 clang=str(P(argv[0]).with_name('clang'))
 probe_argv=[clang,*cc1,'-fmodule-map-file='+str(view/'glog.modulemap'),'-fmodule-file=glog='+str(pcm)]
 save('NAMESPACE-COMMAND.json',{'argv':probe_argv,'probe_sha256':digest(probe),'scope':'Original module flags and cached prerequisites, syntax-only namespace/API/macro visibility, no link/runtime acceptance'})
 probe_result=native_run('NAMESPACE',probe_argv);assert probe_result['exit_code']==0,(O/'NAMESPACE.stderr.log').read_text()
 assert source_before=={f:digest(R/f) for f in inputs},'Consumer input changed'
 assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=R,text=True).strip()=='cfd745723ca6ed532b6c7b39e01c34c922bb42e1'
 save('RESULT.json',{'status':'PASS','finished':now(),'source_files':json.loads((O/'CANDIDATE-SOURCE.json').read_bytes()),'generator':json.loads((gen/'GENERATOR-RESULT.json').read_bytes()),'pcm':{**pcm_result,'sha256':digest(pcm),'bytes':pcm.stat().st_size},'namespace':probe_result,'original_failure_reused':True,'all_original_dependency_header_bytes_unchanged':True,'consumer_head_unchanged':True,'scope':'GLOG_ORIGINAL_GENERATOR_AND_EXACT_REQUIRED_27_2_PCM_DELTA_ONLY','full_app_acceptance':False,'link_binary_ownership_acceptance':False,'ui_acceptance':False})
 rc=0
except BaseException as e:
 save('FAILURE.json',{'at':now(),'error':type(e).__name__+': '+str(e),'traceback':traceback.format_exc()})
 if child is not None and child.poll() is None:
  os.killpg(child.pid,signal.SIGINT)
  try:child.wait(timeout=5)
  except subprocess.TimeoutExpired:os.killpg(child.pid,signal.SIGTERM);child.wait(timeout=5)
finally:
 rec.update(state='finished',finished=now(),exit_code=rc,child_pid=None,estimate_incremental_bytes=0,elapsed_seconds=round(time.monotonic()-t,4),free_bytes_after=shutil.disk_usage(W).free)
 if lease.exists():storage.atomic(lease,rec)
 save('LEASE-CLOSED.json',rec);lock.close()
 print(json.dumps({'exit_code':rc,'out':str(O),'lease':str(lease),'elapsed_seconds':rec['elapsed_seconds'],'failure':json.loads((O/'FAILURE.json').read_bytes()) if (O/'FAILURE.json').exists() else None}))
raise SystemExit(rc)
