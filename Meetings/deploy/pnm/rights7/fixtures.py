from pathlib import Path
import os,json,http.client,ssl,sys
os.umask(0o077)
root=Path('rights7')
suffix=sys.argv[1]
assert suffix in ('0','1','2','3')
paths=[root/('qa-'+kind+suffix+'.json') for kind in ('host','guest')]
assert not any(p.exists() for p in paths)
origin='https://localhost:18496'
def call(path,body,token=None):
 c=http.client.HTTPSConnection('localhost',18496,context=ssl.create_default_context(cafile='cert.pem'),timeout=15)
 headers={'Content-Type':'application/json','Origin':origin}
 if token:headers['Authorization']='Bearer '+token
 c.request('POST','/api/meetings/v2/'+path,json.dumps(body),headers)
 r=c.getresponse();data=json.loads(r.read())
 if r.status!=200:raise RuntimeError((r.status,data.get('error')))
 return data
host=call('redeem',dict(code=(root/('ticket-'+suffix)).read_text().strip(),role='host',displayName='Teacher',admission='open'))
with paths[0].open('x') as f:json.dump(host,f)
guest=call('redeem',dict(code=host['inviteCode'],role='guest',displayName='Student',admission='open'))
with paths[1].open('x') as f:json.dump(guest,f)
for p in paths:p.chmod(0o600)
assert host['roomID']==guest['roomID'] and guest['admission']=='admitted' and guest['role']=='participant'
print('host+guest PASS')
