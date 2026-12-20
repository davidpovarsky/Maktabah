import yaml,sys,os,tempfile
sys.path.insert(0,'../meet-pnm-boundary-dec20/Meetings')
from server import pnm,store,upstream_broker
c=yaml.safe_load(open('config.yaml'))
cfg=dict(mode='private-staging',key=c['livekit_info']['api_key'],secret=c['livekit_info']['secret'],url='wss://localhost',origins=['https://localhost'],pnm=dict(origin='http://127.0.0.1:18080',key=c['client']['api_key'],secret=c['client']['secret'],studyOrigin='https://localhost'))
from server import broker
import threading,http.client,json
cfg.update(allowLocalhost=True,adminURL='http://127.0.0.1:7880')
cfg.update(origins=['https://localhost:18496'],url='wss://localhost:18496/pnm/livekit')
cfg['pnm']['studyOrigin']=cfg['origins'][0]
srv=broker.Server(('127.0.0.1',4318),cfg,'qa.sqlite3','qa-files')
with srv.store.db() as db:
 for n in range(4):
  with open('rights7/ticket-'+str(n),'w') as f:f.write(upstream_broker.issue_owner(db,srv.store.clock))
srv.serve_forever()
