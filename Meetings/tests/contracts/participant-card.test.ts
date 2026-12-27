import {test} from 'node:test';
import assert from 'node:assert/strict';
import {cardItems,cardLink,rememberOpened} from '../../packages/communication-web/participantCard';

const anchor=(locationID:string)=>({contentEngineID:'e',bookID:'b',editionID:'d',sourceVersion:'1',contentHash:'a'.repeat(64),locationID,contentType:'text'}) as never;
const share=(id:string,recipientIdentity?:string)=>({id,recipientIdentity}) as never;

test('a card stays empty until something is ticked, and never carries a private source',()=>{
  const opened=rememberOpened(rememberOpened([],'open',anchor('1')),'private',anchor('1'));
  const shares=[share('open'),share('private','guest')];
  assert.deepEqual(cardItems(opened,new Set(),shares,[]),[]);
  assert.deepEqual(cardItems(opened,new Set(['open','private','gone']),shares,[]).map(item=>item.kind==='source'&&item.shareID),['open']);
  assert.deepEqual(cardItems(opened,new Set(['open']),[],[]),[],'a source that is no longer shared is dropped');
});
test('the shown place follows the reader without reordering the list',()=>{
  const first=rememberOpened(rememberOpened([],'a',anchor('1')),'b',anchor('1'));
  const moved=rememberOpened(first,'a',anchor('2'));
  assert.deepEqual(moved.map(item=>[item.shareID,item.anchor.locationID]),[['b','1'],['a','2']]);
  assert.equal(rememberOpened(moved,'a',anchor('2')),moved);
});
test('only https links without credentials are accepted',()=>{
  assert.deepEqual(cardLink(' https://example.invalid/x ',''),{kind:'link',url:'https://example.invalid/x',title:'example.invalid'});
  for(const bad of ['http://example.invalid','javascript:alert(1)','https://u:p@example.invalid','example.invalid',''])assert.equal(cardLink(bad,'x'),undefined);
});
