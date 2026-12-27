import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {roomInvitationURL} from '../../packages/communication-web/api';
test('invitations made inside the room open the entry page, not the room or the study frame',()=>{
  const code='aB_-'.repeat(10)+'xyz';
  const url=new URL(roomInvitationURL('https://meetings.example',code));
  assert.equal(url.pathname,'/');
  assert.equal(url.search,'');
  assert.equal(new URLSearchParams(url.hash.slice(1)).get('invite'),code);
});
test('the study frame offers inviting and admitting, which the original room lacks',()=>{
  const read=(path:string)=>readFileSync(new URL('../../apps/meetings/'+path,import.meta.url),'utf8');
  assert.match(read('app/study/page.tsx'),/<RoomInvite /);
  const source=read('components/RoomInvite.tsx');
  assert.match(source,/'invites'/);
  assert.match(source,/'admit'/);
});
