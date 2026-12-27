/** Books from Sefaria, only in editions whose licence allows sharing with other people. */
export type LibraryHit={ref:string;title:string};
export type LibraryText={ref:string;title:string;bookID:string;edition:string;license:string;sourceURL:string;
  segments:{locationID:string;text:string}[];focus:string;next:string|null;prev:string|null};
export type Edition={versionTitle:string;license?:string;priority?:number|string;language?:string;actualLanguage?:string;isSource?:boolean};

const MAX_SEGMENTS=500,MAX_SEGMENT_BYTES=16384,MAX_BYTES=250*1024;
const permitted=new Map([['public domain','Public Domain'],['pd','Public Domain'],['cc0','CC0'],['cc-by','CC BY'],['cc-by-sa','CC BY-SA']]);
/** A missing, unknown, non-commercial or copyrighted licence is never permitted. */
export const sharingLicense=(license:unknown)=>typeof license==='string'?permitted.get(license.trim().toLowerCase()):undefined;
/** Where Sefaria's order differs from the edition the iTorah catalogue of permitted editions chose for the app. */
const preferred:Record<string,string>={
  'Kitzur Shulchan Arukh':'On Your Way',
  'Mishneh Torah, Prayer and the Priestly Blessing':'Wikisource Mishneh Torah',
  'Or HaChaim on Genesis':'On Your Way',
};
export function permittedEditions(versions:Edition[],bookID=''):Edition[]{
  const rank=(v:Edition)=>v.versionTitle===preferred[bookID]?Infinity:Number(v.priority)||0;
  return versions.filter(v=>v.isSource && (v.actualLanguage??v.language)==='he' && sharingLicense(v.license))
    .sort((a,b)=>rank(b)===rank(a)?0:rank(b)-rank(a));
}

const entities:Record<string,string>={nbsp:' ',thinsp:' ',ensp:' ',emsp:' ',amp:'&',lt:'<',gt:'>',quot:'"',apos:"'",lrm:'',rlm:'',zwj:'',zwnj:''};
/** Sefaria text carries markup and inline footnotes; the reader shows plain text. */
export function plainText(html:string):string{
  let out='',skip=0;
  for(const part of html.split(/(<[^>]*>)/)){
    if(!part.startsWith('<')){if(!skip)out+=part;continue;}
    const tag=/^<(\/?)([a-z0-9]+)/i.exec(part);
    if(!tag)continue;
    const [,closing,name]=tag;
    if(skip){
      if(/^(i|sup)$/i.test(name))skip+=closing?-1:1;
    }else if(!closing && /class="[^"]*footnote/i.test(part) && /^(i|sup)$/i.test(name))skip=1;
    else if(/^br$/i.test(name))out+=' ';
  }
  return out.replace(/&(#x?[0-9a-f]+|[a-z]+);/gi,(all,code:string)=>{
    if(code[0]!=='#')return entities[code.toLowerCase()]??all;
    const value=/^#x/i.test(code)?parseInt(code.slice(2),16):parseInt(code.slice(1),10);
    return value>31 && value<=0x10ffff && !(value>=0xd800 && value<=0xdfff)?String.fromCodePoint(value):'';
  }).replace(/\s+/g,' ').trim();
}
/** Nested chapters become one list whose place names are the section address and position. */
export function toSegments(text:unknown,section:string):{locationID:string;text:string}[]{
  const out:{locationID:string;text:string}[]=[];
  const walk=(value:unknown,place:string)=>{
    if(Array.isArray(value))value.forEach((child,index)=>walk(child,place?place+':'+(index+1):String(index+1)));
    else if(typeof value==='string'){const text=plainText(value);if(text)out.push({locationID:place,text});}
  };
  walk(text,section);
  const encoder=new TextEncoder();
  if(!out.length || out.length>MAX_SEGMENTS || out.some(s=>encoder.encode(s.text).length>MAX_SEGMENT_BYTES) ||
    encoder.encode(JSON.stringify(out)).length>MAX_BYTES)return [];
  return out;
}

const letters:[number,string][]=[[400,'ת'],[300,'ש'],[200,'ר'],[100,'ק'],[90,'צ'],[80,'פ'],[70,'ע'],[60,'ס'],[50,'נ'],[40,'מ'],[30,'ל'],[20,'כ'],[10,'י'],[9,'ט'],[8,'ח'],[7,'ז'],[6,'ו'],[5,'ה'],[4,'ד'],[3,'ג'],[2,'ב'],[1,'א']];
export function hebrewNumber(value:number):string{
  if(!Number.isInteger(value) || value<1 || value>999)return String(value);
  let rest=value,out='';
  for(const [amount,letter] of letters){
    // 15 and 16 are written ט״ו and ט״ז.
    if(rest===15 || rest===16){out+='ט'+(rest===15?'ו':'ז');break;}
    while(rest>=amount){out+=letter;rest-=amount;}
  }
  return out;
}
/** "2a:5" is shown as "ב ע״א, ה". Anything that is not such an address stays as it is. */
export function hebrewPlace(place:string):string{
  const parts=place.split(':');
  if(!parts.every(part=>/^\d{1,3}[ab]?$/.test(part)))return place;
  return parts.map(part=>hebrewNumber(parseInt(part,10))+(part.endsWith('a')?' ע״א':part.endsWith('b')?' ע״ב':'')).join(', ');
}
export const sectionAddress=(sectionRef:string,bookID:string)=>
  sectionRef.startsWith(bookID)?sectionRef.slice(bookID.length).replace(/^[\s,]+/,''):sectionRef;
