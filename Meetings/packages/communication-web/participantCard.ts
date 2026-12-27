import type {StudyAnchorV2} from '@itorah/core';
import type {Share} from './api';

export type CardLink={kind:'link';url:string;title:string};
export type CardSource={kind:'source';shareID:string;anchor:StudyAnchorV2};
export type CardItem=CardLink|CardSource;
export type ParticipantCard={identity:string;displayName:string;items:CardItem[]};
export type OpenedSource={shareID:string;anchor:StudyAnchorV2};

/** Most recent first; the place follows the reader. */
export function rememberOpened(opened:OpenedSource[],shareID:string,anchor:StudyAnchorV2):OpenedSource[]{
  const at=opened.findIndex(item=>item.shareID===shareID);
  if(at<0)return [{shareID,anchor},...opened].slice(0,10);
  if(JSON.stringify(opened[at].anchor)===JSON.stringify(anchor))return opened;
  return opened.map((item,index)=>index===at?{shareID,anchor}:item);
}
/** Only ticked sources that are open to the whole room, and links the person added. */
export function cardItems(opened:OpenedSource[],shown:ReadonlySet<string>,shares:Share[],links:CardLink[]):CardItem[]{
  return [...opened.filter(item=>shown.has(item.shareID) && shares.some(s=>s.id===item.shareID && !s.recipientIdentity))
    .map(({shareID,anchor}):CardSource=>({kind:'source',shareID,anchor})),...links];
}
export function cardLink(address:string,title:string):CardLink|undefined{
  let url:URL;
  try{url=new URL(address.trim());}catch{return undefined;}
  if(url.protocol!=='https:' || url.username || url.password || url.href.length>2048)return undefined;
  return {kind:'link',url:url.href,title:title.trim().slice(0,100)||url.hostname};
}
