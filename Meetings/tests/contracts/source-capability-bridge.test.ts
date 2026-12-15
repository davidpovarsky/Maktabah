import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import {SourceCapabilityBridge, STUDY_CAPABILITY_METHOD, type StudyCapabilityRoom} from '../../packages/communication-web/SourceCapabilityBridge';
import {createSourceCapabilityRequest, type StudyEventV2} from '../../packages/communication-core';
import type {RoomState} from '../../packages/communication-web/api';

const vectors = JSON.parse(fs.readFileSync(new URL('./fixtures/vectors.json', import.meta.url), 'utf8'));
const seed = JSON.parse(vectors.vectors[0].json) as StudyEventV2;
type Handler = (value: {callerIdentity: string; payload: string}) => Promise<string>;
function fixture(localIdentity = 'viewer') {
  const event: StudyEventV2 = {...seed, roomID: 'selected-source-room', presenterID: 'host', presenterEpoch: '1', sequence: '1'};
  const state: RoomState = {roomID: event.roomID, title: 'Acceptance fixture', hostIdentity: 'host',
    admissionPolicy: 'hostApproval', presenterIdentity: 'host', presenterEpoch: '1', studySequence: '1',
    study: {event, shareID: 'explicitly-selected-fixture'}, ended: false, expiresAt: 20_000, recordingEnabled: false,
    self: {identity: localIdentity, displayName: 'Acceptance fixture', role: localIdentity === 'host' ? 'host' : 'participant', admission: 'admitted', joinedAt: 0}};
  const handlers = new Map<string, Handler>();
  let consent = false, lookups = 0, reads = 0, now = 1_000;
  let lookup = async () => { lookups++; return {status: 'exact' as const, contentTypes: [event.anchor.contentType], maxTransferBytes: 1024}; };
  let rpc = async (options: {payload: string}) => {
    const request = JSON.parse(options.payload);
    return JSON.stringify({protocolVersion: 2, requestID: request.requestID, status: 'exact', contentTypes: [event.anchor.contentType], maxTransferBytes: 1024});
  };
  const room: StudyCapabilityRoom = {name: event.roomID, state: 'connected',
    remoteParticipants: new Map((localIdentity === 'host' ? ['viewer', 'other'] : ['host', 'other']).map(identity => [identity, {identity}])),
    localParticipant: {identity: localIdentity, performRpc: options => rpc(options)},
    registerRpcMethod(method, handler) { assert.equal(handlers.has(method), false); handlers.set(method, handler); },
    unregisterRpcMethod(method) { handlers.delete(method); }};
  const bridge = new SourceCapabilityBridge({room, roomID: event.roomID, identity: localIdentity,
    canonical: async () => { reads++; return structuredClone(state); }, consent: () => consent,
    lookup: async () => lookup(), now: () => now});
  bridge.start();
  const request = () => createSourceCapabilityRequest(state.study!.event.anchor, crypto.randomUUID());
  return {bridge, state, room, handlers, request,
    answer: (payload = JSON.stringify(request()), callerIdentity = 'host') => handlers.get(STUDY_CAPABILITY_METHOD)!({payload, callerIdentity}),
    consent(value: boolean) { consent = value; }, lookups: () => lookups, reads: () => reads,
    advance() { now += 250; },
    setLookup(value: typeof lookup) { lookup = value; }, setRpc(value: typeof rpc) { rpc = value; }};
}

