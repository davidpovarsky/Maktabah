"""Run out of process in an isolated lo-only namespace with no real services."""
import http.client
import os
import pathlib
import socket
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from test_runtime_admission import RuntimeAdmission
from broker import Server


class Upstream(BaseHTTPRequestHandler):
    def log_message(self,*args): pass
    def do_GET(self):
        self.send_response(204)
        self.end_headers()
    do_POST=do_GET


def exercise(nginx):
    if os.getuid()==0 or socket.if_nameindex()!=[(1,'lo')]:
        raise RuntimeError("A private loopback-only namespace and nonroot account are required")
    case=RuntimeAdmission()
    case.setUp()
    root=case.base
    snippets=pathlib.Path(__file__).resolve().parents[2]/"adapters/pnm"
    conf=root/"nginx.conf"
    conf.write_text(f"""daemon off;
pid nginx.pid;
error_log stderr crit;
events {{}}
http {{
 access_log off;
 client_body_temp_path body;
 proxy_temp_path proxy;
 fastcgi_temp_path fastcgi;
 scgi_temp_path scgi;
 uwsgi_temp_path uwsgi;
 server {{
   listen 127.0.0.1:18321;
   include {snippets}/native-rtc.nginx.conf;
   include {snippets}/staging.nginx.conf;
 }}
}}""")
    servers=[Server(("127.0.0.1",4318),case.store.settings,case.base/"state.sqlite3",
                     case.base/"files",clock=lambda:case.time)]
    servers.extend(ThreadingHTTPServer(("127.0.0.1",port),Upstream) for port in [7880,18080,4332])
    for server in servers:threading.Thread(target=server.serve_forever,daemon=True).start()
    proc=subprocess.Popen([nginx,"-p",str(root),"-c",str(conf)])
    try:
        time.sleep(.35)
        paths=[("/rtc/v1?access_token="+case.media,{}),("/rtc",{"Authorization":"Bearer "+case.media}),
               ("/pnm/api/polls/listPolls",{"Authorization":case.web}),
               ("/pnm/api/uploadedFileMerge",{"Authorization":case.web})]
        for expected in [204,403]:
            if expected==403:case.store.member_action(case.ht,case.room,case.identity,"remove",{})
            for path,headers in paths:
                conn=http.client.HTTPConnection("127.0.0.1",18321,timeout=3)
                conn.request("POST" if path.endswith("Merge") else "GET",path,headers=headers)
                result=conn.getresponse()
                print(path.split("?")[0],result.status)
                if result.status!=expected:raise AssertionError(result.status)
                conn.close()
    finally:
        proc.terminate()
        proc.wait(timeout=4)
        for server in servers:
            server.shutdown()
            server.server_close()
        case.tearDown()


if __name__=="__main__":
    exercise(sys.argv[1])
