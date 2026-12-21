/**
 * iTorah study protocol v2. Transport-neutral and additive to StudyAnchor v1.
 * Identity values come from the host content engine, never a title search.
 * No participant library inventory is part of this protocol.
 */
export const STUDY_PROTOCOL_VERSION = 2 as const;
export const STUDY_TOPIC = 'itorah.study.anchor.v2';
export const MAX_EVENT_BYTES = 16_384;
export const MAX_ANCHOR_BYTES = 8_192;
const UINT64_MAX = '18446744073709551615';
const encoder = new TextEncoder();

export type Validation<T> = { ok: true; value: T } | { ok: false; reason: string };
export type ContentType = 'text' | 'pdf' | 'image' | 'document';
export interface SourceIdentity {
  contentEngineID: string;
  bookID: string;
  editionID: string;
  sourceVersion: string;
  /** Lowercase SHA-256 of the exact content represented by this identity. */
  contentHash: string;
}
export interface StudySelection {
  /** Offsets are UTF-16 code units in the exact source, not grapheme indices. */
  startUTF16: number;
  endUTF16: number;
  quoteHash?: string;
}
export interface StudyScroll { elementID: string; fraction: number }
export interface StudyPointer { elementID: string; x: number; y: number }
export interface StudyAnchorV2 extends SourceIdentity {
  locationID: string;
  contentType: ContentType;
  documentID?: string;
  fileID?: string;
  page?: number;
  selection?: StudySelection;
  commentaryIDs?: string[];
  layoutID?: string;
  tabID?: string;
  scroll?: StudyScroll;
  pointer?: StudyPointer;
}
export interface StudyEventV2 {
  protocolVersion: 2;
  eventID: string;
  roomID: string;
  presenterID: string;
  /** Epoch and sequence are canonical decimal UInt64 strings in both languages. */
  presenterEpoch: string;
  sequence: string;
  kind: 'anchor' | 'snapshot';
  anchor: StudyAnchorV2;
}
export const CONTENT_TYPES: readonly ContentType[] = ['text', 'pdf', 'image', 'document'];

