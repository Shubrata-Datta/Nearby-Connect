import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {mkdir,mkdtemp,readFile,writeFile,rm} from 'node:fs/promises';
import path from 'node:path';
import {accounts,newAccount,rpc,config,cleanupAccounts,invokeWorker} from './staging-api.mjs';
import {makeApi,createGateway} from '../supabase/functions/media/gateway.mjs';
import {runFF,probeFile,detectMime} from '../supabase/functions/media/pipeline.mjs';
import {processorOrigin} from '../supabase/functions/_shared/deployment.mjs';
import {addSyntheticGpsExif,expireFixtureStory,fixtureMediaObjects} from './staging-media-fixtures.mjs';
const hosted=process.argv.includes('--hosted-processor');
await mkdir('.local',{recursive:true});const directory=await mkdtemp(path.resolve('.local','p8-media-'));
const api=makeApi(config),assets=[],results=[];let checks=0,server,objects=[],processor;
let uploadBase=`${config.base}/functions/v1/nearby-media`;
const readBase=uploadBase;
const ok=(value,label)=>{assert.ok(value,label);checks++;results.push(label);};
const headers=token=>({Authorization:`Bearer ${token}`});
async function mediaFetch(id,token,options={}){
  return fetch(`${readBase}/media/${id}${options.thumb?'?variant=thumb':''}`,{method:options.method??'GET',signal:AbortSignal.timeout(130000),headers:{...(token?headers(token):{}),...options.headers},body:options.body});
}
async function absent(bucket,key){
  const r=await fetch(`${config.base}/storage/v1/object/authenticated/${bucket}/${encodeURIComponent(key)}`,{signal:AbortSignal.timeout(15000),headers:{apikey:config.secret,...(config.secret.startsWith('eyJ')?headers(config.secret):{})}});
  if(r.ok){await r.arrayBuffer();return false;}
  const error=await r.json().catch(()=>({}));
  assert.ok(r.status===404||(r.status===400&&String(error.statusCode)==='404'),'Storage must report missing object, not an authentication failure');
  return true;
}
async function refreshPresence(){
  for(const account of accounts.slice(0,2)){
    const state=await rpc(account.token,'visibility_state');
    const sample=await rpc(account.token,'update_presence',{session_id:account.visibility.session_id,sequence:++account.sequence,latitude:0,longitude:0,accuracy:10,fix_at:new Date(Date.parse(state.server_now)-500).toISOString()});
    assert.ok(sample.fresh_until,'Synthetic foreground fixture remains fresh');
  }
}
if(!hosted){server=createGateway({api,root:path.join(directory,'jobs')});server.listen(0,'127.0.0.1');await new Promise(resolve=>server.once('listening',resolve));uploadBase=`http://127.0.0.1:${server.address().port}`;}
try{
  if(hosted){
    const env=await readFile('.local/staging-processor.env','utf8');
    processor=processorOrigin(/^NEARBY_PROCESSOR_URL=(.+)$/m.exec(env)?.[1]?.trim());
    assert.ok(processor,'Configure the verified processor before hosted testing');
    const health=await fetch(`${processor}/healthz`,{redirect:'error',signal:AbortSignal.timeout(120000)});
    ok(health.status===200&&(await health.json()).ready===true,'Hosted processor health verified');
  }
  for(let i=0;i<3;i++){
    const account=await newAccount(i);
    if(i<2){const v=await rpc(account.token,'start_visibility',{minutes:30,request_id:randomUUID()});account.visibility=v;account.sequence=1;ok((await rpc(account.token,'update_presence',{session_id:v.session_id,sequence:1,latitude:0,longitude:0,accuracy:10,fix_at:new Date(Date.parse(v.server_now)-500).toISOString()})).fresh_until,'Synthetic presence accepted');}
  }
  const [owner,viewer,third]=accounts,ff=process.env.FFMPEG_PATH??'ffmpeg';
  const png=path.join(directory,'photo.png'),plain=path.join(directory,'plain.jpg'),photo=path.join(directory,'gps.jpg'),video=path.join(directory,'video.mp4');
  await runFF(ff,['-v','error','-f','lavfi','-i','color=c=teal:s=64x64','-frames:v','1',png]);
  await runFF(ff,['-v','error','-i',png,'-frames:v','1',plain]);
  await writeFile(photo,addSyntheticGpsExif(await readFile(plain)));
  await runFF(ff,['-v','error','-f','lavfi','-i','color=c=teal:s=64x64:r=10','-f','lavfi','-i','anullsrc=channel_layout=stereo:sample_rate=48000','-t','1','-metadata','location=+00.0000+000.0000/','-c:v','libx264','-c:a','aac','-pix_fmt','yuv420p',video]);
  ok((await readFile(photo)).includes(Buffer.from('Exif\0\0')),'Photo input contains a real synthetic GPS EXIF segment');
  ok(Object.keys((await probeFile(video)).format.tags??{}).some(k=>/location|gps/i.test(k)),'Video input contains a synthetic location tag');
  for(const [kind,mime,file] of [['photo','image/jpeg',photo],['video','video/mp4',video]]){
    await refreshPresence();
    const bytes=await readFile(file),asset=await rpc(owner.token,'begin_media',{client_id:randomUUID(),kind,mime,bytes:bytes.length});ok(asset.id,'Media asset initialized');
    ok((await mediaFetch(asset.id,undefined)).status===401,'Anonymous media access denied');
    ok((await mediaFetch(asset.id,third.token,{method:'PUT',headers:{'Content-Type':mime},body:bytes})).status===403,'Other-account upload denied at Edge');
    if(hosted){
      ok((await fetch(`${processor}/media/${asset.id}`,{signal:AbortSignal.timeout(15000)})).status===401,'Direct processor requires authentication');
      ok((await fetch(`${processor}/media/${asset.id}`,{method:'PUT',signal:AbortSignal.timeout(15000),headers:{...headers(third.token),'Content-Type':mime},body:bytes})).status===403,'Direct processor independently denies another account upload');
    }
    const upload=()=>fetch(`${uploadBase}/media/${asset.id}`,{method:'PUT',signal:AbortSignal.timeout(130000),headers:{...headers(owner.token),'Content-Type':mime},body:bytes});
    const response=await upload();
    ok(response.status===200,`${hosted?'Hosted':'Local'} FFmpeg validation produced ready ${kind}`);ok((await response.json()).state==='ready','Upload confirms sanitized ready state');
    const repeated=await upload();ok(repeated.status===200&&(await repeated.json()).state==='ready','Ready upload retry is idempotent');
    const draft=await rpc(owner.token,'attach_media_draft',{client_id:randomUUID(),asset_id:asset.id,audience:'nearby'});
    const before=await rpc(owner.token,'visibility_state'),published=await rpc(owner.token,'publish_story',{story_id:draft.id});ok(published.expires_at,'Validated media Story published');
    const lifetime=Date.parse(published.expires_at)-Date.parse(before.server_now);
    ok(lifetime>=86400000&&lifetime<86415000,'Server publication expiry is 24 hours from publication');
    ok((await rpc(owner.token,'publish_story',{story_id:draft.id})).expires_at===published.expires_at,'Story retry cannot extend expiry');
    const read=await fetch(`${readBase}/media/${asset.id}`,{headers:{Authorization:`Bearer ${viewer.token}`,Range:'bytes=0-31'}});
    ok(read.status===206,'Hosted Edge authorizes bounded range');ok((await read.arrayBuffer()).byteLength===32,'Range contains requested byte count');
    ok(read.headers.get('cache-control')==='no-store, private, max-age=0'&&read.headers.get('x-content-type-options')==='nosniff','Media response forbids shared caching and MIME sniffing');
    ok((await mediaFetch(asset.id,viewer.token,{headers:{Range:'bytes=0-99999999'}})).status===416,'Oversized byte range denied');
    ok((await mediaFetch(asset.id,viewer.token,{headers:{Origin:'https://synthetic.invalid'}})).status===403,'Browser Origin denied for native-only media');
    const download=await mediaFetch(asset.id,viewer.token);ok(download.status===200,'Full hosted media download authorized');
    const cleanBytes=Buffer.from(await download.arrayBuffer()),cleanFile=path.join(directory,`download-${kind}`);await writeFile(cleanFile,cleanBytes);
    ok(detectMime(cleanBytes)===(kind==='photo'?'image/jpeg':'video/mp4'),'Hosted output has the sanitized format');
    const probe=await probeFile(cleanFile);
    const tags=[probe.format?.tags??{},...probe.streams.map(s=>s.tags??{})];
    ok(!tags.some(t=>Object.keys(t).some(k=>/location|gps/i.test(k))),'Downloaded hosted output has no GPS or location tags');
    if(kind==='photo')ok(!cleanBytes.includes(Buffer.from('Exif\0\0')),'Hosted photo removed the GPS EXIF block');
    else{ok(Number(probe.format.duration)<=15,'Hosted video respects duration limit');ok(probe.streams.some(s=>s.codec_type==='audio'&&s.codec_name==='aac'),'Hosted video retains sanitized AAC audio');}
    const thumb=await fetch(`${readBase}/media/${asset.id}?variant=thumb`,{headers:{Authorization:`Bearer ${viewer.token}`}});ok(thumb.ok,'Hosted thumbnail authorized');
    const thumbFile=path.join(directory,`thumb-${kind}.jpg`);await writeFile(thumbFile,Buffer.from(await thumb.arrayBuffer()));
    const thumbProbe=await probeFile(thumbFile);ok(thumbProbe.streams.every(s=>s.width<=256&&s.height<=256),'Hosted thumbnail dimensions are bounded');
    ok((await fetch(`${readBase}/media/${asset.id}`,{headers:{Authorization:`Bearer ${third.token}`}})).status===403,'Third-account media denied');
    const main=await rpc(viewer.token,'read_media',{asset_id:asset.id}),thumbnail=await rpc(viewer.token,'read_media',{asset_id:asset.id,variant:'thumb'});
    const raw=await fetch(`${config.base}/storage/v1/object/authenticated/nearby-media/${main.object_key}`,{headers:{apikey:config.pub,Authorization:`Bearer ${viewer.token}`}});ok(!raw.ok,'Direct client Storage read denied');
    assets.push({id:asset.id,story:draft.id,main:main.object_key,thumb:thumbnail.object_key});
    console.log(`STAGING MEDIA ${kind} processed, downloaded and sanitized; privacy checks passed.`);
  }
  const bytes=await readFile(png),bad=await rpc(owner.token,'begin_media',{client_id:randomUUID(),kind:'photo',mime:'image/jpeg',bytes:bytes.length});
  ok((await fetch(`${uploadBase}/media/${bad.id}`,{method:'PUT',headers:{Authorization:`Bearer ${owner.token}`,'Content-Type':'image/jpeg'},body:bytes})).status===422,'MIME byte mismatch rejected by FFmpeg pipeline');
  ok((await rpc(owner.token,'attach_media_draft',{client_id:randomUUID(),asset_id:bad.id})).error==='MEDIA_NOT_READY','Invalid upload cannot be published');
  const malformed=Buffer.from([255,216,255,0]),broken=await rpc(owner.token,'begin_media',{client_id:randomUUID(),kind:'photo',mime:'image/jpeg',bytes:malformed.length});
  const rejected=await fetch(`${uploadBase}/media/${broken.id}`,{method:'PUT',signal:AbortSignal.timeout(130000),headers:{...headers(owner.token),'Content-Type':'image/jpeg'},body:malformed});
  ok([403,422].includes(rejected.status),'Malformed JPEG rejected by bounded probe');await rejected.arrayBuffer();
  ok((await rpc(owner.token,'attach_media_draft',{client_id:randomUUID(),asset_id:broken.id})).error==='MEDIA_NOT_READY','Malformed upload remains unpublishable');
  const long=path.join(directory,'long.mp4');await runFF(ff,['-v','error','-f','lavfi','-i','color=c=teal:s=64x64:r=1','-t','16','-c:v','libx264',long]);
  const longBytes=await readFile(long),tooLong=await rpc(owner.token,'begin_media',{client_id:randomUUID(),kind:'video',mime:'video/mp4',bytes:longBytes.length});
  ok((await fetch(`${uploadBase}/media/${tooLong.id}`,{method:'PUT',signal:AbortSignal.timeout(130000),headers:{...headers(owner.token),'Content-Type':'video/mp4'},body:longBytes})).status===422,'Video over 15 seconds rejected before publication');
  ok((await rpc(owner.token,'attach_media_draft',{client_id:randomUUID(),asset_id:tooLong.id})).error==='MEDIA_NOT_READY','Overlong upload remains unpublishable');
  ok((await rpc(owner.token,'begin_media',{client_id:randomUUID(),kind:'photo',mime:'image/jpeg',bytes:8388609})).error==='INVALID_INPUT','Oversized photo rejected before upload');
  ok((await rpc(owner.token,'begin_media',{client_id:randomUUID(),kind:'photo',mime:'image/jpeg',bytes:10})).error==='RATE_LIMITED','Backend upload rate limit remains enforced');
  objects=await fixtureMediaObjects(owner);ok(objects.length===5,'All five media fixtures captured for exact Storage cleanup verification');
  await rpc(viewer.token,'block_user',{target:owner.id});
  for(const asset of assets)ok((await fetch(`${readBase}/media/${asset.id}`,{headers:{Authorization:`Bearer ${viewer.token}`,Range:'bytes=0-31'}})).status===403,'Block revokes hosted range access');
  await rpc(viewer.token,'unblock_user',{target:owner.id});await refreshPresence();
  const [image,movie]=assets;
  await rpc(owner.token,'delete_story',{story_id:image.story});
  ok((await rpc(owner.token,'open_story',{story_id:image.story})).error==='UNAVAILABLE','Deleted Story reference denied');
  for(const thumb of [false,true])ok((await mediaFetch(image.id,owner.token,{thumb})).status===403,'Story deletion revokes owner original and thumbnail');
  await rpc(owner.token,'discard_media',{asset_id:image.id});await invokeWorker();
  ok(await absent('nearby-media',image.main),'Hosted worker physically removed deleted photo');ok(await absent('nearby-media',image.thumb),'Hosted worker physically removed deleted thumbnail');
  const stillLive=await mediaFetch(movie.id,owner.token);ok(stillLive.status===200,'Independent live video survives cleanup');await stillLive.arrayBuffer();
  await expireFixtureStory(owner,movie.story,movie.id);
  ok((await rpc(owner.token,'open_story',{story_id:movie.story})).error==='UNAVAILABLE','Expired synthetic Story reference denied');
  ok((await rpc(owner.token,'publish_story',{story_id:movie.story})).error==='UNAVAILABLE','Expired Story retry cannot revive it');
  for(const token of [owner.token,viewer.token])for(const thumb of [false,true])ok((await mediaFetch(movie.id,token,{thumb,headers:{Range:'bytes=0-31'}})).status===403,'Expiry revokes original, thumbnail and range for owner and viewer');
  const stored=await api.get(movie.main);ok(stored.ok,'Expiry access denial precedes physical object removal');await stored.arrayBuffer();
  await rpc(owner.token,'discard_media',{asset_id:movie.id});await invokeWorker();
  ok(await absent('nearby-media',movie.main),'Expired test video purged after normal owner discard');ok(await absent('nearby-media',movie.thumb),'Expired test thumbnail purged after normal owner discard');
}finally{
  if(server){server.closeAllConnections();await new Promise(resolve=>server.close(resolve));}
  try{await cleanupAccounts();}finally{await rm(directory,{recursive:true,force:true});}
}
for(const asset of objects)for(const [bucket,key] of [['nearby-staging',asset.staging_key],['nearby-media',asset.object_key],['nearby-media',asset.thumb_key]])ok(await absent(bucket,key),'All fixture raw/output/thumbnail objects absent after secure account deletion');
const evidence={date:'2026-12-31',checks,results,processingRuntime:hosted?'Render Node FFmpeg/FFprobe':'local Node FFmpeg (hybrid verification only)',processorOrigin:hosted?processor:null,fixtureGeneration:'local FFmpeg creates synthetic inputs; no local upload gateway in hosted mode',reads:'hosted Edge and private Storage',hostedUploads:hosted?'passed':'not exercised in hybrid mode',metadataRemoval:'real synthetic JPEG GPS EXIF and MP4 location tags removed; AAC audio retained',storyExpiry:'passed with one fresh owned synthetic Story backdated under strict account/run/asset guards; no shared clock/schema changes; actual 24-hour wait not run',accountAndObjectRemoval:'passed',rawAndOutputObjectsChecked:objects.length*3};
const output=JSON.stringify(evidence,null,2)+'\n';
await writeFile(`evidence/P8-media-${hosted?'hosted':'hybrid'}.json`,output);if(hosted)await writeFile('evidence/P8-media.json',output);
console.log(`STAGING MEDIA ${checks} checks passed: ${hosted?'hosted upload processing':'LOCAL processing with hosted Storage/Edge reads'}, metadata/privacy/expiry and hosted cleanup verified.`);
