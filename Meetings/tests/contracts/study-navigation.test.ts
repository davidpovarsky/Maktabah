import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {
  createStudySyncState, decodeStudyEvent, recordLocalStudyEvent, setPrivateAnchor,
  type StudyAnchorV2, type StudyEventV2, type StudySyncState,
} from '../../packages/communication-core/index';
import {recordLocalStudyAcknowledgement} from '../../packages/communication-web/studyNavigation';

const fixture = JSON.parse(readFileSync(new URL('./fixtures/vectors.json', import.meta.url), 'utf8'));
const decoded = decodeStudyEvent(fixture.vectors[0].json);
assert.ok(decoded.ok);
const base = decoded.value;

function event(overrides: Partial<StudyEventV2> = {}): StudyEventV2 {
  return {...base, eventID: 'canonical-ack', sequence: '101', ...overrides};
}
function initial(following = false): StudySyncState {
  return createStudySyncState({
    roomID: base.roomID,
    localIdentity: base.presenterID,
    presenterID: base.presenterID,
    presenterEpoch: base.presenterEpoch,
    following,
  });
}
function restored(following = false): StudySyncState {
  const result = recordLocalStudyEvent(initial(following), event({eventID: 'restored', sequence: '100'}));
  assert.equal(result.accepted, true);
  return result.state;
}
function newerPrivateAnchor(): StudyAnchorV2 {
  return {
    ...base.anchor,
    scroll: {elementID: base.anchor.locationID, fraction: 0.87525},
    pointer: {elementID: base.anchor.locationID, x: 0.7, y: 0.6},
    selection: {startUTF16: 2, endUTF16: 8},
  };
}

test('late canonical ACK preserves newer local scroll, pointer and selection while advancing shared state', () => {
  const before = setPrivateAnchor(restored(), newerPrivateAnchor());
  const unchanged = structuredClone(before);
  const acknowledged = event({
    anchor: {
      ...base.anchor,
      scroll: {elementID: base.anchor.locationID, fraction: 0.035},
      pointer: {elementID: base.anchor.locationID, x: 0.1, y: 0.2},
      selection: {startUTF16: 0, endUTF16: 1},
    },
  });
  const result = recordLocalStudyAcknowledgement(before, acknowledged);
  assert.equal(result.accepted, true);
  assert.equal(result.applied, false);
  assert.equal(result.reason, 'local-position-preserved');
  assert.strictEqual(result.state.visibleAnchor, before.visibleAnchor);
  assert.deepEqual(result.state.visibleAnchor, newerPrivateAnchor());
  assert.equal(result.state.following, false);
  assert.deepEqual(result.state.sharedAnchor, acknowledged.anchor);
  assert.equal(result.state.lastSequence, '101');
  assert.deepEqual(result.state.seenEventIDs, ['restored', 'canonical-ack']);
  assert.deepEqual(before, unchanged);
});

test('ACK for a shared source preserves an explicitly selected private source', () => {
  const privateAnchor = {
    ...newerPrivateAnchor(),
    bookID: 'private-source-selected-in-test',
    editionID: 'private-edition-selected-in-test',
    locationID: 'private-location',
    scroll: {elementID: 'private-location', fraction: 0.625},
  };
  const before = setPrivateAnchor(restored(), privateAnchor);
  const result = recordLocalStudyAcknowledgement(before, event());
  assert.equal(result.accepted, true);
  assert.equal(result.applied, false);
  assert.strictEqual(result.state.visibleAnchor, before.visibleAnchor);
  assert.deepEqual(result.state.visibleAnchor, privateAnchor);
  assert.equal(result.state.following, false);
  assert.deepEqual(result.state.sharedAnchor, base.anchor);
  assert.equal(result.state.lastSequence, '101');
});

test('fresh canonical restore without a visible anchor still requests reader navigation', () => {
  const before = initial(false);
  const result = recordLocalStudyAcknowledgement(before, event({kind: 'snapshot'}));
  assert.equal(result.accepted, true);
  assert.equal(result.applied, true);
  assert.equal(result.reason, 'applied');
  assert.deepEqual(result.state.visibleAnchor, base.anchor);
  assert.deepEqual(result.state.sharedAnchor, base.anchor);
  assert.equal(result.state.following, false);
  assert.equal(result.state.lastSequence, '101');
  assert.deepEqual(result.state.seenEventIDs, ['canonical-ack']);
  assert.equal(before.visibleAnchor, undefined);
  assert.equal(before.lastSequence, null);
});

test('ACK preserves an existing follow choice instead of interpreting it as a new navigation', () => {
  const before = restored(true);
  const result = recordLocalStudyAcknowledgement(before, event({anchor: newerPrivateAnchor()}));
  assert.equal(result.accepted, true);
  assert.equal(result.applied, false);
  assert.equal(result.state.following, true);
  assert.strictEqual(result.state.visibleAnchor, before.visibleAnchor);
  assert.deepEqual(result.state.sharedAnchor, newerPrivateAnchor());
});

test('successive acknowledgements advance replay barriers without replacing a private view', () => {
  const before = setPrivateAnchor(restored(), newerPrivateAnchor());
  const first = recordLocalStudyAcknowledgement(before, event());
  const next = recordLocalStudyAcknowledgement(first.state, event({eventID: 'next-ack', sequence: '102'}));
  assert.equal(next.accepted, true);
  assert.equal(next.applied, false);
  assert.equal(next.state.lastSequence, '102');
  assert.deepEqual(next.state.seenEventIDs, ['restored', 'canonical-ack', 'next-ack']);
  assert.strictEqual(next.state.visibleAnchor, before.visibleAnchor);
  assert.equal(next.state.following, false);
});

const rejected: {name: string; input: unknown; reason: string}[] = [
  {name: 'duplicate event', input: event({eventID: 'restored', sequence: '101'}), reason: 'duplicate-event'},
  {name: 'stale sequence', input: event({sequence: '99'}), reason: 'stale-sequence'},
  {name: 'equal sequence', input: event({sequence: '100'}), reason: 'stale-sequence'},
  {name: 'another room', input: event({roomID: 'another-room'}), reason: 'wrong-room'},
  {name: 'another presenter', input: event({presenterID: 'another-presenter'}), reason: 'unauthorized-presenter'},
  {name: 'ungranted presenter epoch', input: event({presenterEpoch: (BigInt(base.presenterEpoch) + 1n).toString()}), reason: 'wrong-epoch'},
  {name: 'unknown wire field', input: {...event(), callerMayNavigate: true}, reason: 'invalid-event'},
];
for (const scenario of rejected) {
  test('canonical ACK helper retains core rejection for ' + scenario.name, () => {
    const before = setPrivateAnchor(restored(), newerPrivateAnchor());
    const unchanged = structuredClone(before);
    const result = recordLocalStudyAcknowledgement(before, scenario.input);
    assert.equal(result.accepted, false);
    assert.equal(result.applied, false);
    assert.equal(result.reason, scenario.reason);
    assert.strictEqual(result.state, before);
    assert.deepEqual(before, unchanged);
  });
}