export function isUInt64Decimal(value: unknown): value is string {
  return typeof value === 'string' && /^(0|[1-9][0-9]{0,19})$/.test(value) &&
    (value.length < UINT64_MAX.length || value <= UINT64_MAX);
}
export function compareUInt64Decimal(a: string, b: string): -1 | 0 | 1 {
  if (!isUInt64Decimal(a) || !isUInt64Decimal(b)) throw new TypeError('Invalid UInt64 decimal');
  if (a === b) return 0;
  return a.length === b.length ? (a < b ? -1 : 1) : (a.length < b.length ? -1 : 1);
}
function wellFormed(value: string): boolean {
  for (let i = 0; i < value.length; i++) {
    const code = value.charCodeAt(i);
    if (code >= 0xd800 && code <= 0xdbff) {
      const next = value.charCodeAt(++i);
      if (!(next >= 0xdc00 && next <= 0xdfff)) return false;
    } else if (code >= 0xdc00 && code <= 0xdfff) return false;
  }
  return true;
}
export function isBoundedID(value: unknown, maxBytes = 128): value is string {
  return typeof value === 'string' && value.length > 0 && wellFormed(value) &&
    !/[\u0000-\u001f\u007f]/.test(value) && encoder.encode(value).length <= maxBytes;
}
export function isContentHash(value: unknown): value is string {
  return typeof value === 'string' && /^[a-f0-9]{64}$/.test(value);
}
function record(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}
function keys(value: Record<string, unknown>, allowed: string[]): boolean {
  return Object.keys(value).every(key => allowed.includes(key) && value[key] !== null && value[key] !== undefined);
}
function boundedJSON(value: unknown, max: number): boolean {
  try { return encoder.encode(JSON.stringify(value)).length <= max; } catch { return false; }
}
function integer(value: unknown, min: number, max: number): value is number {
  return typeof value === 'number' && Number.isSafeInteger(value) && value >= min && value <= max;
}
function fraction(value: unknown): value is number {
  return typeof value === 'number' && Number.isFinite(value) && value >= 0 && value <= 1;
}
const identityKeys = ['contentEngineID', 'bookID', 'editionID', 'sourceVersion', 'contentHash'];
export function parseSourceIdentity(value: unknown): Validation<SourceIdentity> {
  if (!record(value) || !keys(value, identityKeys) ||
      !isBoundedID(value.contentEngineID, 64) || !isBoundedID(value.bookID, 256) ||
      !isBoundedID(value.editionID, 128) || !isBoundedID(value.sourceVersion, 128) ||
      !isContentHash(value.contentHash)) return {ok:false, reason:'invalid-source-identity'};
  return {ok:true, value: {
    contentEngineID:value.contentEngineID, bookID:value.bookID, editionID:value.editionID,
    sourceVersion:value.sourceVersion, contentHash:value.contentHash
  }};
}
export function sourceIdentity(anchor: SourceIdentity): SourceIdentity {
  return {contentEngineID:anchor.contentEngineID, bookID:anchor.bookID,
    editionID:anchor.editionID, sourceVersion:anchor.sourceVersion, contentHash:anchor.contentHash};
}
export function sameSource(a: SourceIdentity, b: SourceIdentity): boolean {
  return identityKeys.every(key => a[key as keyof SourceIdentity] === b[key as keyof SourceIdentity]);
}
export function parseStudyAnchor(value: unknown): Validation<StudyAnchorV2> {
  const fail = (reason: string): Validation<StudyAnchorV2> => ({ok:false,reason});
  if (!record(value) || !boundedJSON(value, MAX_ANCHOR_BYTES) || !keys(value, [
    ...identityKeys, 'locationID', 'contentType', 'documentID', 'fileID', 'page', 'selection',
    'commentaryIDs', 'layoutID', 'tabID', 'scroll', 'pointer'
  ])) return fail('invalid-anchor-shape');
  const identity = parseSourceIdentity(sourceIdentity(value as unknown as SourceIdentity));
  if (!identity.ok || !isBoundedID(value.locationID,512) || !CONTENT_TYPES.includes(value.contentType as ContentType)) {
    return fail('invalid-anchor-identity');
  }
  const anchor: StudyAnchorV2 = {...identity.value, locationID:value.locationID, contentType:value.contentType as ContentType};
  for (const field of ['documentID','fileID','layoutID','tabID'] as const) {
    if (field in value) {
      if (!isBoundedID(value[field],256)) return fail('invalid-'+field);
      anchor[field] = value[field];
    }
  }
  if ('page' in value) {
    if (!integer(value.page,1,1_000_000)) return fail('invalid-page');
    anchor.page = value.page;
  }
  if ('selection' in value) {
    const s = value.selection;
    if (!record(s) || !keys(s,['startUTF16','endUTF16','quoteHash']) ||
        !integer(s.startUTF16,0,10_000_000) || !integer(s.endUTF16,s.startUTF16,10_000_000) ||
        ('quoteHash' in s && !isContentHash(s.quoteHash))) return fail('invalid-selection');
    anchor.selection = {startUTF16:s.startUTF16,endUTF16:s.endUTF16};
    if ('quoteHash' in s) anchor.selection.quoteHash = s.quoteHash as string;
  }
  if ('commentaryIDs' in value) {
    const ids = value.commentaryIDs;
    if (!Array.isArray(ids) || ids.length > 16 || !ids.every(id => isBoundedID(id,256)) ||
        new Set(ids).size !== ids.length) return fail('invalid-commentaries');
    anchor.commentaryIDs = [...ids];
  }
  if ('scroll' in value) {
    const s = value.scroll;
    if (!record(s) || !keys(s,['elementID','fraction']) ||
        !isBoundedID(s.elementID,512) || !fraction(s.fraction)) return fail('invalid-scroll');
    anchor.scroll = {elementID:s.elementID,fraction:s.fraction};
  }
  if ('pointer' in value) {
    const p = value.pointer;
    if (!record(p) || !keys(p,['elementID','x','y']) || !isBoundedID(p.elementID,512) ||
        !fraction(p.x) || !fraction(p.y)) return fail('invalid-pointer');
    anchor.pointer = {elementID:p.elementID,x:p.x,y:p.y};
  }
  return {ok:true,value:anchor};
}
export function parseStudyEvent(value: unknown): Validation<StudyEventV2> {
  if (!record(value) || !boundedJSON(value,MAX_EVENT_BYTES) || !keys(value,[
    'protocolVersion','eventID','roomID','presenterID','presenterEpoch','sequence','kind','anchor'
  ]) || value.protocolVersion !== 2 || !isBoundedID(value.eventID) || !isBoundedID(value.roomID) ||
      !isBoundedID(value.presenterID) || !isUInt64Decimal(value.presenterEpoch) ||
      !isUInt64Decimal(value.sequence) || !['anchor','snapshot'].includes(value.kind as string)) {
    return {ok:false,reason:'invalid-event'};
  }
  const anchor = parseStudyAnchor(value.anchor);
  if (!anchor.ok) return anchor;
  return {ok:true,value:{protocolVersion:2,eventID:value.eventID,roomID:value.roomID,
    presenterID:value.presenterID,presenterEpoch:value.presenterEpoch,sequence:value.sequence,
    kind:value.kind as StudyEventV2['kind'],anchor:anchor.value}};
}
export function decodeStudyEvent(input: string | Uint8Array): Validation<StudyEventV2> {
  try {
    const bytes = typeof input === 'string' ? encoder.encode(input) : input;
    if (bytes.byteLength > MAX_EVENT_BYTES) return {ok:false,reason:'event-too-large'};
    return parseStudyEvent(JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(bytes)));
  } catch { return {ok:false,reason:'invalid-json'}; }
}
export function encodeStudyEvent(event: StudyEventV2): string {
  const parsed = parseStudyEvent(event);
  if (!parsed.ok) throw new TypeError(parsed.reason);
  return JSON.stringify(parsed.value);
}

