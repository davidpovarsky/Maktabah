"""Offline inventory from retained package manifests, lockfiles, Go build info and FreeType."""
import csv, ctypes as c, hashlib, json, re, sys
from pathlib import Path
import yaml

base=Path(sys.argv[1]).resolve()
root=base/'meet-b-20261220'
client=root/'sync'
dist=root/'sync-denial-dist'
private=base/'meet-pnm-boundary-private'
server=base/'meet-pnm-server-dec20'
protocol=base/'meet-pnm-protocol-dec20'
home=Path(__file__).resolve().parent
unknown='NOASSERTION'
def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest() if p.is_file() else unknown
def emit(name, header, rows):
    with (home/name).open('w',newline='') as out:
        writer=csv.writer(out,delimiter='\t',lineterminator='\n')
        writer.writerow(header.split())
        for row in sorted(rows):
            assert not any('\n' in str(v) or '\t' in str(v) for v in row)
            writer.writerow(row)
def ident(p):
    o=json.loads(p.read_text())
    value=o.get('license',unknown)
    if isinstance(value,dict): value=value.get('type',unknown)
    if value == unknown and o.get('name') == 'fuzzy' and o.get('version') == '0.1.3':
        assert (p.parent/'LICENSE-MIT').is_file()
        value='MIT'
    if value == unknown and o.get('name') == 'khroma' and o.get('version') == '2.1.0':
        assert (p.parent/'license').read_text().startswith('The MIT License (MIT)')
        value='MIT'
    return o.get('name'),o.get('version'),str(value)

assert sha(dist/'index.html')=='8b56a1fa5dac77be9d50c8721b308ab360255d0815c00a93f96e182b1f0dcf31'
installed={}
for layer,folder in [('pnm',client),('next-standalone',private/'web')]:
    for pattern in ('*/node_modules/*/package.json','*/node_modules/@*/*/package.json'):
        for manifest in (folder/'node_modules/.pnpm').glob(pattern):
            if manifest.parent.is_symlink(): continue
            name,version,license_id=ident(manifest)
            if not name or not version: continue
            notices=sorted(f.name+':'+sha(f) for f in manifest.parent.iterdir() if f.is_file() and re.match('^(licen[cs]e|copying|notice)([.-]|$)',f.name,re.I))
            installed[layer,name+'@'+version]=(license_id,sha(manifest),','.join(notices) or unknown)
packages=[]
for layer,file in [('pnm',client/'pnpm-lock.yaml'),('next-standalone',home.parents[2]/'pnpm-lock.yaml')]:
    lock=yaml.safe_load(file.read_text())
    snapshots=lock['snapshots']
    seen=set()
    def visit(o):
        for kind in ('dependencies','optionalDependencies'):
            for name,v in o.get(kind,{}).items():
                v=v['version'] if isinstance(v,dict) else v
                if v.startswith('link:'):
                    continue
                k=name+'@'+v
                if k not in snapshots: k=v
                if k not in snapshots:
                    print('Unresolved',name);continue
                if k in seen: continue
                seen.add(k)
                visit(snapshots[k])
    for importer in lock['importers'].values(): visit(importer)
    runtime={k.split('(')[0] for k in seen}
    for k,v in lock['packages'].items():
        if layer!='pnm' and (layer,k) not in installed: continue
        packages.append((layer,k,'prod-or-optional' if k in runtime else 'other-lock',*installed.get((layer,k),(unknown,unknown,unknown)),v.get('resolution',{}).get('integrity',unknown)))
    for l,k in installed:
        if l==layer and k not in lock['packages']:
            packages.append((l,k,'outside-lock',*installed[l,k],unknown))
emit('npm.tsv','scope name@version lock_graph declared_license package_json_sha256 notice_file_sha256 integrity',packages)

go=[]
for exe,file in [('pnm',private/'plugnmeet-server'),('livekit',Path('/opt/itorah-communication-staging/livekit-server')),('nats',private/'nats-server')]:
    buf=file.read_bytes()
    blobs=re.findall(rb'(?:^|\n)dep\t([A-Za-z0-9._~/-]+)\t([^\t\n]+)\t([^\n]*)',buf)
    for dep,version,h in sorted(set(blobs)):
        mod=dep.decode()
        go.append((exe,mod,version.decode(),h.decode() or unknown,'MIT' if mod=='github.com/mynaparrot/plugnmeet-protocol' and version==b'v1.6.3' else unknown))
