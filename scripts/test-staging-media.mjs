import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {mkdir,mkdtemp,readFile,writeFile,rm} from 'node:fs/promises';
import path from 'node:path';
import {accounts,newAccount,rpc,config,cleanupAccounts} from './staging-api.mjs';
import {makeApi,createGateway} from '../supabase/functions/media/gateway.mjs';
import {runFF} from '../supabase/functions/media/pipeline.mjs';
const hosted=process.argv.includes('--hosted-processor');
await mkdir('.local',{recursive:true});const directory=await mkdtemp(path.resolve('.local','p8-media-'));
const api=makeApi(config),assets=[];let checks=0,server;
let uploadBase=`${config.base}/functions/v1/nearby-media`;
const readBase=uploadBase;
const ok=(value,label)=>{assert.ok(value,label);checks++;};
if(!hosted){server=createGateway({api,root:path.join(directory,'jobs')});server.listen(0,'127.0.0.1');await new Promise(resolve=>server.once('listening',resolve));uploadBase=`http://127.0.0.1:${server.address().port}`;}
try{
  for(let i=0;i<3;i++){
    const account=await newAccount(i);
    if(i<2){const v=await rpc(account.token,'start_visibility',{minutes:30,request_id:randomUUID()});ok((await rpc(account.token,'update_presence',{session_id:v.session_id,sequence:1,latitude:0,longitude:0,accuracy:10,fix_at:new Date(Date.parse(v.server_now)-500).toISOString()})).fresh_until,'Synthetic presence accepted');}
  }
  const [owner,viewer,third]=accounts,ff=process.env.FFMPEG_PATH??'ffmpeg';
  const photo=path.join(directory,'photo.png'),video=path.join(directory,'video.mp4');
  await runFF(ff,['-v','error','-f','lavfi','-i','color=c=teal:s=64x64','-frames:v','1',photo]);
  await runFF(ff,['-v','error','-f','lavfi','-i','color=c=teal:s=64x64:r=10','-t','1','-c:v','libx264','-pix_fmt','yuv420p',video]);
  for(const [kind,mime,file] of [['photo','image/png',photo],['video','video/mp4',video]]){
    const bytes=await readFile(file),asset=await rpc(owner.token,'begin_media',{client_id:randomUUID(),kind,mime,bytes:bytes.length});ok(asset.id,'Media asset initialized');
    if(!hosted){const probe=await fetch(`${readBase}/media/${asset.id}`,{method:'PUT',headers:{Authorization:`Bearer ${owner.token}`,'Content-Type':mime},body:bytes});ok(probe.status===503,'Missing external processor fails closed on hosted upload');}
    const response=await fetch(`${uploadBase}/media/${asset.id}`,{method:'PUT',headers:{Authorization:`Bearer ${owner.token}`,'Content-Type':mime},body:bytes});
    ok(response.status===200,`${hosted?'Hosted':'Local'} FFmpeg validation produced ready media`);await response.arrayBuffer();
    const draft=await rpc(owner.token,'attach_media_draft',{client_id:randomUUID(),asset_id:asset.id,audience:'nearby'});ok((await rpc(owner.token,'publish_story',{story_id:draft.id})).expires_at,'Validated media Story published');
    const read=await fetch(`${readBase}/media/${asset.id}`,{headers:{Authorization:`Bearer ${viewer.token}`,Range:'bytes=0-31'}});
    ok(read.status===206,'Hosted Edge authorizes bounded range');ok((await read.arrayBuffer()).byteLength===32,'Range contains requested byte count');
    const thumb=await fetch(`${readBase}/media/${asset.id}?variant=thumb`,{headers:{Authorization:`Bearer ${viewer.token}`}});ok(thumb.ok,'Hosted thumbnail authorized');await thumb.arrayBuffer();
    ok((await fetch(`${readBase}/media/${asset.id}`,{headers:{Authorization:`Bearer ${third.token}`}})).status===403,'Third-account media denied');
    const main=await rpc(viewer.token,'read_media',{asset_id:asset.id}),thumbnail=await rpc(viewer.token,'read_media',{asset_id:asset.id,variant:'thumb'});
    const raw=await fetch(`${config.base}/storage/v1/object/authenticated/nearby-media/${main.object_key}`,{headers:{apikey:config.pub,Authorization:`Bearer ${viewer.token}`}});ok(!raw.ok,'Direct client Storage read denied');
    assets.push({id:asset.id,main:main.object_key,thumb:thumbnail.object_key});
  }
  const bytes=await readFile(photo),bad=await rpc(owner.token,'begin_media',{client_id:randomUUID(),kind:'photo',mime:'image/jpeg',bytes:bytes.length});
  ok((await fetch(`${uploadBase}/media/${bad.id}`,{method:'PUT',headers:{Authorization:`Bearer ${owner.token}`,'Content-Type':'image/jpeg'},body:bytes})).status===422,'MIME byte mismatch rejected by FFmpeg pipeline');
  ok((await rpc(owner.token,'attach_media_draft',{client_id:randomUUID(),asset_id:bad.id})).error==='MEDIA_NOT_READY','Invalid upload cannot be published');
  await rpc(viewer.token,'block_user',{target:owner.id});
  for(const asset of assets)ok((await fetch(`${readBase}/media/${asset.id}`,{headers:{Authorization:`Bearer ${viewer.token}`,Range:'bytes=0-31'}})).status===403,'Block revokes hosted range access');
}finally{
  if(server){server.closeAllConnections();await new Promise(resolve=>server.close(resolve));}
  try{await cleanupAccounts();}finally{await rm(directory,{recursive:true,force:true});}
}
for(const asset of assets){await assert.rejects(api.get(asset.main));await assert.rejects(api.get(asset.thumb));checks+=2;}
await writeFile('evidence/P8-media.json',JSON.stringify({date:'2026-12-31',checks,processingRuntime:hosted?'external-host':'local Node FFmpeg (hybrid verification only)',reads:'hosted Edge and private Storage',hostedUploads:hosted?'passed':'blocked: processor host not configured; 503 verified',accountAndObjectRemoval:'passed'},null,2)+'\n');
console.log(`STAGING MEDIA ${checks} checks passed: ${hosted?'hosted upload processing':'LOCAL processing with hosted Storage/Edge reads; external upload processing still blocked'}, permissions and hosted cleanup verified.`);
