import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
const pin=JSON.parse(readFileSync(path.join(root,'upstream.lock.json'),'utf8'));
const dir=path.join(root,'upstream/livekit-meet');
const git=(...a)=>execFileSync('git',['-C',dir,...a],{encoding:'utf8'}).trim();
if(git('rev-parse','HEAD')!==pin.commit || git('rev-parse','HEAD^{tree}')!==pin.tree)throw Error('Upstream pin mismatch');
if(git('status','--porcelain','--untracked-files=all'))throw Error('Upstream checkout has local changes');
for(const [f,sha] of Object.entries(pin.files)){
  if(createHash('sha256').update(readFileSync(path.join(dir,f))).digest('hex')!==sha)throw Error('Upstream file changed: '+f);
}
console.log(JSON.stringify({upstream:pin.repository,commit:pin.commit,tree:pin.tree,pristine:true}));
