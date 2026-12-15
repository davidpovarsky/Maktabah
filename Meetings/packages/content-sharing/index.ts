import {
  type SourceIdentity, type StudyAnchorV2, type StudySelection, parseStudyAnchor, parseSourceIdentity, sameSource, sourceIdentity
} from '../communication-core/index';

export interface LocalSource {
  source:SourceIdentity;
  locationID:string;
  readable:boolean;
  /** Opaque local handle, never returned to peers by the capability protocol. */
  handle:string;
}
export interface VerifiedEditionMapping {
  from:SourceIdentity;
  fromLocationID:string;
  to:LocalSource;
  mappingID:string;
  /** Set only by the trusted content adapter after exact mapping verification. */
  verifiedExact:boolean;
  /** Selection coordinates are edition-specific; neither range may be inferred. */
  fromSelection?:StudySelection;
  mappedSelection?:StudySelection;
}
export interface AuthorizedRemoteSource {
  source:SourceIdentity;
  locationID:string;
  url:string;
  authorized:boolean;
  expiresAt:number;
}
export interface ConsentedTransfer {
  source:SourceIdentity;
  locationID:string;
  transferID:string;
  byteLength:number;
  expiresAt:number;
  senderConsented:boolean;
  receiverConsented:boolean;
  licenseAllowsTransfer:boolean;
  scope:'selection'|'pages'|'file';
}
export interface SourceAvailability {
  /** These are results for the one selected source, not a transmitted inventory. */
  local?:LocalSource;
  editionMapping?:VerifiedEditionMapping;
  remote?:AuthorizedRemoteSource;
  transfer?:ConsentedTransfer;
}
export interface ContentResolutionPolicy {
  now:number;
  maxTransferBytes:number;
  allowedRemoteOrigins:readonly string[];
}
export type ContentResolution =
  | {mode:'local';handle:string;locationID:string;transferBytes:0;source:SourceIdentity}
  | {mode:'mapped';handle:string;locationID:string;transferBytes:0;source:SourceIdentity;mappingID:string;discloseEditionChange:true;mappedSelection?:StudySelection}
  | {mode:'remote';url:string;source:SourceIdentity}
  | {mode:'transfer';transferID:string;byteLength:number;scope:ConsentedTransfer['scope'];source:SourceIdentity}
  | {mode:'unavailable';reason:string};

function validIdentity(source:SourceIdentity):boolean { return parseSourceIdentity(source).ok; }
function exact(source:SourceIdentity,anchor:StudyAnchorV2,locationID:string):boolean {
  return validIdentity(source) && sameSource(source,anchor) && locationID===anchor.locationID;
}
function validHandle(value:unknown):value is string {
  return typeof value==='string' && value.length>0 && value.length<=2048 && !/[\u0000-\u001f\u007f]/.test(value);
}
function allowedURL(raw:string,origins:readonly string[]):boolean {
  try {
    const url=new URL(raw);
    return url.protocol==='https:' && !url.username && !url.password && !url.hash && origins.includes(url.origin);
  } catch { return false; }
}
function hasExactSelectionMap(anchor:StudyAnchorV2,mapping:VerifiedEditionMapping):boolean {
  if (!anchor.selection) return mapping.fromSelection===undefined && mapping.mappedSelection===undefined;
  const from=mapping.fromSelection,to=mapping.mappedSelection;
  if (!from || !to || from.startUTF16!==anchor.selection.startUTF16 ||
      from.endUTF16!==anchor.selection.endUTF16 || from.quoteHash!==anchor.selection.quoteHash) return false;
  return parseStudyAnchor({...anchor,selection:from}).ok && parseStudyAnchor({...anchor,selection:to}).ok;
}
/** No network or file reads occur here. Trusted adapters supply independently checked facts. */
export function resolveSharedContent(
  input:StudyAnchorV2,availability:SourceAvailability,policy:ContentResolutionPolicy
):ContentResolution {
  const parsed=parseStudyAnchor(input);
  if (!parsed.ok) return {mode:'unavailable',reason:parsed.reason};
  if (!Number.isFinite(policy.now) || !Number.isSafeInteger(policy.maxTransferBytes) || policy.maxTransferBytes<0 ||
      policy.maxTransferBytes>128*1024*1024) return {mode:'unavailable',reason:'invalid-policy'};
  const anchor=parsed.value;
  const source=sourceIdentity(anchor);
  const local=availability.local;
  if (local?.readable && validHandle(local.handle) && exact(local.source,anchor,local.locationID)) {
    return {mode:'local',handle:local.handle,locationID:local.locationID,transferBytes:0,source};
  }
  const mapping=availability.editionMapping;
  if (mapping?.verifiedExact && validHandle(mapping.mappingID) && exact(mapping.from,anchor,mapping.fromLocationID) &&
      mapping.to.readable && validIdentity(mapping.to.source) && validHandle(mapping.to.handle) &&
      validHandle(mapping.to.locationID) && mapping.to.source.contentEngineID===anchor.contentEngineID &&
      mapping.to.source.bookID===anchor.bookID && mapping.to.source.editionID!==anchor.editionID &&
      hasExactSelectionMap(anchor,mapping)) {
    return {mode:'mapped',handle:mapping.to.handle,locationID:mapping.to.locationID,transferBytes:0,
      source:sourceIdentity(mapping.to.source),mappingID:mapping.mappingID,discloseEditionChange:true,
      ...(mapping.mappedSelection ? {mappedSelection:{...mapping.mappedSelection}} : {})};
  }
  const remote=availability.remote;
  if (remote?.authorized && Number.isFinite(remote.expiresAt) && remote.expiresAt>policy.now &&
      exact(remote.source,anchor,remote.locationID) && allowedURL(remote.url,policy.allowedRemoteOrigins)) {
    return {mode:'remote',url:remote.url,source};
  }
  const transfer=availability.transfer;
  if (transfer && exact(transfer.source,anchor,transfer.locationID) && validHandle(transfer.transferID) &&
      Number.isFinite(transfer.expiresAt) && transfer.expiresAt>policy.now &&
      transfer.senderConsented && transfer.receiverConsented && transfer.licenseAllowsTransfer &&
      ['selection','pages','file'].includes(transfer.scope) && Number.isSafeInteger(transfer.byteLength) &&
      transfer.byteLength>0 && transfer.byteLength<=policy.maxTransferBytes) {
    return {mode:'transfer',transferID:transfer.transferID,byteLength:transfer.byteLength,scope:transfer.scope,source};
  }
  return {mode:'unavailable',reason:'no-authorized-matching-source'};
}
export {downloadSharedContent, verifySharedBytes, ContentTransferError, SharedContentMemoryCache} from './transfer';
export type {TransferDescriptor, TransferOptions, TransferProgress} from './transfer';
