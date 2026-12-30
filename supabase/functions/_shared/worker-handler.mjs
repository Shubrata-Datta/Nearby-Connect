import {runJobs} from './jobs.mjs';
async function authorized(request,secret){
  const stamp=request.headers.get('x-nearby-time'),nonce=request.headers.get('x-nearby-nonce'),signature=request.headers.get('x-nearby-signature');
  if(!/^[a-f0-9]{64}$/.test(secret??'')||!/^\d{10}$/.test(stamp??'')||!/^[a-f0-9-]{36}$/.test(nonce??'')||!/^[a-f0-9]{64}$/.test(signature??''))return null;
  if(Math.abs(Date.now()/1000-Number(stamp))>120)return null;
  const encoder=new TextEncoder();
  const key=await crypto.subtle.importKey('raw',encoder.encode(secret),{name:'HMAC',hash:'SHA-256'},false,['verify']);
  const bytes=Uint8Array.from(signature.match(/../g),value=>parseInt(value,16));
  if(!await crypto.subtle.verify('HMAC',key,bytes,encoder.encode(`${stamp}.${nonce}`)))return null;
  return {nonce,expires_at:new Date((Number(stamp)+120)*1000).toISOString()};
}
export function workerHandler(api,secret){
  let running=false;
  return async(request)=>{
    const headers={'Cache-Control':'no-store','Content-Type':'application/json'};
    if(request.method!=='POST')return new Response('{"error":"METHOD_NOT_ALLOWED"}',{status:405,headers});
    const tick=await authorized(request,secret);
    if(!tick)return new Response('{"error":"AUTH_REQUIRED"}',{status:401,headers});
    if(running)return new Response('{"retry":1}',{status:409,headers});
    running=true;
    try{
      if(!(await api.worker('claim_cloud_tick',tick)).claimed)return new Response('{"error":"REPLAY_DENIED"}',{status:409,headers});
      return Response.json(await runJobs(api),{headers});
    }
    catch(_){return new Response('{"error":"WORKER_RETRY"}',{status:503,headers});}
    finally{running=false;}
  };
}
