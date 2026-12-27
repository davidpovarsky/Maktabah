import {type Edition,type LibraryHit,type LibraryText,hebrewPlace,permittedEditions,sectionAddress,sharingLicense,toSegments} from './library';

const ORIGIN='https://www.sefaria.org';
export class LibraryError extends Error{constructor(public code:string,public status:number){super(code);}}
type Fetch=(url:string,init:RequestInit)=>Promise<Response>;

/** Runs on the server, so Sefaria sees neither the participants nor their addresses. */
async function read(path:string,fetcher:Fetch,again=true):Promise<any>{
  let res:Response;
  try{res=await fetcher(ORIGIN+path,{redirect:'error',signal:AbortSignal.timeout(12000),headers:{Accept:'application/json'}});}
  catch{throw new LibraryError('library_unavailable',503);}
  if(res.status===429){
    // Sefaria limits quick bursts and says how long to wait.
    const seconds=Number(res.headers.get('retry-after'));
    if(!again || !(seconds>0 && seconds<=10))throw new LibraryError('library_busy',503);
    await new Promise(resolve=>setTimeout(resolve,seconds*1000));
    return read(path,fetcher,false);
  }
  if(res.status===400 || res.status===404)throw new LibraryError('book_not_found',404);
  if(!res.ok)throw new LibraryError('library_unavailable',503);
  let data:any;
  try{data=await res.json();}catch{throw new LibraryError('library_unavailable',503);}
  if(!data || typeof data!=='object')throw new LibraryError('library_unavailable',503);
  if(data.error)throw new LibraryError('book_not_found',404);
  return data;
}
export async function searchBooks(query:string,fetcher:Fetch=fetch):Promise<LibraryHit[]>{
  const data=await read('/api/name/'+encodeURIComponent(query)+'?limit=12&type=ref',fetcher);
  const hits:LibraryHit[]=[];
  // A full address such as "ברכות ב" comes first; the rest are book names.
  if(data.is_ref && !data.is_book && typeof data.ref==='string')hits.push({ref:data.ref,title:query.trim()});
  for(const item of data.completion_objects??[])
    if(item?.type==='ref' && typeof item.key==='string' && typeof item.title==='string' && !hits.some(h=>h.ref===item.key))hits.push({ref:item.key,title:item.title});
  return hits.slice(0,8);
}
const path=(ref:string)=>encodeURIComponent(ref.replaceAll(' ','_'));
export async function readSection(ref:string,fetcher:Fetch=fetch):Promise<LibraryText>{
  const about=await read('/api/v3/texts/'+path(ref)+'?version=hebrew',fetcher);
  const whole=!about.sections?.length;
  const sectionRef=whole?about.firstAvailableSectionRef:about.sectionRef;
  if(typeof sectionRef!=='string' || typeof about.indexTitle!=='string')throw new LibraryError('book_not_found',404);
  const editions=permittedEditions((about.available_versions??[]) as Edition[],about.indexTitle);
  if(!editions.length)throw new LibraryError('no_permitted_edition',404);
  for(const edition of editions.slice(0,4)){
    const arrived=!whole && about.ref===sectionRef && about.versions?.some((v:Edition)=>v.versionTitle===edition.versionTitle);
    const data=arrived?about:await read('/api/v3/texts/'+path(sectionRef)+'?version='+encodeURIComponent('hebrew|'+edition.versionTitle),fetcher);
    const version=data.versions?.find((v:Edition)=>v.versionTitle===edition.versionTitle);
    // The licence of the text that actually arrived decides.
    const license=sharingLicense(version?.license);
    if(!license || data.sectionRef===undefined)continue;
    const address=sectionAddress(sectionRef,data.indexTitle);
    const segments=toSegments(version.text,address);
    if(!segments.length)continue;
    const wanted=whole?'':sectionAddress(about.ref??'',data.indexTitle).split('-')[0];
    return {ref:sectionRef,bookID:data.indexTitle,edition:edition.versionTitle,license,
      title:hebrewPlace(address)!==address?data.heIndexTitle+' '+hebrewPlace(address):data.heRef??sectionRef,
      sourceURL:ORIGIN+'/'+path(sectionRef),segments,
      focus:(segments.find(s=>s.locationID===wanted || s.locationID.startsWith(wanted+':'))??segments[0]).locationID,
      next:data.next??null,prev:data.prev??null};
  }
  throw new LibraryError('no_permitted_edition',404);
}
