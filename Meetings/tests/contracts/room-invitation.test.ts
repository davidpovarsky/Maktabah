import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {meetingURL,readMeetingCode,showMeetingCode} from '../../packages/communication-web/meetingCode';
const code='482-913-605-127';
test('the link people send is short, and opens the entry page with the code',()=>{
  const link=meetingURL('https://meetings.example',code);
  assert.equal(link,'https://meetings.example/482-913-605-127');
  assert.deepEqual(readMeetingCode(link),{code,oneTime:false});
});
test('a code is understood however it is typed, said or pasted',()=>{
  for(const raw of ['482913605127','482 913 605 127',' 482-913-605-127 ','\u2066482\u2013913\u2013605\u2013127\u2069',showMeetingCode(code),'https://meetings.example/482913605127?x=1'])
    assert.deepEqual(readMeetingCode(raw),{code,oneTime:false},raw);
  for(const raw of ['','48291360512','4829136051278','abc','https://meetings.example/','https://meetings.example/%zz','http://['])
    assert.equal(readMeetingCode(raw),null,raw);
});
test('one-time invitations that were already sent still work',()=>{
  const old='aB_-'.repeat(10)+'xyz';
  assert.deepEqual(readMeetingCode('https://meetings.example/#invite='+old),{code:old,oneTime:true});
  assert.deepEqual(readMeetingCode(old),{code:old,oneTime:true});
});
test('the study frame offers inviting and admitting, which the original room lacks',()=>{
  const read=(path:string)=>readFileSync(new URL('../../apps/meetings/'+path,import.meta.url),'utf8');
  assert.match(read('app/study/page.tsx'),/<RoomInvite /);
  const source=read('components/RoomInvite.tsx');
  assert.match(source,/'code'/);
  assert.match(source,/'admit'/);
});
