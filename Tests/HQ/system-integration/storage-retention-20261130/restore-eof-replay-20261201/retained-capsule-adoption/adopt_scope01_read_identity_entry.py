import hashlib,os,pathlib,subprocess,sys
code=pathlib.Path("/Users/m1/builds/otzaria-system-integration-20261130/verification/storage-20261130/legacy-products-01-controller-20261130/code-gc-durable-895164a2")
pins={"controller.py":"895164a2f577af636d36a290a717e912f5da9bb965139ecd8c7a42b90bb5fcd0","gc_archive_transport.py":"4f8b1a8e275681424c2fde00a57a7b8287aa2f19622f934c7568b3ea1015c586","gc_cipher_durability.py":"cc07744de64dc2d97b39485e63316c96ab6297fe22f84d701a97c9199f4c237b","native_metadata.py":"4560cb655f892cae8327f60f6e5e01f7f32ec340b7c3f79d00fa305d7a68f3d4","stream_control.py":"3b809d6a568fb513fbe20f056b98eda79a0f39a66522a970c851d009a0b3ace5"}
assert os.getuid()==501 and code.resolve(strict=True)==code and all(not p.is_symlink() for p in [code,*code.parents])
pins['adopt_existing_capsule_v3.py']='c5d42e0c8d6dadd64444d6a04cefac871bdfd8c2fcdd13b73d4866e2e58bf8d2'
for name,digest in pins.items():
 p=code/name;assert not p.is_symlink() and hashlib.sha256(p.read_bytes()).hexdigest()==digest
df=subprocess.run(["/bin/df","-k","/System/Volumes/Data"],capture_output=True,text=True,check=True,timeout=10)
assert int(df.stdout.splitlines()[-1].split()[3])*1024>=2*1024**3+1024**2
assert len(sys.argv)==2
os.execv("/usr/bin/python3",["/usr/bin/python3","-B",str(code/"adopt_existing_capsule_v3.py"),sys.argv[1]])
