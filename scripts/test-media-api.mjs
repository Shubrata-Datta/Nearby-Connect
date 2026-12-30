import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {mkdir,mkdtemp,readFile,rm} from 'node:fs/promises';
import path from 'node:path';
import {auth,rpc,config} from './local-api.mjs';
import {makeApi,createGateway} from '../supabase/functions/media/gateway.mjs';
import {runFF} from '../supabase/functions/media/pipeline.mjs';
import {runJobs} from '../supabase/functions/safety/worker.mjs';

await mkdir('.local',{recursive:true});const directory=await mkdtemp(path.resolve('.local','media-wire-'));
const api=makeApi(config),accounts=[];let checks=0;
const server=createGateway({api,root:path.join(directory,'jobs')});server.listen(0,'127.0.0.1');await new Promise(resolve=>server.once('listening',resolve));
const base=`http://127.0.0.1:${server.address().port}`;
function ok(value){assert.ok(value);checks++;}
try{
  for(let i=0;i<3;i++){
    const email=`synthetic-${randomUUID()}@example.invalid`,password=randomUUID()+'aA!9';
    const user=await auth('admin/users',{email,password,email_confirm:true},{admin:true});const session=await auth('token?grant_type=password',{email,password});
    const account={id:user.id,token:session.access_token};accounts.push(account);await rpc(account.token,'save_profile',{display_name:'Synthetic media user',adult:true,terms:'pilot-1'});
    if(i<2){const visibility=await rpc(account.token,'start_visibility',{minutes:30,request_id:randomUUID()});await rpc(account.token,'update_presence',{session_id:visibility.session_id,sequence:1,latitude:0,longitude:0,accuracy:20,fix_at:new Date().toISOString()});}
  }
  const [owner,viewer,third]=accounts,ff=process.env.FFMPEG_PATH??'ffmpeg';
  const photo=path.join(directory,'photo.png'),video=path.join(directory,'video.mp4');
  await runFF(ff,['-v','error','-f','lavfi','-i','color=c=teal:s=64x64','-frames:v','1',photo]);
  await runFF(ff,['-v','error','-f','lavfi','-i','color=c=teal:s=64x64:r=10','-t','1','-c:v','libx264','-pix_fmt','yuv420p',video]);
  const assets=[];
  for(const [kind,mime,file] of [['photo','image/png',photo],['video','video/mp4',video]]){
    const bytes=await readFile(file);const asset=await rpc(owner.token,'begin_media',{client_id:randomUUID(),kind,mime,bytes:bytes.length});ok(asset.id);
    const uploaded=await fetch(`${base}/media/${asset.id}`,{method:'PUT',headers:{Authorization:`Bearer ${owner.token}`,'Content-Type':mime},body:bytes});ok(uploaded.status===200);
    const draft=await rpc(owner.token,'attach_media_draft',{client_id:randomUUID(),asset_id:asset.id,audience:'nearby'});ok((await rpc(owner.token,'publish_story',{story_id:draft.id})).expires_at);
    const headers={Authorization:`Bearer ${viewer.token}`,Range:'bytes=0-31'};
    const read=await fetch(`${base}/media/${asset.id}`,{headers});ok(read.status===206);ok((await read.arrayBuffer()).byteLength===32);
    const thumb=await fetch(`${base}/media/${asset.id}?variant=thumb`,{headers:{Authorization:`Bearer ${viewer.token}`}});ok(thumb.ok);await thumb.arrayBuffer();
    ok((await fetch(`${base}/media/${asset.id}`,{headers:{Authorization:`Bearer ${third.token}`}})).status===403);
    const grant=await rpc(viewer.token,'read_media',{asset_id:asset.id});
    const raw=await fetch(`${config.base}/storage/v1/object/authenticated/nearby-media/${grant.object_key}`,{headers:{apikey:config.pub,Authorization:`Bearer ${viewer.token}`}});ok(!raw.ok);
    assets.push(asset.id);
  }
  const wrong=await readFile(photo),asset=await rpc(owner.token,'begin_media',{client_id:randomUUID(),kind:'photo',mime:'image/jpeg',bytes:wrong.length});
  ok((await fetch(`${base}/media/${asset.id}`,{method:'PUT',headers:{Authorization:`Bearer ${owner.token}`,'Content-Type':'image/jpeg'},body:wrong})).status===422);
  ok((await rpc(owner.token,'attach_media_draft',{client_id:randomUUID(),asset_id:asset.id})).error==='MEDIA_NOT_READY');
  await rpc(viewer.token,'block_user',{target:owner.id});
  for(const id of assets){ok((await fetch(`${base}/media/${id}`,{headers:{Authorization:`Bearer ${viewer.token}`,Range:'bytes=0-31'}})).status===403);}
  console.log(`REAL MEDIA/STORAGE CHECKS ${checks} passed, with validated photo/video and revoked range access.`);
}finally{
  server.closeAllConnections();await new Promise(resolve=>server.close(resolve));
  for(const account of accounts){try{await rpc(account.token,'request_account_deletion',{confirm:'DELETE'});}catch(_){/* A failed deletion remains visible to the operator. */}}
  await runJobs(api);await rm(directory,{recursive:true,force:true});
}
