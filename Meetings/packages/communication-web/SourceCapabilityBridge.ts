import {
  createSourceCapabilityRequest, isBoundedID, isUInt64Decimal,
  parseSourceCapabilityRequest, parseSourceCapabilityResponse, parseStudyEvent,
  sourceIdentity, type SourceCapabilityRequest, type SourceCapabilityResponse,
  type StudyAnchorV2,
} from '../communication-core';
import type {RoomState} from './api';

export const STUDY_CAPABILITY_METHOD = 'itorah.study.source.v2';
export type ChosenSourceAvailability = Omit<SourceCapabilityResponse, 'protocolVersion' | 'requestID'>;

/** A structural subset of the original LiveKit Room, not a second RTC engine. */
export interface StudyCapabilityRoom {
  readonly name?: string;
  readonly state: string;
  readonly remoteParticipants: ReadonlyMap<string, {readonly identity: string}>;
  readonly localParticipant: {
    readonly identity: string;
    performRpc(options: {destinationIdentity: string; method: string; payload: string; responseTimeout: number}): Promise<string>;
  };
  registerRpcMethod(method: string, handler: (invocation: {callerIdentity: string; payload: string}) => Promise<string>): void;
  unregisterRpcMethod(method: string): void;
}
export interface SourceCapabilityBridgeOptions {
  room: StudyCapabilityRoom;
  roomID: string;
  identity: string;
  /** Reload authenticated canonical state; never supply a peer's RTC payload. */
  canonical: () => Promise<RoomState>;
  /** Explicit user choice; false by default in the host UI. */
  consent: () => boolean;
  /** Inspect only this already authorized selected source, never a library listing. */
  lookup: (request: SourceCapabilityRequest, anchor: StudyAnchorV2, shareID: string) => Promise<ChosenSourceAvailability>;
  now?: () => number;
}
type Selected = {anchor: StudyAnchorV2; shareID: string; presenter: string; fingerprint: string};
const failure = () => new Error('Selected source availability is unavailable');
const bytes = (text: string) => new TextEncoder().encode(text).byteLength;

