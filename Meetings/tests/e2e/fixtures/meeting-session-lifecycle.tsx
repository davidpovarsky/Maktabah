import React from 'react';
import {createRoot,Root} from 'react-dom/client';
import MeetingsApp from '../../../apps/meetings/components/MeetingsApp';
let root:Root|null=null;
(window as any).sessionTest={
 mount(options:{holdConnect?:boolean;strict?:boolean}={}){
  localStorage.setItem('itorah.locale','en');
  (window as any).__sessionFixture={trace:[],pendingConnect:null,holdConnect:!!options.holdConnect,failDisconnects:0,room:null};
  root=createRoot(document.getElementById('root')!);
  root.render(options.strict?<React.StrictMode><MeetingsApp/></React.StrictMode>:<MeetingsApp/>);
 },
 unmount(){root?.unmount();root=null;},
 releaseConnect(){const c=(window as any).__sessionFixture;c.holdConnect=false;c.pendingConnect?.();c.pendingConnect=null;},
 failNextDisconnect(){(window as any).__sessionFixture.failDisconnects=1;},
 state(){const c=(window as any).__sessionFixture;return {trace:[...c.trace],connected:c.room?.state==='connected',pendingConnect:!!c.pendingConnect};}
};
