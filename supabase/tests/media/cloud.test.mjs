import test from 'node:test';
import assert from 'node:assert/strict';
import {stagingConfig,stagingOrigin,processorOrigin} from '../../functions/_shared/deployment.mjs';
import {serviceApi} from '../../functions/_shared/service-api.mjs';
import {mediaHandler,mediaRange} from '../../functions/_shared/media-handler.mjs';
import {workerHandler} from '../../functions/_shared/worker-handler.mjs';
import {runJobs} from '../../functions/_shared/jobs.mjs';
import {workerHeaders} from '../../../scripts/staging-worker-auth.mjs';

const id='00000000-0000-0000-0000-000000000001';
const config={NEARBY_ENV:'staging',SUPABASE_URL:stagingOrigin,SUPABASE_PUBLISHABLE_KEY:'sb_publishable_synthetic',SUPABASE_SERVICE_ROLE_KEY:'sb_secret_synthetic'};
test('P8 hosted runtime accepts only the verified staging project and server key types',()=>{
  assert.equal(stagingConfig(config).base,stagingOrigin);
  for(const change of [{NEARBY_ENV:'local'},{SUPABASE_URL:'http://localhost:54321'},{SUPABASE_URL:'https://other.supabase.co'},{SUPABASE_URL:stagingOrigin+'/path'},{SUPABASE_SERVICE_ROLE_KEY:'sb_publishable_public'},{SUPABASE_PUBLISHABLE_KEY:'sb_secret_private'}])assert.throws(()=>stagingConfig({...config,...change}));
  assert.equal(processorOrigin('https://synthetic.onrender.com'),'https://synthetic.onrender.com');
  for(const value of ['http://synthetic.onrender.com','https://localhost','https://synthetic.onrender.com/path','https://synthetic.onrender.com/?target=outside','https://synthetic.onrender.com.evil.invalid'])assert.throws(()=>processorOrigin(value));
});
test('P8 privileged transport uses secret apikey; sensitive RPC uses caller token',async()=>{
  const seen=[];const api=serviceApi(stagingConfig(config),async(url,options)=>{seen.push({url,options});return Response.json({});});
  await api.worker('deletion_candidates');await api.call('read_media',{asset_id:id},'synthetic-user');
  assert.equal(seen[0].options.headers.apikey,'sb_secret_synthetic');assert.equal(seen[0].options.headers.Authorization,undefined);
  assert.equal(seen[1].options.headers.apikey,'sb_publishable_synthetic');assert.equal(seen[1].options.headers.Authorization,'Bearer synthetic-user');
});
test('P8 cloud worker denies ordinary callers before touching jobs',async()=>{
  let calls=0;let claimed=false;const api={worker:async(op)=>{calls++;if(op==='claim_cloud_tick'){const fresh=!claimed;claimed=true;return {claimed:fresh};}return {items:[]};}};
  const token='a'.repeat(64),handler=workerHandler(api,token);
  for(const headers of [{},{Authorization:'Bearer synthetic-user'},{'x-nearby-worker':'b'.repeat(64)}])assert.equal((await handler(new Request('https://synthetic.invalid',{method:'POST',headers}))).status,401);
  assert.equal(calls,0);
  const headers=workerHeaders(token);
  const result=await handler(new Request('https://synthetic.invalid',{method:'POST',headers}));
  assert.deepEqual(await result.json(),{purged:0,deleted:0,retry:0});
  assert.equal((await handler(new Request('https://synthetic.invalid',{method:'POST',headers}))).status,409);
  assert.equal((await handler(new Request('https://synthetic.invalid',{method:'POST',headers:workerHeaders(token,{time:1})}))).status,401);
});
test('P8 failed media purge does not prevent independent media or account cleanup',async()=>{
  const done=[];const api={worker:async(op,args)=>op==='purge_candidates'?{items:[{id:'bad',staging_key:'bad'},{id:'good',staging_key:'good',object_key:'main',thumb_key:'thumb'}]}:op==='deletion_candidates'?{items:[{id:'job',user_id:id}]}:(done.push([op,args]),{}),remove:async(bucket,keys)=>{if(keys[0]==='bad')throw Error('retry');},deleteUser:async()=>{}};
  assert.deepEqual(await runJobs(api),{purged:1,deleted:1,retry:1});
  assert.ok(done.some(([op,args])=>op==='purge_complete'&&args.asset_id==='good'));
});
function fakeApi(){return {user:async(token)=>{if(token!=='synthetic')throw Error('AUTH_REQUIRED');return {id:'owner'};},call:async(op)=>op==='media_upload_info'?{owner:'owner',kind:'photo',mime:'image/jpeg',bytes:3}:{object_key:'private-key',mime:'image/jpeg'},get:async()=>new Response(new Uint8Array(150000))};}
const request=(method='GET',extra={})=>new Request(`${stagingOrigin}/functions/v1/nearby-media/media/${id}`,{method,headers:{Authorization:'Bearer synthetic',...extra}});
test('P8 Edge media gateway authenticates, fails closed without processor and never publishes raw data',async()=>{
  const handler=mediaHandler(fakeApi());
  assert.equal((await handler(new Request(`${stagingOrigin}/functions/v1/nearby-media/media/${id}`))).status,401);
  assert.equal((await handler(request('PUT'))).status,503);
  assert.equal((await handler(request('GET',{Origin:'https://outside.invalid'}))).status,403);
  assert.equal((await handler(request('GET',{Range:'bytes=0-99999999'}))).status,416);
  const response=await handler(request());assert.equal(response.status,200);assert.equal(response.headers.get('cache-control'),'no-store, private, max-age=0');
  assert.equal((await response.arrayBuffer()).byteLength,150000);
  const edgePath=await handler(new Request(`${stagingOrigin}/nearby-media/media/${id}`,{headers:{Authorization:'Bearer synthetic'}}));
  assert.equal(edgePath.status,200);await edgePath.arrayBuffer();
});
test('P8 Edge streaming rechecks every bounded chunk and stops after revocation',async()=>{
  const api=fakeApi();let calls=0;
  api.call=async()=>{if(++calls===3)throw Error('UNAVAILABLE');return {object_key:'key',mime:'video/mp4'};};
  const response=await mediaHandler(api)(request());
  await assert.rejects(response.arrayBuffer());assert.equal(calls,3);
});
test('P8 upload forwards only an authorized asset to fixed HTTPS processor without redirects',async()=>{
  let seen;const handler=mediaHandler(fakeApi(),{processorUrl:'https://synthetic.onrender.com',fetcher:async(url,options)=>{seen={url,options};return Response.json({state:'ready'});}});
  const result=await handler(request('PUT',{'Content-Type':'image/jpeg'}));assert.equal(result.status,200);
  assert.equal(seen.url,`https://synthetic.onrender.com/media/${id}`);assert.equal(seen.options.redirect,'error');assert.equal(seen.options.headers.Authorization,'Bearer synthetic');
  assert.equal(mediaRange('bytes=100-'),'bytes=100-1048675');
});