/** Default-deny, chosen-source-only RPC with authoritative revalidation. */
export class SourceCapabilityBridge {
  private generation = 0;
  private registered = false;
  private readonly outgoing = new Set<string>();
  private readonly incoming = new Set<string>();
  private readonly lastIncoming = new Map<string, number>();
  constructor(private readonly options: SourceCapabilityBridgeOptions) {
    if (!isBoundedID(options.roomID) || !isBoundedID(options.identity)) throw failure();
  }
  get active(): boolean { return this.registered; }
  start(): void {
    if (this.registered) throw failure();
    this.connected();
    this.options.room.registerRpcMethod(STUDY_CAPABILITY_METHOD, invocation => this.answer(invocation));
    this.generation++;
    this.registered = true;
  }
  stop(): void {
    this.generation++;
    if (this.registered) this.options.room.unregisterRpcMethod(STUDY_CAPABILITY_METHOD);
    this.registered = false;
    this.outgoing.clear(); this.incoming.clear(); this.lastIncoming.clear();
    // This adapter never disconnects the Room or changes media permissions.
  }
  private connected(): void {
    const {room, roomID, identity} = this.options;
    if (room.state !== 'connected' || room.name !== roomID || room.localParticipant.identity !== identity) throw failure();
  }
  private current(generation: number): void {
    if (!this.registered || generation !== this.generation) throw failure();
    this.connected();
  }
  private peer(identity: string): boolean {
    return [...this.options.room.remoteParticipants.values()].some(peer => peer.identity === identity);
  }
  private async selected(generation: number): Promise<Selected> {
    this.current(generation);
    const state = await this.options.canonical();
    this.current(generation);
    const now = this.options.now?.() ?? Date.now();
    if (state.roomID !== this.options.roomID || state.self?.identity !== this.options.identity ||
        state.self.admission !== 'admitted' || state.ended || !Number.isFinite(now) ||
        !Number.isFinite(state.expiresAt) || state.expiresAt <= now ||
        !isBoundedID(state.presenterIdentity) || !isUInt64Decimal(state.presenterEpoch) ||
        !isUInt64Decimal(state.studySequence) || !state.study || !isBoundedID(state.study.shareID)) throw failure();
    const event = parseStudyEvent(state.study.event);
    if (!event.ok || event.value.roomID !== state.roomID || event.value.presenterID !== state.presenterIdentity ||
        event.value.presenterEpoch !== state.presenterEpoch || event.value.sequence !== state.studySequence) throw failure();
    const anchor = event.value.anchor;
    return {anchor, shareID: state.study.shareID, presenter: state.presenterIdentity,
      fingerprint: JSON.stringify([state.presenterIdentity, state.presenterEpoch, state.study.shareID, anchor])};
  }
  async requestAvailability(identity: string): Promise<SourceCapabilityResponse> {
    const generation = this.generation;
    this.current(generation);
    if (!isBoundedID(identity) || !this.peer(identity) || this.outgoing.has(identity) || this.outgoing.size >= 16) throw failure();
    this.outgoing.add(identity);
    try {
      const before = await this.selected(generation);
      if (before.presenter !== this.options.identity) throw failure();
      const request = createSourceCapabilityRequest(before.anchor, crypto.randomUUID());
      const payload = JSON.stringify(request);
      if (bytes(payload) > 2048) throw failure();
      const raw = await this.options.room.localParticipant.performRpc({destinationIdentity: identity,
        method: STUDY_CAPABILITY_METHOD, payload, responseTimeout: 10_000});
      this.current(generation);
      if (!this.peer(identity) || bytes(raw) > 2048) throw failure();
      const after = await this.selected(generation);
      if (after.fingerprint !== before.fingerprint) throw failure();
      let value: unknown;
      try { value = JSON.parse(raw); } catch { throw failure(); }
      const response = parseSourceCapabilityResponse(value, request.requestID);
      if (!response.ok) throw failure();
      return response.value;
    } finally { if (generation === this.generation) this.outgoing.delete(identity); }
  }
  private async answer(invocation: {callerIdentity: string; payload: string}): Promise<string> {
    const generation = this.generation;
    this.current(generation);
    const now = this.options.now?.() ?? Date.now();
    const caller = invocation.callerIdentity;
    if (!this.peer(caller) || bytes(invocation.payload) > 2048 || this.incoming.has(caller) ||
        this.incoming.size >= 4 || now - (this.lastIncoming.get(caller) ?? -Infinity) < 200) throw failure();
    let raw: unknown;
    try { raw = JSON.parse(invocation.payload); } catch { throw failure(); }
    const parsed = parseSourceCapabilityRequest(raw);
    if (!parsed.ok) throw failure();
    this.incoming.add(caller); this.lastIncoming.set(caller, now);
    try {
      const before = await this.selected(generation);
      if (before.presenter !== caller || parsed.value.locationID !== before.anchor.locationID ||
          JSON.stringify(parsed.value.source) !== JSON.stringify(sourceIdentity(before.anchor))) throw failure();
      const declined: ChosenSourceAvailability = {status: 'declined', contentTypes: [], maxTransferBytes: 0};
      if (!this.options.consent()) return JSON.stringify({protocolVersion: 2, requestID: parsed.value.requestID, ...declined});
      let availability = await this.options.lookup(parsed.value, before.anchor, before.shareID);
      this.current(generation);
      const after = await this.selected(generation);
      if (after.fingerprint !== before.fingerprint || !this.peer(caller)) throw failure();
      if (!this.options.consent()) availability = declined;
      const response = parseSourceCapabilityResponse({protocolVersion: 2, requestID: parsed.value.requestID, ...availability}, parsed.value.requestID);
      if (!response.ok) throw failure();
      return JSON.stringify(response.value);
    } finally { if (generation === this.generation) this.incoming.delete(caller); }
  }
}
