#!/usr/bin/env python3
import argparse,pathlib,shutil,subprocess,json,time,hashlib,xml.etree.ElementTree as E,sys
P=pathlib.Path
p=argparse.ArgumentParser();p.add_argument('--source',type=P,required=True);p.add_argument('--output',type=P,required=True);a=p.parse_args()
if a.output.exists():raise SystemExit('Preserve previous evidence: output already exists')
a.output.mkdir(parents=True);out=a.output.resolve();w=a.source.resolve();start=time.monotonic()
source=w/'Source/Otzaria/Actions';target=out/'Source/Otzaria/Actions';target.parent.mkdir(parents=True)
shutil.copytree(source,target,ignore=shutil.ignore_patterns('.build','.swiftpm'))
fixture_rel='docs/hq-actions-bridge/embedded-handler-fixtures.json'
fixture=out/fixture_rel;fixture.parent.mkdir(parents=True,exist_ok=True)
fixture.write_bytes(subprocess.check_output(['git','-c','gc.auto=0','-c','maintenance.auto=false','show','HEAD:'+fixture_rel],cwd=w))
inventory=[{'path':str(f.relative_to(target)),'bytes':f.stat().st_size,'sha256':hashlib.sha256(f.read_bytes()).hexdigest()} for f in sorted(target.rglob('*')) if f.is_file()]
swift='/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swift'
cmd=[swift,'test','--package-path',str(target),'--scratch-path',str(out/'build'),'-j','1','--filter','OfflinePackageCancellationTests|OfflinePackageObservationTests|WireSecurityTests|BackendSemanticsTests|CatalogActionResolverTests','--xunit-output',str(out/'tests.xml')]
report={'source_head':subprocess.check_output(['git','-c','gc.auto=0','-c','maintenance.auto=false','rev-parse','HEAD'],cwd=w,text=True).strip(),'inventory':inventory,'argv':cmd,'compiler_version':subprocess.check_output([swift,'--version'],text=True),'compiler_sha256':hashlib.sha256(P(swift).read_bytes()).hexdigest(),'runner_sha256':hashlib.sha256(P(__file__).read_bytes()).hexdigest(),'external_fixture':{'path':fixture_rel,'sha256':hashlib.sha256(fixture.read_bytes()).hexdigest()},'scope':'Focused complete original ActionCore package tests; source ports, not native Apple integration'}
(out/'INPUTS.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
shutil.copyfile(__file__,out/'ACTUAL_RUNNER.py')
try:
 with (out/'tests.log').open('w') as f:r=subprocess.run(cmd,stdout=f,stderr=subprocess.STDOUT,timeout=600)
 report={'exit':r.returncode,'status':'PASS' if r.returncode==0 else 'CHECK_FAILED','elapsed_seconds':time.monotonic()-start}
 if (out/'tests.xml').exists():
  tree=E.parse(out/'tests.xml');cases=tree.findall('.//testcase')
  report.update(tests=len(cases),failed=sum(1 for c in cases if c.find('failure') is not None or c.find('error') is not None),junit_sha256=hashlib.sha256((out/'tests.xml').read_bytes()).hexdigest())
except Exception as e:report={'status':'ERROR','error':str(e),'elapsed_seconds':time.monotonic()-start}
(out/'RESULT.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report));sys.exit(0 if report['status']=='PASS' else 1)
