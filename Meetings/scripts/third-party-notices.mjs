// Writes the licence texts of every production package that reaches the browser or our server,
// and stops the build when a package has a licence nobody has reviewed.
// Usage: node scripts/third-party-notices.mjs <project folder> <output file>
import {execFileSync} from 'node:child_process';
import {mkdirSync,readFileSync,readdirSync,writeFileSync} from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const free=['MIT','ISC','0BSD','BSD-2-Clause','BSD-3-Clause','Apache-2.0','CC0-1.0','Unlicense','Zlib','OFL-1.1',
  'MPL-2.0','CC-BY-4.0'];
// Reviewed one by one: the reason is in docs/LICENSES.md.
const reviewed={
  '@img/sharp-libvips-linux-x64':'LGPL-3.0-or-later','@img/sharp-libvips-linuxmusl-x64':'LGPL-3.0-or-later',
  khroma:'Unknown',
};
/** "A OR B" needs one free choice, "A AND B" needs all of them. */
export function isFree(expression){
  const text=expression.replace(/[()]/g,'');
  return text.split(' OR ').some(choice=>choice.split(' AND ').every(part=>free.includes(part.trim())));
}
export function unreviewed(packages){
  return packages.filter(p=>!isFree(p.license) && reviewed[p.name]!==p.license);
}
function notices(folder){
  return readdirSync(folder,{withFileTypes:true})
    .filter(file=>file.isFile() && /^(licen[cs]e|copying|notice|copyright|unlicense)/i.test(file.name))
    .map(file=>readFileSync(path.join(folder,file.name),'utf8').trim());
}
function main([project,output]){
  const listed=JSON.parse(execFileSync('pnpm',['licenses','list','--prod','--json'],{cwd:project,encoding:'utf8',maxBuffer:64<<20}));
  const packages=Object.entries(listed).flatMap(([license,items])=>items.map(item=>({...item,license})))
    .sort((a,b)=>a.name.localeCompare(b.name));
  const unknown=unreviewed(packages);
  if(!packages.length || unknown.length)
    throw new Error('Licence not reviewed, see docs/LICENSES.md: '+(unknown.map(p=>p.name+' ('+p.license+')').join(', ')||'no packages found'));
  const texts=new Map(),missing=[];
  for(const item of packages){
    const name=`${item.name} ${item.versions.join(', ')} (${item.license==='Unknown'?'MIT':item.license})`;
    const found=[...new Set(item.paths.flatMap(notices))];
    if(!found.length)missing.push(name+(item.homepage?' '+item.homepage:''));
    for(const text of found)texts.set(text,[...(texts.get(text)??[]),name]);
  }
  const assets=readFileSync(new URL('../docs/asset-notices.txt',import.meta.url),'utf8').trim();
  const rule='\n\n'+'='.repeat(78)+'\n\n';
  mkdirSync(path.dirname(output),{recursive:true});
  writeFileSync(output,['Open source components used by iTorah Meetings',assets,
    ...[...texts].map(([text,names])=>names.join('\n')+'\n\n'+text),
    'These packages name their licence but do not include its text:\n\n'+missing.join('\n')].join(rule)+'\n');
  console.log(`${packages.length} packages, ${texts.size} licence texts, ${missing.length} without a text`);
}
if(process.argv[1]===fileURLToPath(import.meta.url))main(process.argv.slice(2));
