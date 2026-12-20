import {test} from 'node:test';
import assert from 'node:assert/strict';
import {frameToken,admittedSession} from '../../packages/communication-web/studyFrame';
import type {SessionView} from '../../packages/communication-web/api';
test('study session bound to exact parent, origin, room, message kind',()=>{
  const parent={} as Window, origin='https://study.example';
  const session={roomID:'A',sessionToken:'capability'};
  const event={source:parent,origin,data:{type:'itorah.study.session',session}};
  assert.equal(frameToken(event,parent,origin,'A'),'capability');
  assert.equal(frameToken(event,parent,origin,'B'),undefined);
  assert.equal(frameToken({...event,origin:'https://other.example'},parent,origin,'A'),undefined);
  assert.equal(frameToken({...event,source:null},parent,origin,'A'),undefined);
  assert.equal(frameToken({...event,data:{session}},parent,origin,'A'),undefined);
});
test('reject expired, foreign, unadmitted and ended sessions and never forward RTC credentials',()=>{
  const later=Date.now()+60000;
  const view={room:{roomID:'A',ended:false,expiresAt:later},member:{identity:'server',admission:'admitted'},sessionExpiresAt:later} as SessionView;
  const current=admittedSession(view,'A','session');
  assert.equal(current?.identity,'server');
  assert.equal(current?.token,null);
  assert.equal(admittedSession(view,'B','session'),undefined);
  assert.equal(admittedSession({...view,sessionExpiresAt:0},'A','session'),undefined);
  assert.equal(admittedSession({...view,room:{...view.room,ended:true}},'A','session'),undefined);
  for(const admission of ['waiting','removed','left'] as const)
    assert.equal(admittedSession({...view,member:{...view.member,admission}},'A','session'),undefined);
});
