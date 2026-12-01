import hashlib,os,pathlib,subprocess,sys
code=pathlib.Path("/Users/m1/builds/otzaria-system-integration-20261130/verification/storage-20261130/legacy-products-01-controller-20261130/code-restore-replay-e62b3ea0")
pins={"replay_existing_products.py":"e62b3ea0513231a4d15a7f315ebcf524304ca560f84cfa505eaab38ebc3284f3","restore_stream.py":"4b64937994bfc66960961d0fa1cb3a57288de509cd68f6f8be444d5a81e9f6e2","REPLAY_PLAN.json":"faff834a7f60df569993e0560ba52f6094ac2fbdf7211aede5b587751c6bb081"}
assert os.getuid()==501 and code.resolve(strict=True)==code and all(not p.is_symlink() for p in [code,*code.parents])
for name,digest in pins.items():
 p=code/name;assert not p.is_symlink() and hashlib.sha256(p.read_bytes()).hexdigest()==digest
df=subprocess.run(["/bin/df","-k","/System/Volumes/Data"],capture_output=True,text=True,check=True,timeout=10)
assert int(df.stdout.splitlines()[-1].split()[3])*1024>=2*1024**3+16*1024**2
os.execv("/usr/bin/python3",["/usr/bin/python3","-B",str(code/"replay_existing_products.py"),str(code/"REPLAY_PLAN.json"),pins["REPLAY_PLAN.json"]])
