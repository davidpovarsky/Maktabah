import React,{StrictMode,useCallback,useState} from 'react';
import {createRoot} from 'react-dom/client';
import SourceReader from 'reader-under-test';
import {SharedContentMemoryCache} from '@itorah/content';

// Only the async boundary is controlled. The production component, PDF parser,
// renderer and worker all execute unchanged with synthetic, selected files.
const testWindow=window as any;
const originalPostMessage=Worker.prototype.postMessage;
let mode:'hold'|'reject'|null=null,held:(()=>void)|null=null;
testWindow.gate={held:false,requests:0,releases:0,rejections:0};
Worker.prototype.postMessage=function(message:any,options?:any){
 if(message?.action==='GetTextContent'){
  testWindow.gate.requests++;
  if(mode==='reject'){mode=null;testWindow.gate.rejections++;throw new Error('Synthetic text extraction failure');}
  if(mode==='hold'){
   mode=null;testWindow.gate.held=true;
   held=()=>originalPostMessage.call(this,message,options);return;
  }
 }
 originalPostMessage.call(this,message,options);
};
testWindow.armTextGate=(next:'hold'|'reject')=>{if(held)throw new Error('Previous gate still held');mode=next;};
testWindow.releaseTextGate=()=>{const release=held;held=null;mode=null;testWindow.gate.held=false;if(release){testWindow.gate.releases++;release();}};

const session={roomID:'component-room',sessionToken:'component-only-not-a-live-token',identity:'component-reader'};
const cache=new SharedContentMemoryCache(24*1024*1024);
let root:ReturnType<typeof createRoot>|undefined,change:any;
testWindow.events=[];
function Harness({share,initialAnchor}:{share:any;initialAnchor:any}){
 const [view,setView]=useState({anchor:initialAnchor,revision:1});
 const onAnchor=useCallback((anchor:any)=>{testWindow.events.push(anchor);setView(current=>({...current,anchor}));},[]);
 const onPDFPages=useCallback((_source:string,_payload:string,pages:number)=>{testWindow.pdfPages=pages;},[]);
 change=(page:number,fraction:number)=>setView(current=>({anchor:{...current.anchor,page,locationID:'page:'+page,scroll:{elementID:'page:'+page,fraction}},revision:current.revision+1}));
 testWindow.currentAnchor=view.anchor;
 return <SourceReader share={share} anchor={view.anchor} navigationRevision={view.revision} session={session as any} locale="en" cache={cache} onAnchor={onAnchor} onPDFPages={onPDFPages}/>;
}
testWindow.mountReader=async({base64,fraction=0,strict=false}:{base64:string;fraction?:number;strict?:boolean})=>{
 testWindow.releaseTextGate();root?.unmount();testWindow.events=[];testWindow.pdfPages=0;
 const bytes=Uint8Array.from(atob(base64),character=>character.charCodeAt(0));
 const hash=[...new Uint8Array(await crypto.subtle.digest('SHA-256',bytes))].map(value=>value.toString(16).padStart(2,'0')).join('');
 await cache.put(hash,bytes,Date.now()+60000);
 const anchor={contentEngineID:'component-fixture',bookID:'fixture-book',editionID:'fixture-edition',sourceVersion:'fixture-version',contentHash:hash,contentType:'pdf',locationID:'page:1',page:1,scroll:{elementID:'page:1',fraction}};
 const share={id:'fixture-share',fileID:'fixture-file',payloadHash:hash,anchor,title:'Search lifecycle fixture',expiresAt:Date.now()+60000,rights:{canCopy:true,canShare:true,license:'Synthetic test fixture'}};
 root=createRoot(document.getElementById('root')!);
 const child=<Harness share={share} initialAnchor={anchor}/>;
 root.render(strict?<StrictMode>{child}</StrictMode>:child);
};
testWindow.navigate=(page:number,fraction:number)=>change(page,fraction);
testWindow.unmountReader=()=>{root?.unmount();root=undefined;};
