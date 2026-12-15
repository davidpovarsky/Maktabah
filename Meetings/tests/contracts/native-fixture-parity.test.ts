import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';

test('SwiftPM bundled wire fixture is byte-identical to the canonical shared fixture',()=>{
  const canonical=readFileSync(new URL('./fixtures/vectors.json',import.meta.url));
  const bundled=readFileSync(new URL('../../../Vendor/iTorahCommunicationKit/Tests/iTorahCommunicationKitTests/Fixtures/vectors.json',import.meta.url));
  const helper=readFileSync(new URL('../../../Vendor/iTorahCommunicationKit/Tests/iTorahCommunicationKitTests/StudyFixtureResources.swift',import.meta.url),'utf8');
  const sha=(bytes:Uint8Array)=>createHash('sha256').update(bytes).digest('hex');
  assert.equal(sha(bundled),sha(canonical),'SwiftPM resource must copy the exact canonical bytes');
  assert.equal(helper.match(/canonicalSHA256 = "([a-f0-9]{64})"/)?.[1],sha(canonical),'Native runtime digest must match canonical bytes');
});
