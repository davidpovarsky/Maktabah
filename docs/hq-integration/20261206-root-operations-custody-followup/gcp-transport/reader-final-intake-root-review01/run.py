import pathlib,json,hashlib
root=pathlib.Path('/Users/m1/builds/otz-study-original-provider-derivation-e4c21e0a/source')
out={}
for name in ['HANDOFF.md','FINAL-SOURCE-BINDINGS.json']:
 p=root/'docs/hq-integration/20261206-original-provider-derivation'/name
 b=p.read_bytes();out[name]={'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'text':b.decode()}
print(json.dumps(out))
