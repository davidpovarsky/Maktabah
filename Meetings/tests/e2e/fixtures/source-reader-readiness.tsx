import React,{useCallback,useState} from 'react';
import {createRoot} from 'react-dom/client';
import SourceReader from 'reader-under-test';
import {SharedContentMemoryCache} from '@itorah/content';

const testWindow=window as any;
const session={roomID:'component-room',sessionToken:'component-only-not-a-live-token',identity:'component-reader'};
let root:ReturnType<typeof createRoot>|undefined;
const cache=new SharedContentMemoryCache(24*1024*1024);
let activeShare:any,change:any;
testWindow.events=[];
function Harness({share,initialAnchor}:{share:any;initialAnchor:any}){
 const [view,setView]=useState({anchor:initialAnchor,revision:1});
 const onAnchor=useCallback((anchor:any)=>{testWindow.events.push({location:anchor.locationID,page:anchor.page,scroll:anchor.scroll});setView(current=>({...current,anchor}));},[]);
 const onPDFPages=useCallback((_source:string,_payload:string,pages:number)=>{testWindow.pdfPages=pages;},[]);
 change=(anchor:any,revision?:number)=>setView(current=>({anchor,revision:revision??current.revision+1}));
 return <SourceReader share={share} anchor={view.anchor} navigationRevision={view.revision} session={session as any} locale="en" cache={cache} onAnchor={onAnchor} onPDFPages={onPDFPages}/>;
}
testWindow.mountReader=async({type,base64,fraction=0.65,copy=true}:{type:string;base64:string;fraction?:number;copy?:boolean})=>{
 root?.unmount();testWindow.events=[];testWindow.pdfPages=0;
 const bytes=Uint8Array.from(atob(base64),(character)=>character.charCodeAt(0));
 const hash=[...new Uint8Array(await crypto.subtle.digest('SHA-256',bytes))].map(value=>value.toString(16).padStart(2,'0')).join('');
 await cache.put(hash,bytes,Date.now()+60000);
 const anchor={schemaVersion:2,contentEngineID:'component-fixture',bookID:'fixture-book',editionID:'fixture-edition',sourceVersion:'fixture-version',contentHash:hash,contentType:type,locationID:type==='pdf'?'page:1':'image:1',page:type==='pdf'?1:undefined};
 activeShare={id:'fixture-share',fileID:'fixture-file',payloadHash:hash,anchor,title:'Renderer readiness fixture',expiresAt:Date.now()+60000,rights:{canCopy:copy,canShare:true,license:'Synthetic test fixture'}};
 testWindow.currentAnchor={...anchor,scroll:{elementID:anchor.locationID,fraction}};
 root=createRoot(document.getElementById('root')!);
 root.render(<Harness share={activeShare} initialAnchor={testWindow.currentAnchor}/>);
};
testWindow.navigate=(page:number,fraction:number,withScroll=true)=>{
 const locationID=activeShare.anchor.contentType==='pdf'?'page:'+page:'image:1';
 const anchor={...testWindow.currentAnchor,page:activeShare.anchor.contentType==='pdf'?page:undefined,locationID,scroll:withScroll?{elementID:locationID,fraction}:undefined};
 testWindow.currentAnchor=anchor;change(anchor);
};
testWindow.unmountReader=()=>{root?.unmount();root=undefined;};
