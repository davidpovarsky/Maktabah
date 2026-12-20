import {NextRequest,NextResponse} from 'next/server';
export const runtime='nodejs';
export const dynamic='force-dynamic';
const allowedRoot=new Set(['redeem','session','media-token','rooms']);
async function forward(request:NextRequest,context:{params:Promise<{path:string[]}>}){
 const {path}=await context.params;
 if(!path.length||!allowedRoot.has(path[0])||path.some(segment=>!/^[-a-zA-Z0-9_.]+$/.test(segment)||segment==='.'||segment==='..'))return NextResponse.json({error:'not_found'},{status:404});
 let origin:URL;
 try{origin=new URL(process.env.MEETINGS_BROKER_ORIGIN??'http://127.0.0.1:4318');if(origin.username||origin.password||origin.pathname!=='/'||origin.search||origin.hash||!(origin.protocol==='https:'||(origin.protocol==='http:'&&['127.0.0.1','localhost','[::1]'].includes(origin.hostname))))throw new Error();}
 catch{return NextResponse.json({error:'service_unavailable'},{status:503});}
 // NextURL normalizes loopback aliases. Authority is a fixed deployment
 // setting, never Host or forwarded headers from an incoming request.
 let webOrigin:URL;
 try{
  webOrigin=new URL(process.env.MEETINGS_WEB_ORIGIN??'http://127.0.0.1:4317');
  if(webOrigin.username||webOrigin.password||webOrigin.pathname!=='/'||webOrigin.search||webOrigin.hash||!(webOrigin.protocol==='https:'||(webOrigin.protocol==='http:'&&['127.0.0.1','localhost','[::1]'].includes(webOrigin.hostname))))throw new Error();
 }catch{return NextResponse.json({error:'service_unavailable'},{status:503});}
 const incomingOrigin=request.headers.get('origin');
 if(incomingOrigin&&incomingOrigin!==webOrigin.origin)return NextResponse.json({error:'origin_forbidden'},{status:403});
 const auth=request.headers.get('authorization')??'';
 if(path[0]!=='redeem'&&!/^Bearer [A-Za-z0-9._~-]{16,4096}$/.test(auth))return NextResponse.json({error:'unauthorized'},{status:401});
 const contentLength=Number(request.headers.get('content-length')??0);
 if(contentLength>3*1024*1024)return NextResponse.json({error:'payload_too_large'},{status:413});
 const body=['GET','HEAD'].includes(request.method)?undefined:await request.arrayBuffer();
 if(body&&body.byteLength>3*1024*1024)return NextResponse.json({error:'payload_too_large'},{status:413});
 const target=new URL('/v2/'+path.map(encodeURIComponent).join('/'),origin);
 target.search=request.nextUrl.search;
 try{
  const upstream=await fetch(target,{method:request.method,headers:{...(auth?{Authorization:auth}:{}),...(incomingOrigin?{Origin:webOrigin.origin}:{}),'Content-Type':request.headers.get('content-type')??'application/json'},body,redirect:'error',cache:'no-store',signal:AbortSignal.timeout(30000)});
  const headers=new Headers({'Cache-Control':'no-store','X-Content-Type-Options':'nosniff','Referrer-Policy':'no-referrer'});
  for(const key of ['content-type','content-disposition','content-length']){const value=upstream.headers.get(key);if(value)headers.set(key,value);}
  if(request.method==='POST'&&path.length===3&&path[0]==='rooms'&&path[2]==='pnm'&&upstream.ok){
   const cookie=upstream.headers.get('set-cookie')??'';
   if(!/^pnm_access_token=[A-Za-z0-9._~-]+;/.test(cookie)||!/(?:; *)Secure(?:;|$)/i.test(cookie)||!/(?:; *)SameSite=Strict(?:;|$)/i.test(cookie)||!/(?:; *)Path=\/pnm\/(?:;|$)/.test(cookie)||/Domain=|,/i.test(cookie))return NextResponse.json({error:'invalid_bootstrap'},{status:502});
   headers.set('Set-Cookie',cookie);
  }
  return new Response(upstream.body,{status:upstream.status,headers});
 }catch{return NextResponse.json({error:'service_unavailable'},{status:503,headers:{'Cache-Control':'no-store'}});}
}
export {forward as GET,forward as POST,forward as PATCH,forward as DELETE};