/** A single chosen-source query. Titles, filenames and library listings are absent. */
export interface SourceCapabilityRequest {
  protocolVersion: 2;
  requestID: string;
  source: SourceIdentity;
  locationID: string;
}
export interface SourceCapabilityResponse {
  protocolVersion: 2;
  requestID: string;
  status: 'exact' | 'mapped' | 'missing' | 'declined';
  contentTypes: ContentType[];
  maxTransferBytes: number;
}
export function createSourceCapabilityRequest(anchor: StudyAnchorV2, requestID: string): SourceCapabilityRequest {
  const parsed = parseStudyAnchor(anchor);
  if (!parsed.ok || !isBoundedID(requestID)) throw new TypeError('Invalid chosen-source request');
  return {protocolVersion:2,requestID,source:sourceIdentity(parsed.value),locationID:parsed.value.locationID};
}
export function parseSourceCapabilityRequest(value: unknown): Validation<SourceCapabilityRequest> {
  if (!record(value) || !keys(value,['protocolVersion','requestID','source','locationID']) ||
      value.protocolVersion !== 2 || !isBoundedID(value.requestID) || !isBoundedID(value.locationID,512)) {
    return {ok:false,reason:'invalid-capability-request'};
  }
  const source = parseSourceIdentity(value.source);
  if (!source.ok) return source;
  return {ok:true,value:{protocolVersion:2,requestID:value.requestID,source:source.value,locationID:value.locationID}};
}
export function parseSourceCapabilityResponse(value: unknown, requestID: string): Validation<SourceCapabilityResponse> {
  if (!record(value) || !keys(value,['protocolVersion','requestID','status','contentTypes','maxTransferBytes']) ||
      value.protocolVersion !== 2 || value.requestID !== requestID || !isBoundedID(value.requestID) ||
      !['exact','mapped','missing','declined'].includes(value.status as string) ||
      !Array.isArray(value.contentTypes) || value.contentTypes.length > 4 ||
      !value.contentTypes.every(v => CONTENT_TYPES.includes(v as ContentType)) ||
      new Set(value.contentTypes).size !== value.contentTypes.length ||
      !integer(value.maxTransferBytes,0,128*1024*1024) ||
      (value.status === 'declined' && (value.contentTypes.length !== 0 || value.maxTransferBytes !== 0))) {
    return {ok:false,reason:'invalid-capability-response'};
  }
  return {ok:true,value:{protocolVersion:2,requestID:value.requestID,
    status:value.status as SourceCapabilityResponse['status'],
    contentTypes:[...value.contentTypes] as ContentType[],maxTransferBytes:value.maxTransferBytes}};
}
/** Default refusal reveals no local availability; call lookup only after explicit opt-in. */
export async function answerSourceCapabilityRequest(
  input: unknown,
  consent: boolean,
  lookup: (request: SourceCapabilityRequest) => Promise<Omit<SourceCapabilityResponse,'protocolVersion'|'requestID'>>
): Promise<SourceCapabilityResponse> {
  const request = parseSourceCapabilityRequest(input);
  if (!request.ok) throw new TypeError(request.reason);
  const result = consent ? await lookup(request.value) :
    {status:'declined' as const,contentTypes:[],maxTransferBytes:0};
  const response = parseSourceCapabilityResponse({protocolVersion:2,requestID:request.value.requestID,...result},request.value.requestID);
  if (!response.ok) throw new TypeError(response.reason);
  return response.value;
}

