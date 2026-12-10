#!/usr/bin/env python3
import pathlib,subprocess,os,time,socket,secrets,urllib.request,json,base64,hmac,hashlib,tempfile
root=pathlib.Path(__file__).resolve().parent
logs=root/"evidence"/"native-cancel-e2e";logs.mkdir(parents=True,exist_ok=True)
bin=root/"bin"
def port(kind):
 with socket.socket(socket.AF_INET,kind) as s:
  s.bind(("127.0.0.1",0));return s.getsockname()[1]
http,tcp,udp=port(socket.SOCK_STREAM),port(socket.SOCK_STREAM),port(socket.SOCK_DGRAM)
key="pilot_"+secrets.token_hex(8);secret=secrets.token_hex(32);room="native-"+secrets.token_hex(4)
def b64(x):return base64.urlsafe_b64encode(x).rstrip(b"=")
def token(identity):
 now=int(time.time())
 body={"iss":key,"sub":identity,"nbf":now-5,"exp":now+600,"video":{"roomJoin":True,"room":room,"canPublish":True,"canSubscribe":True,"canPublishData":True}}
 raw=b".".join([b64(b'{"alg":"HS256","typ":"JWT"}'),b64(json.dumps(body,separators=(",",":")).encode())])
 return (raw+b"."+b64(hmac.new(secret.encode(),raw,hashlib.sha256).digest())).decode()
ta,tb=token("native-a"),token("native-b")
env=dict(os.environ,LIVEKIT_LEGACY_AUTH="1",LIVEKIT_URL=f"ws://127.0.0.1:{http}",LIVEKIT_API_KEY=key,LIVEKIT_API_SECRET=secret)
testenv=dict(os.environ,ITC_TEST_URL=f"ws://127.0.0.1:{http}",ITC_TEST_TOKEN_A=ta,ITC_TEST_TOKEN_B=tb)
def redact(s):
 for v in [secret,ta,tb]:s=s.replace(v,"[redacted]")
 return s
procs=[];handles=[]
def launch(name,cmd,e=None):
 f=(logs/(name+".log")).open("w");handles.append(f)
 p=subprocess.Popen(cmd,stdout=f,stderr=subprocess.STDOUT,env=e,start_new_session=True);procs.append(p);return p
rc=1
with tempfile.TemporaryDirectory(prefix="itc-native-") as td:
 cfg=pathlib.Path(td)/"config.yaml"
 cfg.write_text(f'port: {http}\nbind_addresses: ["127.0.0.1"]\nrtc:\n  tcp_port: {tcp}\n  udp_port: {udp}\n  node_ip: 127.0.0.1\n  use_external_ip: false\nkeys:\n  {key}: {secret}\nlogging:\n  level: info\n');cfg.chmod(0o600)
 try:
  server=launch("server",[str(bin/"livekit-server"),"--config",str(cfg)])
  for _ in range(40):
   if server.poll() is not None:raise RuntimeError("server exit")
   try:
    with urllib.request.urlopen(f"http://127.0.0.1:{http}/",timeout=.5) as resp:
     if resp.status==200:break
   except Exception:time.sleep(.2)
  else:raise RuntimeError("health timeout")
  publisher=launch("publisher",[str(bin/"lk"),"room","join","--identity","demo-publisher","--publish-demo",room],env)
  time.sleep(2)
  with (logs/"swift-native-test.log").open("w") as f:
   result=subprocess.run(["/usr/bin/swift","test","--scratch-path",str(root/".build"),"-j","2","--filter","NativeRoomTests.testCancelInFlightJoinDrainsOriginalRoom"],cwd=root,env=testenv,stdout=f,stderr=subprocess.STDOUT,timeout=65)
  rc=result.returncode
 finally:
  for p in reversed(procs):
   if p.poll() is None:
    p.terminate()
    try:p.wait(timeout=3)
    except subprocess.TimeoutExpired:p.kill();p.wait()
  for f in handles:f.close()
  for f in logs.glob("*.log"):
   f.write_text(redact(f.read_text(errors="replace")))
  (logs/"exit-code.txt").write_text(str(rc)+"\n")
  if (logs/"swift-native-test.log").exists():print("\n".join((logs/"swift-native-test.log").read_text().splitlines()[-55:]))
  print("NATIVE_TEST_EXIT",rc,"PROCESSES_STOPPED",all(p.poll() is not None for p in procs))
raise SystemExit(rc)
