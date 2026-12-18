'use client';
import React,{useEffect,useRef} from 'react';
import {PreJoin,type PreJoinProps} from '@livekit/components-react';
import type {Locale} from '@itorah/web/api';
import {tr} from '../../../packages/design-system/i18n';

/** Adds product-language semantics around the untouched official prefab. */
export default function AccessiblePreJoin({locale,...props}:PreJoinProps&{locale:Locale}){
 const wrapper=useRef<HTMLDivElement>(null);
 useEffect(()=>{
  const node=wrapper.current;if(!node)return;
  const decorate=()=>{
   const audio=node.querySelector<HTMLButtonElement>('.lk-button-group.audio .lk-button-menu');
   const video=node.querySelector<HTMLButtonElement>('.lk-button-group.video .lk-button-menu');
   audio?.setAttribute('aria-label',tr(locale,'audioDevice'));
   video?.setAttribute('aria-label',tr(locale,'videoDevice'));
   const input=node.querySelector<HTMLInputElement>('#username');
   const form=input?.parentElement;
   if(input&&form){
    input.dir='auto';
    let label=form.querySelector<HTMLLabelElement>('label[data-itorah-prejoin-name]');
    if(!label){
     label=document.createElement('label');
     label.dataset.itorahPrejoinName='true';
     label.className='prejoin-visible-label';
     label.htmlFor=input.id;
     form.insertBefore(label,input);
    }
    const text=tr(locale,'name');if(label.textContent!==text)label.textContent=text;
   }
  };
  decorate();
  const observer=new MutationObserver(decorate);
  observer.observe(node,{childList:true,subtree:true});
  return()=>{observer.disconnect();node.querySelector('label[data-itorah-prejoin-name]')?.remove();};
 },[locale]);
 return <div ref={wrapper} className="accessible-prejoin"><PreJoin {...props}/></div>;
}
