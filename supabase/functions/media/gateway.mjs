import http from 'node:http';
import { once } from 'node:events';
import { mkdir,mkdtemp,writeFile,readFile,rm } from 'node:fs/promises';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { processMedia,limits,runFF } from './pipeline.mjs';
import {serviceApi} from '../_shared/service-api.mjs';
import {stagingConfig} from '../_shared/deployment.mjs';

export function localConfig(env=process.env){
  const base=new URL(env.SUPABASE_URL??'http://127.0.0.1:54321');
  if(!['127.0.0.1','localhost','::1'].includes(base.hostname))throw Error('LOCAL_SERVICES_ONLY');
  if(!env.SUPABASE_PUBLISHABLE_KEY||!env.SUPABASE_SERVICE_ROLE_KEY)throw Error('LOCAL_CONFIG_REQUIRED');
  return {base:base.origin,pub:env.SUPABASE_PUBLISHABLE_KEY,secret:env.SUPABASE_SERVICE_ROLE_KEY};
}
export function makeApi(config,fetcher=fetch){
  const api=serviceApi(config,fetcher);
  return {
    ...api,
    put:async(bucket,key,file,mime)=>api.putBytes(bucket,key,await readFile(file),mime),
  };
}
export async function boundedBody(request,maximum){
  const chunks=[];let bytes=0;
  for await(const chunk of request){bytes+=chunk.length;if(bytes>maximum)throw Error('INVALID_MEDIA');chunks.push(chunk);}
  if(bytes===0)throw Error('INVALID_MEDIA');return Buffer.concat(chunks);
}
export function validateRange(value){
  if(value==null)return null;
  const m=/^bytes=(\d+)-(\d*)$/.exec(value);if(!m)throw Error('INVALID_RANGE');
  const start=Number(m[1]),end=m[2]?Number(m[2]):start+1024*1024-1;
  if(!Number.isSafeInteger(start)||!Number.isSafeInteger(end)||end<start||end-start>=1024*1024)throw Error('INVALID_RANGE');
  return `bytes=${start}-${end}`;
}
export function createGateway({api,root=path.resolve('.local/media'),processor=processMedia,cloud=false}){
  let activeUploads=0;
  return http.createServer(async(req,res)=>{
    const origin=req.headers.origin;
    if(origin && (cloud||!/^http:\/\/(127\.0\.0\.1|localhost)(:\d+)?$/.test(origin))){res.writeHead(403);res.end();return;}
    if(origin)res.setHeader('Access-Control-Allow-Origin',origin);
    res.setHeader('Cache-Control','no-store, private, max-age=0');res.setHeader('X-Content-Type-Options','nosniff');
    res.setHeader('Access-Control-Allow-Headers','Authorization, Content-Type, Range');res.setHeader('Access-Control-Allow-Methods','GET,PUT,OPTIONS');res.setHeader('Access-Control-Expose-Headers','Content-Range, Accept-Ranges');
    if(req.method==='OPTIONS'){res.writeHead(204);res.end();return;}
    if(req.method==='GET'&&req.url==='/healthz'){res.writeHead(200,{'Content-Type':'application/json'});res.end('{"service":"nearby-media","ready":true}');return;}
    let directory,claim,assetId,ownsUpload=false;
    try{
      const url=new URL(req.url,'http://localhost');const match=/^\/media\/([0-9a-f-]{36})$/.exec(url.pathname);
      if(!match || !['GET','PUT'].includes(req.method)){res.writeHead(404);res.end();return;}
      assetId=match[1];const token=/^Bearer (.+)$/.exec(req.headers.authorization??'')?.[1];
      const user=await api.user(token);
      if(req.method==='PUT'){
        if(activeUploads>=2)throw Error('RATE_LIMITED');
        const info=await api.call('media_upload_info',{asset_id:assetId},token);
        if(info.owner!==user.id)throw Error('UNAVAILABLE');
        activeUploads++;ownsUpload=true;
        claim=await api.worker('claim_media',{asset_id:assetId,owner:user.id});
        if(claim.ready){res.writeHead(200,{'Content-Type':'application/json'});res.end('{"state":"ready"}');return;}
        const raw=await boundedBody(req,limits[info.kind]);
        if(raw.length!==Number(info.bytes)||req.headers['content-type']!==info.mime)throw Error('INVALID_MEDIA');
        await mkdir(root,{recursive:true});directory=await mkdtemp(path.join(root,'job-'));
        const input=path.join(directory,'raw');await writeFile(input,raw,{flag:'wx'});
        await api.put('nearby-staging',claim.staging_key,input,info.mime);
        const output=await processor({input,directory,kind:info.kind,mime:info.mime});
        await api.put('nearby-media',claim.object_key,output.output,output.mime);await api.put('nearby-media',claim.thumb_key,output.thumb,'image/jpeg');
        await api.worker('complete_media',{asset_id:assetId,token:claim.token,bytes:output.bytes,width:output.width,height:output.height,duration:output.duration});
        await api.remove('nearby-staging',[claim.staging_key]);
        res.writeHead(200,{'Content-Type':'application/json'});res.end('{"state":"ready"}');
      }else{
        const variant=url.searchParams.get('variant')??'main';
        const args={asset_id:assetId,variant};
        const grant=await api.call('read_media',args,token);
        const range=validateRange(req.headers.range);
        const response=await api.get(grant.object_key,range);
        const headers={'Content-Type':grant.mime,'Accept-Ranges':'bytes','Cache-Control':'no-store, private, max-age=0'};
        const cr=response.headers.get('content-range');if(cr)headers['Content-Range']=cr;
        // Every requested range and every delivered bounded chunk rechecks access.
        res.writeHead(response.status===206?206:200,headers);
        for await(const chunk of response.body){
          for(let offset=0;offset<chunk.length;offset+=65536){
            await api.call('read_media',args,token);if(res.destroyed)return;
            if(!res.write(chunk.subarray(offset,offset+65536)))await once(res,'drain');
          }
        }
        res.end();
      }
    }catch(e){
      if(claim?.token){try{await api.worker('fail_media',{asset_id:assetId,token:claim.token});}catch(_){/* Retryable lease; never publish raw. */}}
      if(!res.headersSent){const code=e.message==='AUTH_REQUIRED'?401:e.message==='RATE_LIMITED'?429:e.message==='INVALID_RANGE'?416:e.message==='INVALID_MEDIA'?422:403;res.writeHead(code,{'Content-Type':'application/json'});res.end(JSON.stringify({error:code===401?'AUTH_REQUIRED':code===429?'RATE_LIMITED':code===422?'INVALID_MEDIA':'UNAVAILABLE'}));}
      else res.destroy();
    }finally{
      if(ownsUpload)activeUploads--;
      // Only the mkdtemp child created here is ever deleted, never a user path.
      if(directory && path.dirname(directory)===root)await rm(directory,{recursive:true,force:true});
    }
  });
}
if(process.argv[1] && import.meta.url===pathToFileURL(path.resolve(process.argv[1])).href){
  const cloud=process.env.NEARBY_ENV==='staging';
  const config=cloud?stagingConfig(process.env):localConfig();
  await runFF(process.env.FFMPEG_PATH??'ffmpeg',['-version'],5000);await runFF(process.env.FFPROBE_PATH??'ffprobe',['-version'],5000);
  const server=createGateway({api:makeApi(config),root:cloud?'/tmp/nearby-media':path.resolve('.local/media'),cloud});
  server.requestTimeout=60000;server.headersTimeout=10000;
  const port=cloud?Number(process.env.PORT??10000):54328;
  if(!Number.isInteger(port)||port<1||port>65535)throw Error('INVALID_PORT');
  server.listen(port,cloud?'0.0.0.0':'127.0.0.1',()=>console.log(cloud?'Staging private-media processor ready':'Local private-media gateway ready on loopback port 54328'));
}
