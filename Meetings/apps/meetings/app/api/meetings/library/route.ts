import {NextRequest,NextResponse} from 'next/server';
import {LibraryError,readSection,searchBooks} from '@itorah/web/libraryServer';
export const runtime='nodejs';
export const dynamic='force-dynamic';

const KEEP_MS=6*60*60*1000,KEEP=300;
const kept=new Map<string,{until:number;value:unknown}>();
const reply=(body:unknown,status=200)=>NextResponse.json(body,{status,headers:{'Cache-Control':'no-store','X-Content-Type-Options':'nosniff'}});

/** Only an admitted participant of a live room may use the library. */
async function admitted(request:NextRequest){
  const auth=request.headers.get('authorization')??'';
  if(!/^Bearer [A-Za-z0-9._~-]{16,4096}$/.test(auth))return 401;
  const origin=new URL(process.env.MEETINGS_BROKER_ORIGIN??'http://127.0.0.1:4318');
  if(origin.protocol!=='https:' && !(origin.protocol==='http:' && ['127.0.0.1','localhost','[::1]'].includes(origin.hostname)))return 503;
  try{
    const res=await fetch(new URL('/v2/session',origin),{headers:{Authorization:auth},redirect:'error',cache:'no-store',signal:AbortSignal.timeout(8000)});
    if(!res.ok)return res.status===429?429:res.status>=500?503:401;
    const {member}=await res.json();
    return member?.admission==='admitted'?200:403;
  }catch{return 503;}
}
export async function GET(request:NextRequest){
  const params=request.nextUrl.searchParams;
  const query=params.get('q')?.trim(),ref=params.get('ref')?.trim();
  const value=query||ref;
  if(!value || (query && ref) || value.length>200 || /[\u0000-\u001f\u007f]/.test(value))return reply({error:'invalid_request'},400);
  const status=await admitted(request);
  if(status!==200)return reply({error:status===401?'unauthorized':status===403?'admission_required':'service_unavailable'},status);
  const key=(query?'q:':'r:')+value;
  const hit=kept.get(key);
  if(hit && hit.until>Date.now())return reply(hit.value);
  try{
    const result=query?{hits:await searchBooks(query)}:await readSection(value);
    kept.delete(key);
    if(kept.size>=KEEP)kept.delete(kept.keys().next().value!);
    kept.set(key,{until:Date.now()+KEEP_MS,value:result});
    return reply(result);
  }catch(error){
    return error instanceof LibraryError?reply({error:error.code},error.status):reply({error:'library_unavailable'},503);
  }
}
