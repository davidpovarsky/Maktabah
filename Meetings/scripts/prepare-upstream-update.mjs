import {execFileSync} from 'node:child_process';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
const ref=process.argv[2];
if(!ref || !/^[a-f0-9]{40}$/.test(ref))throw new Error('Supply one reviewed full upstream commit SHA');
const upstream=path.join(root,'upstream/livekit-meet');
const git=(...args)=>execFileSync('git',['-C',upstream,...args],{encoding:'utf8'}).trim();
if(git('status','--porcelain','--untracked-files=all'))throw new Error('Preserve current upstream changes before preparing an update');
const previous=JSON.parse(readFileSync(path.join(root,'upstream.lock.json'),'utf8'));
if(git('rev-parse','HEAD')!==previous.commit)throw new Error('Current checkout is not the recorded prior pin');
git('fetch','origin',ref);
const next=git('rev-parse',ref+'^{commit}');
console.log(execFileSync('git',['-C',upstream,'diff','--stat',previous.commit,next],{encoding:'utf8'}));
git('checkout','--detach',next);
const manifest={repository:previous.repository,commit:next,tree:git('rev-parse','HEAD^{tree}'),license:'Apache-2.0',files:{}};
for(const file of ['package.json','pnpm-lock.yaml','LICENSE']){
 manifest.files[file]=createHash('sha256').update(readFileSync(path.join(upstream,file))).digest('hex');
}
writeFileSync(path.join(root,'upstream.lock.json'),JSON.stringify(manifest,null,2)+'\n');
console.log(JSON.stringify({prepared:true,previous:previous.commit,candidate:next,releaseAccepted:false,next:'Review upstream diff and license. Run adapter, contract, browser and media gates. Commit pin only in an explicit update PR.'}));
