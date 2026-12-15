import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {downloadSharedContent,verifySharedBytes,SharedContentMemoryCache,ContentTransferError} from '../../packages/content-sharing/index';
const bytes=new Uint8Array(readFileSync(new URL('./fixtures/shared-source.txt',import.meta.url)));
const hash=createHash('sha256').update(bytes).digest('hex');
const descriptor={url:'https://api.itorah.pp.ua/meetings/fixture-content',byteLength:bytes.length,contentHash:hash,expiresAt:2000};
const options={allowedOrigin:'https://api.itorah.pp.ua',maxBytes:1024*1024,now:()=>1000};
const response=()=>new Response(new Uint8Array(bytes).buffer,{headers:{'content-length':String(bytes.length)}});
const failure=(code:string)=>(error:unknown)=>error instanceof ContentTransferError && error.code===code;
test('transfer returns exact content after SHA256 validation and reports progress',async()=>{
  const progress:number[]=[];
  const actual=await downloadSharedContent(descriptor,{...options,fetcher:async()=>response(),onProgress:p=>progress.push(p.receivedBytes)});
  assert.deepEqual(actual,bytes);assert.equal(progress.at(-1),bytes.length);
});
test('wrong content with the expected length fails integrity',async()=>{
  const corrupt=new Uint8Array(bytes);corrupt[0]^=1;
  await assert.rejects(downloadSharedContent(descriptor,{...options,fetcher:async()=>new Response(corrupt.buffer)}),failure('integrity'));
});
test('size limit is enforced while reading unknown-length streaming response',async()=>{
  await assert.rejects(downloadSharedContent(descriptor,{...options,fetcher:async()=>new Response(new Uint8Array(bytes.length+1).buffer)}),failure('too-large'));
});
test('short read fails length validation',async()=>{
  await assert.rejects(downloadSharedContent(descriptor,{...options,fetcher:async()=>new Response(new Uint8Array(bytes.slice(0,-1)).buffer)}),failure('length-mismatch'));
});
test('cancellation before connection performs no fetch',async()=>{
  const controller=new AbortController();controller.abort();let calls=0;
  await assert.rejects(downloadSharedContent(descriptor,{...options,signal:controller.signal,fetcher:async()=>{calls++;return response();}}),failure('cancelled'));
  assert.equal(calls,0);
});
test('cancellation from progress stops transfer before accepting content',async()=>{
  const controller=new AbortController();
  await assert.rejects(downloadSharedContent(descriptor,{...options,signal:controller.signal,fetcher:async()=>response(),
    onProgress:()=>controller.abort()}),failure('cancelled'));
});
test('one transient network failure retries once without retaining partial bytes',async()=>{
  let calls=0;
  const actual=await downloadSharedContent(descriptor,{...options,fetcher:async()=>{if(++calls===1)throw new TypeError('offline');return response();}});
  assert.equal(calls,2);assert.deepEqual(actual,bytes);
});
test('authorization refusal is not retried',async()=>{
  let calls=0;
  await assert.rejects(downloadSharedContent(descriptor,{...options,fetcher:async()=>{calls++;return new Response(null,{status:403});}}),failure('http'));
  assert.equal(calls,1);
});
test('expired access and unapproved origins are refused before networking',async()=>{
  let calls=0;const fetcher=async()=>{calls++;return response();};
  await assert.rejects(downloadSharedContent({...descriptor,expiresAt:999},{...options,fetcher}),failure('expired'));
  await assert.rejects(downloadSharedContent({...descriptor,url:'https://other.example/file'},{...options,fetcher}),failure('invalid-transfer'));
  assert.equal(calls,0);
});
test('cache validates integrity, returns copies, expires and clears on room exit',async()=>{
  let now=1000;const cache=new SharedContentMemoryCache(2048,()=>now);
  assert.equal(await cache.put(hash,bytes,2000),true);
  const copy=cache.get(hash)!;copy[0]^=1;
  assert.equal(await verifySharedBytes(cache.get(hash)!,hash),true);
  assert.equal(await cache.put('a'.repeat(64),bytes,2000),false);
  now=2000;assert.equal(cache.get(hash),undefined);assert.equal(cache.byteLength,0);
  now=1000;assert.equal(await cache.put(hash,bytes,2000),true);cache.clear();assert.equal(cache.byteLength,0);
});
test('cache never accepts a caller mutation during asynchronous hashing',async()=>{
  const cache=new SharedContentMemoryCache(2048,()=>1000);
  const input=new Uint8Array(bytes);
  const pending=cache.put(hash,input,2000);
  input[0]^=1;
  assert.equal(await pending,true);
  assert.equal(await verifySharedBytes(cache.get(hash)!,hash),true);
});
test('room-exit clear prevents an in-flight cache put from reviving content',async()=>{
  const cache=new SharedContentMemoryCache(2048,()=>1000);
  const pending=cache.put(hash,bytes,2000);
  cache.clear();
  assert.equal(await pending,false);assert.equal(cache.get(hash),undefined);
});
