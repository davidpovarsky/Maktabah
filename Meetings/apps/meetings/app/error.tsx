'use client';

import {useEffect,useState} from 'react';
import type {Locale} from '@itorah/web/api';
import {tr} from '../../../packages/design-system/i18n';

export default function ErrorBoundary({reset}:{reset:()=>void}){
 const [locale,setLocale]=useState<Locale>('he');
 useEffect(()=>{
  try {
   const saved=localStorage.getItem('itorah.locale');
   if(saved==='en'||saved==='he')setLocale(saved);
  } catch {}
 },[]);

 return <main className="fatal" lang={locale} dir={locale==='he'?'rtl':'ltr'}>
  <h1>{tr(locale,'fatalError')}</h1>
  <button onClick={reset}>{tr(locale,'retry')}</button>
 </main>;
}
