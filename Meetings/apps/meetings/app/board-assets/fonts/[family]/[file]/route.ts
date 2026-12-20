import fs from 'node:fs/promises';
import path from 'node:path';

export async function GET(_:Request,{params}:{params:Promise<{family:string;file:string}>}) {
  const {family,file}=await params;
  if(!/^[\w-]+$/.test(family)||!/^[-\w.]+\.woff2$/.test(file))return new Response(null,{status:404});
  for(const root of [process.cwd(),path.resolve(process.cwd(),'../..')])try{
    const bytes=await fs.readFile(path.resolve(root,'node_modules/@excalidraw/excalidraw/dist/prod/fonts',family,file));
    return new Response(new Uint8Array(bytes),{headers:{'Content-Type':'font/woff2','Cache-Control':'public,max-age=86400'}});
  }catch{/* Try the other traced package root. */}
  return new Response(null,{status:404});
}
