import pathlib,json,hashlib
root=pathlib.Path(__file__).resolve().parents[1]
records={}
for group in (root/'node_modules/.pnpm').iterdir():
 modules=group/'node_modules'
 if not modules.is_dir():continue
 candidates=[]
 for child in modules.iterdir():
  if child.name.startswith('@') and child.is_dir():candidates.extend(child.iterdir())
  else:candidates.append(child)
 for package in candidates:
  metadata=package/'package.json'
  if not metadata.is_file():continue
  d=json.loads(metadata.read_text())
  key=(d.get('name'),d.get('version'))
  if None in key or key in records:continue
  files=[]
  for f in package.iterdir():
   if f.is_file() and f.name.lower().startswith(('license','licence','copying','notice')):
    files.append({'file':f.name,'sha256':hashlib.sha256(f.read_bytes()).hexdigest()})
  records[key]={'name':key[0],'version':key[1],'license':d.get('license','UNKNOWN'),'repository':d.get('repository'),'licenseFiles':files}
inventory={'scope':'resolved npm install (includes development and platform packages)','source':'pnpm-lock.yaml and installed package metadata','components':sorted(records.values(),key=lambda v:(v['name'],v['version']))}
(root/'docs/dependency-inventory.json').write_text(json.dumps(inventory,ensure_ascii=False,indent=2)+'\n')
unknown=[v['name']+'@'+v['version'] for v in records.values() if v['license']=='UNKNOWN']
print(json.dumps({'components':len(records),'unknownLicenseMetadata':unknown,'file':'docs/dependency-inventory.json'}))
