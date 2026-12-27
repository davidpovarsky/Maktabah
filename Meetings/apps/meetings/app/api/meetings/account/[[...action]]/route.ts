import {NextRequest,NextResponse} from 'next/server';
import {brokerOrigin,webOrigin} from '../../origins';
export const runtime='nodejs';
export const dynamic='force-dynamic';
const actions:Record<string,string[]>={GET:['','login','callback'],POST:['logout','rooms','join']};
const headers={'Cache-Control':'no-store','X-Content-Type-Options':'nosniff','Referrer-Policy':'no-referrer'};
const refuse=(error:string,status:number)=>NextResponse.json({error},{status,headers});

/** iTorah account sign-in. The browser holds only an opaque cookie that scripts cannot read. */
async function forward(request:NextRequest,context:{params:Promise<{action?:string[]}>}){
 const action=((await context.params).action??[]).join('/');
 if(!actions[request.method]?.includes(action))return refuse('not_found',404);
 try{
  const target=new URL('/v2/account'+(action?'/'+action:''),brokerOrigin()),web=webOrigin().origin;
  if(action==='callback')target.search=request.nextUrl.search;
  const incoming=request.headers.get('origin');
  if(incoming!==web&&(incoming||request.method==='POST'))return refuse('origin_forbidden',403);
  const body=request.method==='POST'?await request.text():undefined;
  if(body&&body.length>2048)return refuse('payload_too_large',413);
  const cookie=(request.headers.get('cookie')??'').split(';').map(part=>part.trim()).filter(part=>part.startsWith('__Host-meetings')).join('; ');
  const visitor=request.headers.get('x-real-ip');
  const answer=await fetch(target,{method:request.method,body,redirect:'manual',cache:'no-store',signal:AbortSignal.timeout(20000),
   headers:{...(visitor?{'X-Real-IP':visitor}:{}),...(cookie?{Cookie:cookie}:{}),...(incoming?{Origin:web}:{}),...(body===undefined?{}:{'Content-Type':'application/json'})}});
  const out=new Headers(headers);
  for(const name of ['content-type','location']){const value=answer.headers.get(name);if(value)out.set(name,value);}
  for(const value of answer.headers.getSetCookie())if(value.startsWith('__Host-meetings'))out.append('Set-Cookie',value);
  return new Response(answer.status===204||answer.status===303?null:answer.body,{status:answer.status,headers:out});
 }catch{return refuse('service_unavailable',503);}
}
export {forward as GET,forward as POST};
