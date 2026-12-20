import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {chatSource,matchesChatReceipt} from '../../packages/communication-web/chatSource';
import {decodeStudyEvent} from '../../packages/communication-core';
import type {Share,Message} from '../../packages/communication-web/api';
const fixture=JSON.parse(readFileSync(new URL('./fixtures/vectors.json',import.meta.url),'utf8'));
const event=decodeStudyEvent(fixture.vectors[0].json);
assert.ok(event.ok);
const anchor=event.value.anchor;
const source={id:'s',ownerIdentity:'a',title:'title',anchor,expiresAt:Date.now()+60000,rights:{canShare:true}} as Share;
test('private content never becomes public or forwarded by a recipient',()=>{
 const direct={...source,recipientIdentity:'b',fileID:'f'};
 assert.equal(chatSource(direct,anchor,'b','1'),undefined);
 assert.equal(chatSource({...source,expiresAt:1},anchor,'a','1'),undefined);
 assert.equal(chatSource(source,{...anchor,editionID:'other'},'a','1'),undefined);
 const card=chatSource(direct,anchor,'a','1')!;
 assert.equal(card.recipientIdentity,'b');
 assert.deepEqual(card.attachments,['f']);
 const receipt={...card,id:'msg',roomID:'r',senderIdentity:'a'} as Message;
 assert.ok(matchesChatReceipt(receipt,card,'r','a'));
 for(const delta of [{clientID:'2'},{roomID:'x'},{recipientIdentity:null},{attachments:[]},{source:null},{senderIdentity:'b'}])
   assert.equal(matchesChatReceipt({...receipt,...delta},card,'r','a'),false);
});
