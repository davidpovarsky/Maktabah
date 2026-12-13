import {isContentHash} from '../communication-core/index';

export type TransferFailure='invalid-transfer'|'expired'|'cancelled'|'network'|'too-large'|'length-mismatch'|'integrity'|'http';
export class ContentTransferError extends Error {
  constructor(public readonly code:TransferFailure) {super(code);this.name='ContentTransferError';}
}
export interface TransferDescriptor {
  /** Canonical authorized service URL. Tokens must never be put in logs. */
  url:string;
  byteLength:number;
  contentHash:string;
  expiresAt:number;
}
export interface TransferProgress {receivedBytes:number;totalBytes:number;attempt:number}
export interface TransferOptions {
  allowedOrigin:string;
  maxBytes:number;
  signal?:AbortSignal;
  onProgress?:(progress:TransferProgress)=>void;
  fetcher?:typeof fetch;
  now?:()=>number;
  /** At most two retries; each attempt restarts without retaining partial content. */
  retries?:number;
}
export async function verifySharedBytes(bytes:Uint8Array,expectedHash:string):Promise<boolean> {
  if (!isContentHash(expectedHash)) return false;
  const digest=await crypto.subtle.digest('SHA-256',new Uint8Array(bytes).buffer);
  const hash=Array.from(new Uint8Array(digest),n=>n.toString(16).padStart(2,'0')).join('');
  return hash===expectedHash;
}
function abortCheck(signal?:AbortSignal):void {
  if (signal?.aborted) throw new ContentTransferError('cancelled');
}
export async function downloadSharedContent(descriptor:TransferDescriptor,options:TransferOptions):Promise<Uint8Array> {
  let url:URL;
  try {url=new URL(descriptor.url);} catch {throw new ContentTransferError('invalid-transfer');}
  const now=options.now??Date.now;
  if (url.protocol!=='https:' || url.origin!==options.allowedOrigin || url.username || url.password || url.hash ||
      !isContentHash(descriptor.contentHash) || !Number.isSafeInteger(descriptor.byteLength) || descriptor.byteLength<1 ||
      !Number.isSafeInteger(options.maxBytes) || options.maxBytes<1 || options.maxBytes>128*1024*1024 ||
      descriptor.byteLength>options.maxBytes || !Number.isFinite(descriptor.expiresAt)) {
    throw new ContentTransferError('invalid-transfer');
  }
  const retries=options.retries??1;
  if (!Number.isInteger(retries) || retries<0 || retries>2) throw new ContentTransferError('invalid-transfer');
  for (let attempt=0;attempt<=retries;attempt++) {
    abortCheck(options.signal);
    if (descriptor.expiresAt<=now()) throw new ContentTransferError('expired');
    try {
      const response=await (options.fetcher??fetch)(url,{credentials:'same-origin',redirect:'error',signal:options.signal,cache:'no-store'});
      if (!response.ok) throw new ContentTransferError('http');
      const declared=response.headers.get('content-length');
      if (declared!==null && (!/^[0-9]+$/.test(declared) || Number(declared)!==descriptor.byteLength)) {
        await response.body?.cancel();
        throw new ContentTransferError('length-mismatch');
      }
      const reader=response.body?.getReader();
      if (!reader) throw new ContentTransferError('network');
      const chunks:Uint8Array[]=[];
      let received=0;
      try {
        while (true) {
          abortCheck(options.signal);
          if (descriptor.expiresAt<=now()) throw new ContentTransferError('expired');
          const {done,value}=await reader.read();
          if (done) break;
          received+=value.byteLength;
          if (received>descriptor.byteLength || received>options.maxBytes) throw new ContentTransferError('too-large');
          chunks.push(value);
          options.onProgress?.({receivedBytes:received,totalBytes:descriptor.byteLength,attempt});
        }
      } catch(error) {
        await reader.cancel().catch(()=>undefined);
        throw error;
      } finally {reader.releaseLock();}
      if (received!==descriptor.byteLength) throw new ContentTransferError('length-mismatch');
      const bytes=new Uint8Array(received);
      let offset=0;
      for (const chunk of chunks) {bytes.set(chunk,offset);offset+=chunk.byteLength;}
      abortCheck(options.signal);
      if (!(await verifySharedBytes(bytes,descriptor.contentHash))) throw new ContentTransferError('integrity');
      abortCheck(options.signal);
      return bytes;
    } catch(error) {
      if (options.signal?.aborted) throw new ContentTransferError('cancelled');
      // Refusals, permissions, mismatches and integrity failures are never retried.
      if (error instanceof ContentTransferError) throw error;
      if (attempt===retries) throw new ContentTransferError('network');
      options.onProgress?.({receivedBytes:0,totalBytes:descriptor.byteLength,attempt:attempt+1});
    }
  }
  throw new ContentTransferError('network');
}

/** Bounded, expiring memory only. Room-scoped instances must be cleared on leave/revocation. */
export class SharedContentMemoryCache {
  private entries=new Map<string,{bytes:Uint8Array;expiresAt:number}>();
  private size=0;
  private generation=0;
  constructor(private readonly maxBytes:number,private readonly now:()=>number=Date.now) {
    if (!Number.isSafeInteger(maxBytes) || maxBytes<0 || maxBytes>128*1024*1024) throw new TypeError('Invalid cache bound');
  }
  get byteLength():number {this.expire();return this.size;}
  get(hash:string):Uint8Array|undefined {
    this.expire();
    const entry=this.entries.get(hash);
    if (!entry) return undefined;
    this.entries.delete(hash);this.entries.set(hash,entry);
    return new Uint8Array(entry.bytes);
  }
  async put(hash:string,bytes:Uint8Array,expiresAt:number):Promise<boolean> {
    this.expire();
    const generation=this.generation;
    const copy=new Uint8Array(bytes);
    if (!Number.isFinite(expiresAt) || expiresAt<=this.now() || copy.length>this.maxBytes ||
        !(await verifySharedBytes(copy,hash))) return false;
    if (expiresAt<=this.now() || generation!==this.generation) return false;
    this.delete(hash);
    while (this.size+bytes.length>this.maxBytes && this.entries.size) this.delete(this.entries.keys().next().value!);
    this.entries.set(hash,{bytes:copy,expiresAt});this.size+=copy.length;
    return true;
  }
  delete(hash:string):void {
    const entry=this.entries.get(hash);
    if (entry) {entry.bytes.fill(0);this.size-=entry.bytes.length;this.entries.delete(hash);}
  }
  clear():void {this.generation++;for (const hash of [...this.entries.keys()]) this.delete(hash);}
  private expire():void {for (const [hash,entry] of this.entries) if(entry.expiresAt<=this.now()) this.delete(hash);}
}
