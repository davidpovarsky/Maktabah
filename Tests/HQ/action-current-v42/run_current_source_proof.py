#!/usr/bin/env python3
"""Compile complete current ActionCore against an isolated read-only production source port."""
import argparse,datetime,hashlib,json,os,pathlib,shutil,subprocess,time,sys
P=pathlib.Path
def digest(p):return hashlib.sha256(P(p).read_bytes()).hexdigest()
def stamp(p):
 s=P(p).stat();return dict(device=s.st_dev,inode=s.st_ino,size=s.st_size,mtime_ns=s.st_mtime_ns,ctime_ns=s.st_ctime_ns)
def write(p,o):P(p).write_text(json.dumps(o,ensure_ascii=False,indent=2,sort_keys=True)+'\n')
a=argparse.ArgumentParser()
a.add_argument('--source',type=P,required=True);a.add_argument('--database',type=P,required=True);a.add_argument('--output',type=P,required=True)
a.add_argument('--head-only',action='store_true')
a=a.parse_args();w=a.source.resolve();out=a.output.resolve()
if out.exists():raise SystemExit('Output must not already exist; preserve all prior attempts')
out.mkdir(parents=True);start=time.monotonic()
git=['git','-c','gc.auto=0','-c','maintenance.auto=false']
def show(path):return subprocess.check_output(git+['show','HEAD:'+path],cwd=w)
head=subprocess.check_output(git+['rev-parse','HEAD'],cwd=w,text=True).strip()
compiler=P('/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swift')
original=out/'OriginalActions';original.mkdir()
inventory=[]
tree=subprocess.check_output(git+['ls-tree','-rz','HEAD','Source/Otzaria/Actions'],cwd=w)
for row in tree.split(b'\0'):
 if not row:continue
 meta,path=row.split(b'\t',1);mode,typ,blob=meta.decode().split();rel=path.decode()
 if typ!='blob' or not (rel.endswith('.swift') or '/Resources/' in rel):continue
 source=w/rel
 data=show(rel) if a.head_only else (source.read_bytes() if source.exists() else show(rel))
 # Record actual candidate bytes and original Git binding. An intentional working
 # tree source patch is distinguished from the HEAD blob, never called unchanged.
 actual_blob=hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()
 dst=original/P(rel).relative_to('Source/Otzaria/Actions');dst.parent.mkdir(parents=True,exist_ok=True);dst.write_bytes(data)
 inventory.append(dict(path=rel,head_blob=blob,actual_blob=actual_blob,bytes=len(data),sha256=hashlib.sha256(data).hexdigest(),unchanged_from_head=actual_blob==blob))
target=out/'Sources/CurrentCorpusSourceProof';target.mkdir(parents=True)
for rel in ['Source/Core/Database/SQLiteDatabase.swift','Tests/HQ/sqlite/UnusedZstdBoundary.swift']:
 data=show(rel);dst=target/P(rel).name;dst.write_bytes(data)
 inventory.append(dict(path=rel,bytes=len(data),sha256=hashlib.sha256(data).hexdigest(),source='complete HEAD file'))
adapter_rel='Source/Otzaria/Compatibility/OtzariaGenericBackendAdapter.swift'
adapter=show(adapter_rel);adapter_text=adapter.decode()
begin=adapter_text.index('    func normalizedLocator(for input:')
end=adapter_text.index('    func tableOfContents',begin)
decl=adapter_text[begin:end]
prefix='import Foundation\nstruct OriginalOtzariaReferenceParser {\n';suffix='}\n'
projection=target/'OriginalOtzariaReferenceParser.swift';projection.write_text(prefix+decl+suffix)
original_adapter=out/'OriginalOtzariaGenericBackendAdapter.swift';original_adapter.write_bytes(adapter)
inventory.append(dict(path=adapter_rel,bytes=len(adapter),sha256=hashlib.sha256(adapter).hexdigest(),projection=projection.name,projection_sha256=digest(projection),start_character=begin,end_character=end,prefix=prefix,suffix=suffix,scope='complete original numeric normalizer declaration; transport types declared in fixture'))
fixture=w/'Tests/HQ/action-current-v42/CurrentCorpusSourceProof.swift';shutil.copyfile(fixture,target/fixture.name)
module=out/'Sources/SQLite3';module.mkdir()
(module/'module.modulemap').write_text('module SQLite3 [system] { header "/usr/include/sqlite3.h" link "sqlite3" export * }\n')
(out/'Package.swift').write_text('''// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "CurrentCorpusSourceProof", dependencies: [.package(path: "OriginalActions")], targets: [
.systemLibrary(name: "SQLite3"),
.executableTarget(name: "CurrentCorpusSourceProof", dependencies: [.product(name: "OtzariaActionCore", package: "OriginalActions"), "SQLite3"])
], swiftLanguageModes: [.v6])
''')
shutil.copyfile(__file__,out/'ACTUAL_RUNNER.py')
before=stamp(a.database)
provenance=dict(head_only=a.head_only,source_head=head,source_inventory=inventory,fixture_sha256=digest(fixture),runner_sha256=digest(__file__),
 compiler=str(compiler),compiler_sha256=digest(compiler),compiler_version=subprocess.check_output([str(compiler),'--version'],text=True),
 database=str(a.database.resolve()),database_identity_before=before,
 source_database_sha256='a4a5806e8812049072409442e0a6d9cad97e53036659bdd5ddbbaf02fe3059e9',
 source_database_digest_scope='existing original acquisition, no repeated full hash',
 began_utc=datetime.datetime.now(datetime.timezone.utc).isoformat())
argv=[str(compiler),'build','-c','release','--product','CurrentCorpusSourceProof','-j','1','-Xswiftc','-strict-concurrency=complete']
provenance['build_argv']=argv;write(out/'INPUTS.json',provenance)
result=dict(scope='native original Core resolver component with explicit read-only SQLite source port, not Apple UI',source_head=head)
try:
 with (out/'build.log').open('w') as log:
  p=subprocess.run(argv,cwd=out,stdout=log,stderr=subprocess.STDOUT,timeout=360)
 result['build_exit']=p.returncode
 if p.returncode:result['status']='COMPILE_FAILED'
 else:
  binary=out/'.build/release/CurrentCorpusSourceProof'
  result.update(binary=str(binary.resolve()),binary_sha256=digest(binary),binary_bytes=binary.stat().st_size)
  run=[str(binary),str(a.database.resolve()),str(out/'CASES.json')];result['run_argv']=run
  write(out/'EXECUTION.json',result)
  with (out/'stdout.log').open('w') as stdout,(out/'stderr.log').open('w') as stderr:
   p=subprocess.run(run,cwd=out,stdout=stdout,stderr=stderr,timeout=120)
  result['run_exit']=p.returncode;result['status']='PASS' if p.returncode==0 else 'CHECK_FAILED'
  if (out/'CASES.json').exists():
   cases=json.loads((out/'CASES.json').read_text());result.update(passed=cases['passed'],failed=cases['failed'],cases_sha256=digest(out/'CASES.json'))
except Exception as e:result.update(status='ERROR',error=str(e))
result.update(elapsed_seconds=time.monotonic()-start,database_identity_after=stamp(a.database),database_unchanged=before==stamp(a.database))
if not result['database_unchanged']:result['status']='SOURCE_CHANGED'
write(out/'RESULT.json',result)
print(json.dumps(result,ensure_ascii=False))
sys.exit(0 if result['status']=='PASS' else 1)
