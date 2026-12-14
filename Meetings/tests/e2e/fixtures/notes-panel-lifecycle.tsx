import React,{useState} from 'react';
import {createRoot} from 'react-dom/client';
import SourceReader from 'reader-under-test';
import {SharedContentMemoryCache} from '@itorah/content';

const testWindow=window as any;
const cache=new SharedContentMemoryCache(1024*1024);
const session={roomID:'notes-fixture-room',sessionToken:'synthetic-not-a-live-token',identity:'fixture-self'};
let root:ReturnType<typeof createRoot>|undefined,selectSource:(id:string)=>void;
testWindow.mediaRequests=[];
if(navigator.mediaDevices)navigator.mediaDevices.getUserMedia=async()=>{testWindow.mediaRequests.push('unexpected');throw new Error('Media is outside this component fixture');};
function Harness(){
 const [id,setID]=useState('source-a');selectSource=setID;
 const anchor={schemaVersion:2,contentEngineID:'notes-fixture',bookID:id,editionID:'fixture-edition',sourceVersion:'fixture-v1',contentHash:(id==='source-a'?'a':'b').repeat(64),contentType:'text',locationID:'paragraph:1'};
 const share={id,anchor,title:'Synthetic '+id,text:'Selected synthetic reading source. Notes remain separate.',expiresAt:Date.now()+60000,rights:{canCopy:true,canShare:true,license:'Synthetic fixture'}};
 return <SourceReader share={share as any} anchor={anchor as any} navigationRevision={id==='source-a'?1:2} session={session as any} locale="en" cache={cache} onAnchor={()=>{}}/>;
}
testWindow.mountNotes=()=>{root?.unmount();root=createRoot(document.getElementById('root')!);root.render(<Harness/>);};
testWindow.selectNotesSource=(id:string)=>selectSource(id);
testWindow.unmountNotes=()=>{root?.unmount();root=undefined;};
