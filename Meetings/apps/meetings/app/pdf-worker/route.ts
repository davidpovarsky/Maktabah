import {readFile} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import path from 'node:path';
export const runtime='nodejs';
const WORKER_SHA256='43710009ea26bfbcb615524946e46e3aaf8ad927514f5e465e8ff6d18044ffe9';
let worker:Promise<Uint8Array>|undefined;
async function installedWorker():Promise<Uint8Array>{
 // Runtime filesystem paths keep Webpack from replacing require.resolve with a
 // numeric module ID. These cover normal Next start and its traced standalone.
 const roots=[process.cwd(),path.resolve(process.cwd(),'../..')];
 for(const root of roots){
  try{
   const bytes=await readFile(path.join(root,'node_modules','pdfjs-dist','build','pdf.worker.mjs'));
   if(createHash('sha256').update(bytes).digest('hex')===WORKER_SHA256)return new Uint8Array(bytes);
  }catch{/* Only fixed installed-package locations are considered. */}
 }
 throw new Error('Pinned PDF worker unavailable');
}
export async function GET(){
 try{
  worker??=installedWorker();
  const bytes=await worker;
  return new Response(bytes as BodyInit,{headers:{
   'Content-Type':'text/javascript; charset=utf-8',
   'Cache-Control':'public,max-age=86400',
   'ETag':'"'+WORKER_SHA256+'"',
   'X-Content-Type-Options':'nosniff'
  }});
 }catch{worker=undefined;return new Response('Worker unavailable',{status:503,headers:{'Cache-Control':'no-store'}});}
}