emit('go-linked.tsv','binary module version go_sum local_license',go)
files={'pnm-server':private/'plugnmeet-server','nats-server':private/'nats-server','redis-server':private/'redis-server','livekit-server':Path('/opt/itorah-communication-staging/livekit-server'),'Microsoft.Speech.core':private/'libMicrosoft.CognitiveServices.Speech.core.so','pnm-lock':client/'pnpm-lock.yaml','pnm-client-LICENSE':client/'LICENSE','pnm-server-LICENSE':server/'LICENSE','pnm-go.mod':server/'go.mod','pnm-go.sum':server/'go.sum','protocol-LICENSE':protocol/'LICENSE','meetings-lock':home.parents[2]/'pnpm-lock.yaml','next-build-id':private/'web/apps/meetings/.next/BUILD_ID'}
for artifact,path in [('node',Path('/opt/nodejs/bin/node')),('python3',Path('/usr/bin/python3')),('nginx',private/'deps/usr/sbin/nginx'),('mariadbd',private/'deps/usr/sbin/mariadbd'),('pnm-client-stock-lock',root/'client/pnpm-lock.yaml')]:
    files[artifact]=path
for name in ['libsqlite3-0','python3-jwt','python3-yaml','python3.12']:
    files[name+'.copyright']=Path('/usr/share/doc')/name/'copyright'
for f in (base/'meet-pnm-private-dec20').glob('*.deb'):
    files[f.name]=f
    name=f.name.split('_')[0]
    files[name+'.copyright']=private/'deps/usr/share/doc'/name/'copyright'
emit('deployment.tsv','artifact sha256',[(k,sha(f)) for k,f in files.items()])

class Name(c.Structure):
    _fields_=[('platform',c.c_ushort),('encoding',c.c_ushort),('language',c.c_ushort),('id',c.c_ushort),('bytes',c.c_void_p),('length',c.c_uint)]
ft=c.CDLL('libfreetype.so.6')
library=c.c_void_p()
assert ft.FT_Init_FreeType(c.byref(library))==0
fontrows=set()
def names(f):
    face=c.c_void_p()
    if ft.FT_New_Face(library,bytes(f),0,c.byref(face)):
        fontrows.add((f.name,'unreadable',unknown)); return
    for i in range(ft.FT_Get_Sfnt_Name_Count(face)):
        n=Name()
        if ft.FT_Get_Sfnt_Name(face,i,c.byref(n)) or n.id not in (0,1,5,13,14):continue
        text=c.string_at(n.bytes,n.length).decode('utf-16-be' if n.platform in (0,3) else 'mac_roman','replace')
        fontrows.add((f.name,str(n.id),' '.join(text.split()) or unknown))
    ft.FT_Done_Face(face)

assets=[]
for f in dist.rglob('*'):
    if not f.is_file(): continue
    key=f.relative_to(dist).as_posix()
    digest=sha(f)
    if f.suffix in ('.woff','.woff2','.ttf'): names(f)
    source='build-output'
    for origin,path in [('PNM',client/'src'/key),('Twilio-3.2.1',client/'node_modules/@twilio/video-processors/dist/build'/f.name),('sapphi-red-0.4.1',client/'node_modules/@sapphi-red/web-noise-suppressor/dist'/f.name),('PNM',client/key)]:
        if sha(path)==digest:
            source=origin
            if origin.startswith('Twilio'): break
    ref={'gtcrn-worklet.js':'dist/gtcrn/workletProcessor.js','workletProcessor.js.map':'dist/gtcrn/workletProcessor.js.map','web-noise-suppressor-LICENSE.txt':'LICENSE'}.get(f.name)
    if ref and sha(client/'node_modules/@sapphi-red/web-noise-suppressor'/ref)==digest:
        source='sapphi-red-0.4.1'
    assets.append((key,digest,source))
emit('client-files.tsv','relative_path sha256 matched_local_bytes',assets)
emit('fonts.tsv','font sfnt_name_id value',fontrows)
