/** What people type, say or paste: a meeting code, a link that holds one, or an older one-time invitation. */
const DIGITS=/^\d{12}$/;
export function readMeetingCode(raw:string):{code:string;oneTime:boolean}|null{
 let value=raw.trim();
 if(/^https?:\/\//i.test(value)){
  try{
   const url=new URL(value),invite=new URLSearchParams(url.hash.slice(1)).get('invite');
   value=invite??decodeURIComponent(url.pathname.slice(1));
  }catch{return null;}
 }
 // Spaces and any kind of dash, and the invisible direction marks that chat apps add around numbers.
 const digits=value.replace(/[\s\p{Pd}\u200e\u200f\u202a-\u202e\u2066-\u2069]/gu,'');
 if(DIGITS.test(digits))return {code:digits.match(/\d{3}/g)!.join('-'),oneTime:false};
 return /^[A-Za-z0-9_-]{43}$/.test(value)?{code:value,oneTime:true}:null;
}
export const showMeetingCode=(code:string)=>code.replaceAll('-',' ');
export const meetingURL=(origin:string,code:string)=>new URL('/'+code,origin).href;
