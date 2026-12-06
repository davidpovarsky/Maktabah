import pathlib,subprocess,json,time,os
root=pathlib.Path(__file__).resolve().parent
started=time.time()
status={"status":"RUNNING","started":started,"command":["python3",str(root/"run-full-v40.py"),"--run-only"]}
(root/"SUPERVISOR.json").write_text(json.dumps(status,indent=2)+"\n")
with (root/"runtime-supervisor.log").open("w") as log:
 run=subprocess.Popen(status["command"],cwd=root,stdout=log,stderr=subprocess.STDOUT)
 status["runnerPID"]=run.pid
 (root/"SUPERVISOR.json").write_text(json.dumps(status,indent=2)+"\n")
 code=run.wait()
status.update({"status":"PASS" if code==0 else "FAILED","exit":code,"seconds":time.time()-started,"finished":time.time()})
stat=os.statvfs(root);status["freeBytes"]=stat.f_bavail*stat.f_frsize
(root/"SUPERVISOR.json").write_text(json.dumps(status,indent=2)+"\n")