test('default refusal reveals no availability and does not inspect content', async () => {
  const f = fixture(); const response = JSON.parse(await f.answer());
  assert.equal(response.status, 'declined'); assert.deepEqual(response.contentTypes, []);
  assert.equal(response.maxTransferBytes, 0); assert.equal(f.lookups(), 0); assert.equal(f.reads(), 1);
  assert.deepEqual(Object.keys(response).sort(), ['contentTypes','maxTransferBytes','protocolVersion','requestID','status']);
  f.bridge.stop(); assert.equal(f.room.state, 'connected');
});
test('consented exact selected source uses the shared Swift-compatible wire shape', async () => {
  const f = fixture(); f.consent(true); const request = f.request();
  const response = JSON.parse(await f.answer(JSON.stringify(request)));
  assert.equal(response.requestID, request.requestID); assert.equal(response.status, 'exact');
  assert.equal(f.lookups(), 1); assert.equal(f.reads(), 2);
});
test('another source cannot trigger a private content lookup', async () => {
  const f = fixture(); f.consent(true); const request = f.request(); request.source.bookID = 'different-selected-fixture';
  await assert.rejects(f.answer(JSON.stringify(request))); assert.equal(f.lookups(), 0);
});
test('a connected participant who is not the current presenter cannot query', async () => {
  const f = fixture(); f.consent(true); await assert.rejects(f.answer(undefined, 'other')); assert.equal(f.lookups(), 0);
});
test('ended, expired and revoked sessions refuse disclosure', async () => {
  for (const update of [(s: RoomState) => {s.ended = true;}, (s: RoomState) => {s.expiresAt = 999;},
    (s: RoomState) => {s.self!.admission = 'removed';}]) {
    const f = fixture(); f.consent(true); update(f.state); await assert.rejects(f.answer()); assert.equal(f.lookups(), 0);
  }
});
test('changing the authoritative selection during lookup refuses a stale answer', async () => {
  const f = fixture(); f.consent(true);
  f.setLookup(async () => { f.state.study!.event.anchor = {...f.state.study!.event.anchor, locationID: 'line:changed'};
    return {status: 'exact', contentTypes: [seed.anchor.contentType], maxTransferBytes: 1024}; });
  await assert.rejects(f.answer());
});
test('withdrawing consent during lookup returns a zero-disclosure refusal', async () => {
  const f = fixture(); f.consent(true);
  f.setLookup(async () => { f.consent(false); return {status: 'exact', contentTypes: [seed.anchor.contentType], maxTransferBytes: 1024}; });
  const response = JSON.parse(await f.answer()); assert.equal(response.status, 'declined');
  assert.deepEqual(response.contentTypes, []); assert.equal(response.maxTransferBytes, 0);
});
test('only the current presenter can request a selected source from a connected peer', async () => {
  const viewer = fixture(); await assert.rejects(viewer.bridge.requestAvailability('host'));
  const host = fixture('host'); const response = await host.bridge.requestAvailability('viewer'); assert.equal(response.status, 'exact');
  await assert.rejects(host.bridge.requestAvailability('not-a-connected-peer'));
});
test('response nonce mismatch and oversized payload are refused', async () => {
  const f = fixture('host');
  f.setRpc(async () => JSON.stringify({protocolVersion: 2, requestID: 'different-request', status: 'missing', contentTypes: [], maxTransferBytes: 0}));
  await assert.rejects(f.bridge.requestAvailability('viewer'));
  f.setRpc(async () => 'x'.repeat(2049)); await assert.rejects(f.bridge.requestAvailability('viewer'));
});
test('a presenter change during an outgoing request invalidates its response', async () => {
  const f = fixture('host'); f.setRpc(async options => {
    const request = JSON.parse(options.payload); f.state.presenterIdentity = 'other'; f.state.presenterEpoch = '2';
    f.state.study!.event = {...f.state.study!.event, presenterID: 'other', presenterEpoch: '2'};
    return JSON.stringify({protocolVersion: 2, requestID: request.requestID, status: 'exact', contentTypes: [seed.anchor.contentType], maxTransferBytes: 1024});
  });
  await assert.rejects(f.bridge.requestAvailability('viewer'));
});
test('stop removes only its RPC handler and invalidates an in-flight request', async () => {
  const f = fixture('host'); let release!: () => void;
  const blocked = new Promise<void>(resolve => {release = resolve;}); let started!: () => void;
  const didStart = new Promise<void>(resolve => {started = resolve;});
  f.setRpc(async options => {started(); await blocked; const request = JSON.parse(options.payload);
    return JSON.stringify({protocolVersion: 2, requestID: request.requestID, status: 'missing', contentTypes: [], maxTransferBytes: 0});});
  const pending = f.bridge.requestAvailability('viewer'); await didStart;
  f.bridge.stop(); release(); await assert.rejects(pending);
  assert.equal(f.handlers.size, 0); assert.equal(f.room.state, 'connected'); assert.equal(f.bridge.active, false);
});
test('incoming duplicate bursts are bounded before another canonical read', async () => {
  const f = fixture(); await f.answer(); const before = f.reads(); await assert.rejects(f.answer());
  assert.equal(f.reads(), before); f.advance(); await f.answer(); assert.equal(f.reads(), before + 1);
});
test('a cancelled generation cannot release a newer request slot after restart', async () => {
  const f = fixture('host');
  const waiting: {payload: string; resolve: (value: string) => void}[] = [];
  f.setRpc(options => new Promise<string>(resolve => { waiting.push({payload: options.payload, resolve}); }));
  const response = (index: number) => {
    const request = JSON.parse(waiting[index].payload);
    waiting[index].resolve(JSON.stringify({protocolVersion:2, requestID:request.requestID,
      status:'missing', contentTypes:[], maxTransferBytes:0}));
  };
  const flush = async () => { for(let i=0;i<5;i++) await Promise.resolve(); };
  const first = f.bridge.requestAvailability('viewer'); await flush(); assert.equal(waiting.length,1);
  f.bridge.stop(); f.bridge.start();
  const second = f.bridge.requestAvailability('viewer'); await flush(); assert.equal(waiting.length,2);
  response(0); await assert.rejects(first);
  await assert.rejects(f.bridge.requestAvailability('viewer')); assert.equal(waiting.length,2);
  response(1); assert.equal((await second).status,'missing');
});
