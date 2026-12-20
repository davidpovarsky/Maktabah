from pathlib import Path
import json,re,shutil
home=Path(__file__).resolve().parent
root=Path('src')
shutil.copyfile(home/'transport.ts',root/'helpers/itorah.ts')
def flat(o,p=''):
 return {k:v for a,b in o.items() for k,v in (flat(b,p+a+'.') if isinstance(b,dict) else {p+a:b}).items()}
loc=root/'assets/locales'
hp=loc/'he-IL/translation.json'
he=json.loads(hp.read_text())
en=flat(json.loads((loc/'en/translation.json').read_text()))
updates=json.loads((home/'he-IL.json').read_text())
assert set(en)-set(flat(he))==set(updates)
for key,value in updates.items():
 assert sorted(re.findall(r'{{.*?}}',value))==sorted(re.findall(r'{{.*?}}',en[key]))
 *parts,last=key.split('.')
 obj=he
 for part in parts:obj=obj.setdefault(part,{})
 obj[last]=value
hp.write_text(json.dumps(he,ensure_ascii=False,indent=2)+'\n')
