#!/usr/bin/env python3
"""Freeze the single renderer readiness correction from the authenticated packet."""
from pathlib import Path
import argparse,datetime,gzip,hashlib,json,subprocess
def sha(b):return hashlib.sha256(b).hexdigest()
def main():
 a=argparse.ArgumentParser();a.add_argument('--root',type=Path,required=True);a.add_argument('--output',type=Path,required=True);o=a.parse_args()
 root=o.root.resolve();fixture=root/'Tests/HQ/unified-editors/plain-draft-handoff';old=fixture/'source-inputs-03';out=o.output.resolve()
 manifest=old/'INPUTS.json';assert sha(manifest.read_bytes())=='ea155542d06ea4e0fa311d14225ca864c1570290100a2a86ced8f55e2aadc2cd'
 packet=json.loads(manifest.read_text());assert packet['sdkPin']=='7162a75e0c8d5783959aac69b7e049fea2c61165' and len(packet['files'])==54
 assert not subprocess.check_output(['/usr/bin/git','diff','6d95260584e2d18fdef5a60237ec0afa3233b8ad','HEAD','--','Source'],cwd=root)
 newport=(fixture/'SDKViewportPorts.swift').read_bytes();changed=[];out.mkdir(parents=True,exist_ok=False)
 for f in packet['files']:
  stored=Path(f['storedPath']);path=Path(f['path']);assert not stored.is_absolute() and '..' not in stored.parts and not path.is_absolute() and '..' not in path.parts
  blob=(old/stored).read_bytes();assert len(blob)==f['storedBytes'] and sha(blob)==f['storedSHA256'];raw=gzip.decompress(blob);assert len(raw)==f['bytes'] and sha(raw)==f['sha256']
  if f['path'].startswith('original-source/candidate/'):
   original=f['path'].removeprefix('original-source/candidate/')
   assert subprocess.check_output(['/usr/bin/git','show','HEAD:'+original],cwd=root)==raw,original
  if f['path']=='sdk/SDKViewportPorts.swift':
   anchor=b'    public var isReadOnly = true\n';assert raw.count(anchor)==1
   assert newport==raw.replace(anchor,anchor+b'    public private(set) var isWaitingForText = false\n')
   raw=newport;blob=gzip.compress(raw,mtime=0);changed.append(f['path'])
   f.update(bytes=len(raw),sha256=sha(raw),storedBytes=len(blob),storedSHA256=sha(blob))
  target=out/stored;target.parent.mkdir(parents=True,exist_ok=True);target.write_bytes(blob)
 assert changed==['sdk/SDKViewportPorts.swift']
 packet.update(preparedAt=datetime.datetime.now(datetime.timezone.utc).isoformat(),candidateHEAD=subprocess.check_output(['/usr/bin/git','rev-parse','HEAD'],cwd=root,text=True).strip())
 packet['derivation']={'originalManifestSHA256':sha(manifest.read_bytes()),'changedRawInputs':changed,'method':'Exact prior authenticated source closure, unchanged original-source candidate bytes checked against current Git; only the renderer-port readiness declaration added. No SDK/product/assertion/flag change.'}
 (out/'INPUTS.json').write_text(json.dumps(packet,ensure_ascii=False,indent=2)+'\n')
 print(json.dumps({'manifest':str(out/'INPUTS.json'),'sha256':sha((out/'INPUTS.json').read_bytes()),'files':54,'changedRawInputs':changed}))
if __name__=='__main__':main()
