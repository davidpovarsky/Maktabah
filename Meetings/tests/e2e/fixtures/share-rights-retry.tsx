import React from 'react';
import {createRoot} from 'react-dom/client';
import ShareDialog from 'share-dialog-under-test';
import {SharedContentMemoryCache} from '@itorah/content';

const testWindow=window as any;
const session={roomID:'share-rights-fixture-room',sessionToken:'synthetic-not-a-live-token',identity:'fixture-owner'};
const cache=new SharedContentMemoryCache(1024*1024);
let root:ReturnType<typeof createRoot>|undefined;
testWindow.shared=[];
testWindow.closed=0;
testWindow.mediaRequests=[];
if(navigator.mediaDevices)navigator.mediaDevices.getUserMedia=async()=>{testWindow.mediaRequests.push('unexpected');throw new Error('Media is outside this component fixture');};
testWindow.mountShare=()=>{root?.unmount();root=createRoot(document.getElementById('root')!);root.render(<ShareDialog session={session as any} locale="en" cache={cache} onRestoreFocus={()=>null} onShared={(share:any)=>testWindow.shared.push(share)} onClose={()=>{testWindow.closed++;}}/>);};
testWindow.unmountShare=()=>{root?.unmount();root=undefined;};
