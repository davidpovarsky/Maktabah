const local=['127.0.0.1','localhost','[::1]'];
/** Authority is a fixed deployment setting, never the Host or forwarded headers of a request. */
function origin(value:string):URL{
  const url=new URL(value);
  if(url.username||url.password||url.pathname!=='/'||url.search||url.hash||!(url.protocol==='https:'||(url.protocol==='http:'&&local.includes(url.hostname))))throw new Error('invalid_origin');
  return url;
}
export const brokerOrigin=()=>origin(process.env.MEETINGS_BROKER_ORIGIN??'http://127.0.0.1:4318');
export const webOrigin=()=>origin(process.env.MEETINGS_WEB_ORIGIN??'http://127.0.0.1:4317');
