import assert from 'node:assert/strict';
import fs from 'node:fs';
import crypto from 'node:crypto';
import {pathToFileURL} from 'node:url';

const [vectorsPath, originalContractPath, swiftOutputPath] = process.argv.slice(2);
assert(vectorsPath && originalContractPath, 'Supply vectors and the original TS contract');
const contract = await import(pathToFileURL(originalContractPath).href);
const {cases} = JSON.parse(fs.readFileSync(vectorsPath, 'utf8'));
const sha = data => crypto.createHash('sha256').update(data).digest('hex');
const frame = parts => Buffer.concat(parts.flatMap(part => {
  const bytes = Buffer.from(part, 'utf8');
  return [Buffer.from(`${bytes.length}:`, 'ascii'), bytes];
}));
const outputs = swiftOutputPath ? JSON.parse(fs.readFileSync(swiftOutputPath, 'utf8')).cases : null;
if (outputs) assert.equal(outputs.length, cases.length);
for (const [index, fixture] of cases.entries()) {
  const d = fixture.input;
  const version = d.version === null ? ['none', '', ''] : ['exact', d.version.title, d.version.language];
  const edition = ['otz-edition-v1', ...['repository', 'profileID', 'profileVersion', 'releaseID',
    'releaseTag', 'archiveSHA256', 'bookID', 'workKey', 'canonicalTitle', 'sourceName'].map(key => d[key]), ...version];
  const render = ['otz-render-v1', 'library-reader-render-model-v1', d.unitMode, d.renderMode, ...version];
  const location = {bookID:d.bookID, lineID:d.lineID, ordinalHint:d.ordinalHint,
    renderMode:d.renderMode, unitMode:d.unitMode, v:1};
  const json = JSON.stringify(location);
  assert.equal(json, fixture.canonicalLocationJSON, fixture.name);
  const expected = {
    contentEngineID:'otzaria.reader.v1', bookID:`otz-book-v1:${d.bookID}`,
    editionID:`otz-edition-v1:${sha(frame(edition))}`,
    sourceVersion:`otz-render-v1:${sha(frame(render))}`, contentHash:sha(Buffer.from(d.text, 'utf8')),
    locationID:`otz-loc-v1:${Buffer.from(json).toString('base64url')}`
  };
  assert.deepEqual(expected, fixture.expected, fixture.name);
  const anchor = {...expected, contentType:'text'};
  assert(contract.parseStudyAnchor(anchor).ok, fixture.name);
  const event = {protocolVersion:2, eventID:`fixture-${index}`, roomID:'fixture-room',
    presenterID:'fixture-presenter', presenterEpoch:'18446744073709551615',
    sequence:String(index), kind:'anchor', anchor};
  const encoded = contract.encodeStudyEvent(event);
  const decoded = contract.decodeStudyEvent(encoded);
  assert(decoded.ok, fixture.name);
  assert.deepEqual(decoded.value.anchor, anchor, fixture.name);
  if (outputs) {
    assert.equal(outputs[index].name, fixture.name);
    assert.deepEqual(outputs[index].descriptor, expected, fixture.name);
    const swiftEvent = contract.decodeStudyEvent(outputs[index].originalSDKEvent);
    assert(swiftEvent.ok, fixture.name);
    assert.deepEqual(swiftEvent.value.anchor, anchor, fixture.name);
  }
}
console.log(JSON.stringify({status:'PASS',vectors:cases.length,
  originalTSContractSHA256:sha(fs.readFileSync(originalContractPath)),
  swiftProductExecuted:outputs !== null,liveReader:false,nativeUI:false,permissionsGranted:false}));
