import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import test from 'node:test';
import {isFree,unreviewed} from '../../scripts/third-party-notices.mjs';

test('a package needs a licence that was reviewed',()=>{
  for(const text of ['MIT','(MPL-2.0 OR Apache-2.0)','(MIT OR GPL)','(MIT AND Zlib)'])assert.equal(isFree(text),true,text);
  for(const text of ['Unknown','GPL-3.0','AGPL-3.0-only','(MIT AND GPL-3.0)','SEE LICENSE IN x','CC-BY-NC-4.0'])assert.equal(isFree(text),false,text);
  assert.deepEqual(unreviewed([{name:'khroma',license:'Unknown'},{name:'new',license:'Unknown'},{name:'khroma',license:'GPL-3.0'}])
    .map(p=>p.name+p.license),['newUnknown','khromaGPL-3.0']);
});
test('the ringtone of unknown origin does not come back',()=>{
  const sound=readFileSync(new URL('../../adapters/pnm/notification.mp3',import.meta.url));
  assert.equal(/zigtone|BBM/i.test(sound.toString('latin1')),false);
  assert.match(readFileSync(new URL('../../adapters/pnm/build.sh',import.meta.url),'utf8'),/notification\.mp3" dist\/assets\/audio\//);
});