export interface StudySyncState {
  roomID: string;
  localIdentity: string;
  presenterID: string;
  presenterEpoch: string;
  following: boolean;
  lastSequence: string | null;
  sharedAnchor?: StudyAnchorV2;
  visibleAnchor?: StudyAnchorV2;
  seenEventIDs: readonly string[];
}
export interface PresenterGrant {roomID:string; presenterID:string; presenterEpoch:string}
export interface StudyApplyResult {
  state: StudySyncState;
  accepted: boolean;
  /** True only when the local reader should navigate. */
  applied: boolean;
  reason: string;
}
export function createStudySyncState(input: {
  roomID:string; localIdentity:string; presenterID:string; presenterEpoch:string; following?:boolean
}): StudySyncState {
  if (![input.roomID,input.localIdentity,input.presenterID].every(v=>isBoundedID(v)) ||
      !isUInt64Decimal(input.presenterEpoch)) throw new TypeError('Invalid room state');
  return {roomID:input.roomID,localIdentity:input.localIdentity,presenterID:input.presenterID,
    presenterEpoch:input.presenterEpoch,following:input.following ?? false,lastSequence:null,seenEventIDs:[]};
}
function applyEvent(state:StudySyncState,input:unknown,authenticatedSenderID:string,local:boolean): StudyApplyResult {
  const refuse = (reason:string): StudyApplyResult => ({state,accepted:false,applied:false,reason});
  const parsed = parseStudyEvent(input);
  if (!parsed.ok) return refuse(parsed.reason);
  const event = parsed.value;
  if (event.roomID !== state.roomID) return refuse('wrong-room');
  if (authenticatedSenderID !== event.presenterID || event.presenterID !== state.presenterID) return refuse('unauthorized-presenter');
  if (event.presenterEpoch !== state.presenterEpoch) return refuse('wrong-epoch');
  if (!local && authenticatedSenderID === state.localIdentity) return refuse('local-echo');
  if (local && authenticatedSenderID !== state.localIdentity) return refuse('not-local-presenter');
  if (state.seenEventIDs.includes(event.eventID)) return refuse('duplicate-event');
  if (state.lastSequence !== null && compareUInt64Decimal(event.sequence,state.lastSequence) <= 0) return refuse('stale-sequence');
  const navigate = local || state.following;
  const next = {...state,lastSequence:event.sequence,sharedAnchor:event.anchor,
    seenEventIDs:[...state.seenEventIDs.slice(-255),event.eventID]};
  if (navigate) next.visibleAnchor = event.anchor;
  return {state:next,accepted:true,applied:navigate,reason:navigate?'applied':'following-paused'};
}
export function applyStudyEvent(state:StudySyncState,event:unknown,authenticatedSenderID:string): StudyApplyResult {
  return applyEvent(state,event,authenticatedSenderID,false);
}
export function recordLocalStudyEvent(state:StudySyncState,event:unknown): StudyApplyResult {
  return applyEvent(state,event,state.localIdentity,true);
}
export function setFollowing(state:StudySyncState,following:boolean): StudySyncState {
  return {...state,following,...(following && state.sharedAnchor ? {visibleAnchor:state.sharedAnchor} : {})};
}
/**
 * Authenticated canonical study=null revokes the shared view without resetting
 * replay barriers or the user's private study location. Never call from peer RTC.
 */
export function clearSharedAnchor(state:StudySyncState): StudySyncState {
  const next={...state};
  delete next.sharedAnchor;
  if (state.following) delete next.visibleAnchor;
  return next;
}
export function setPrivateAnchor(state:StudySyncState,anchor:StudyAnchorV2): StudySyncState {
  const parsed=parseStudyAnchor(anchor);
  if (!parsed.ok) throw new TypeError(parsed.reason);
  return {...state,following:false,visibleAnchor:parsed.value};
}
/**
 * Call only from the authenticated canonical room-state adapter, never from RTC
 * participant data. A peer cannot promote itself by sending a larger epoch.
 */
export function applyPresenterGrant(state:StudySyncState,grant:PresenterGrant): StudySyncState {
  if (grant.roomID !== state.roomID || !isBoundedID(grant.presenterID) || !isUInt64Decimal(grant.presenterEpoch) ||
      compareUInt64Decimal(grant.presenterEpoch,state.presenterEpoch) <= 0) return state;
  const next={...state,presenterID:grant.presenterID,presenterEpoch:grant.presenterEpoch,
    lastSequence:null,seenEventIDs:[]};
  delete next.sharedAnchor;
  return next;
}
