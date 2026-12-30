import pg from 'pg';
import fs from 'node:fs/promises';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';

const url=process.env.LOCAL_DATABASE_URL ?? 'postgresql://postgres@127.0.0.1:55432/nearby_test';
if(!['127.0.0.1','localhost','::1'].includes(new URL(url).hostname)) throw Error('Only a disposable loopback database is allowed');
const db=new pg.Client({connectionString:url});
await db.connect();
await db.query("set timezone='UTC'; set statement_timeout='15s'");
if(process.argv.includes('--native-bootstrap')) {
  const {rows:[{exists}]}=await db.query("select exists(select 1 from pg_namespace where nspname='auth')");
  assert.equal(exists,false,'Native harness requires an EMPTY database');
  await db.query(await fs.readFile('scripts/fixtures/native_bootstrap.sql','utf8'));
}
if(process.argv.includes('--native-bootstrap') || process.argv.includes('--migrate')) {
  for(const file of (await fs.readdir('supabase/migrations')).filter(f=>f.endsWith('.sql')).sort()) {
    const sql=await fs.readFile(`supabase/migrations/${file}`,'utf8');
    await db.query('begin');
    try {await db.query(sql);await db.query('commit');console.log(`MIGRATION PASS ${file}`);}
    catch(e){await db.query('rollback');console.error(`MIGRATION FAIL ${file}: ${e.message}`);throw e;}
  }
}
const users=[randomUUID(),randomUUID(),randomUUID()];
const sessions=users.map(()=>randomUUID());
async function as(index,operation,payload={}) {
  await db.query('set local role authenticated');
  await db.query("select set_config('request.jwt.claims',$1,true)",[JSON.stringify({sub:users[index],session_id:sessions[index],role:'authenticated',iat:Math.floor(Date.now()/1000)})]);
  try {return (await db.query('select public.nearby($1,$2) result',[operation,payload])).rows[0].result;}
  finally {try {await db.query('reset role');} catch { /* preserve the original SQL failure */ }}
}
async function setup() {
  for(let i=0;i<users.length;i++) {
    await db.query('insert into auth.users(id,email,email_confirmed_at) values($1,$2,now())',[users[i],`synthetic-${i}@example.invalid`]);
    await db.query('insert into auth.sessions(id,user_id,created_at) values($1,$2,now())',[sessions[i],users[i]]);
    assert.equal((await as(i,'save_profile',{display_name:['মিনা','Rafi','Tuli'][i],terms:'pilot-1',adult:true})).onboarded,true);
  }
}
let count=0;
async function check(name,fn){await db.query('begin');try{await setup();await fn();count++;console.log(`PASS ${name}`);}finally{await db.query('rollback');}}
async function visible(i,distance=0){
  const r=await as(i,'start_visibility',{minutes:30,request_id:randomUUID()});assert.ok(r.session_id,JSON.stringify(r));
  const p=(await db.query("select extensions.st_x(p::extensions.geometry) lon,extensions.st_y(p::extensions.geometry) lat from (select extensions.st_project('SRID=4326;POINT(0 0)'::extensions.geography,$1::double precision,0::double precision) p) q",[distance])).rows[0];
  const fixAt=(await db.query('select now() at_time')).rows[0].at_time.toISOString();
  const update=await as(i,'update_presence',{session_id:r.session_id,sequence:1,latitude:p.lat,longitude:p.lon,accuracy:20,fix_at:fixAt});assert.ok(update.fresh_until,JSON.stringify(update));
  return r;
}
await check('T07 T08 verified profile ownership and protected fields',async()=>{
  assert.equal((await as(0,'save_profile',{display_name:'x',status:'active'})).error,'INVALID_INPUT');
  await db.query("update private.accounts set status='suspended' where id=$1",[users[0]]);
  assert.equal((await as(0,'bootstrap')).error,'ACCOUNT_UNAVAILABLE');
  await db.query('delete from auth.sessions where id=$1',[sessions[1]]);
  assert.equal((await as(1,'bootstrap')).error,'AUTH_REQUIRED');
});
await check('T11 raw tables and arbitrary search inputs denied',async()=>{
  for(const table of ['profiles','accounts','current_locations','visibility']) {
    assert.equal((await db.query("select has_table_privilege('authenticated',$1,'select') allowed",[`private.${table}`])).rows[0].allowed,false);
  }
  assert.equal((await db.query("select has_function_privilege('anon','public.nearby(text,jsonb)','execute') allowed")).rows[0].allowed,false);
  assert.equal((await as(0,'list_nearby',{radius:1000})).error,'INVALID_INPUT');
  assert.equal((await as(0,'list_nearby',{viewer:users[1]})).error,'INVALID_INPUT');
  await as(2,'block_user',{target:users[0]});assert.equal((await as(2,'list_blocks')).items.length,0,'Unknown IDs cannot be converted into profile lookups by blocking');
});
for(const metres of [499,500,501]) await check(`T09 geodesic boundary ${metres}m`,async()=>{
  await visible(0);await visible(1,metres);
  const actual=+(await db.query('select extensions.st_distance(a.point,b.point) d from private.current_locations a,private.current_locations b where a.user_id=$1 and b.user_id=$2',users.slice(0,2))).rows[0].d;
  assert.ok(Math.abs(actual-metres)<0.00001);
  const list=await as(0,'list_nearby');assert.equal(list.items.length,metres<=500?1:0,JSON.stringify(list));
  if(list.items.length) assert.deepEqual(Object.keys(list.items[0]).sort(),['avatar_id','bio','display_name','id','interests','label']);
});
await check('T10 T13 stale presence, cancellation and supersession',async()=>{
  const v=await visible(0);await visible(1,320);
  await db.query("update private.current_locations set received_at=now()-interval '90 seconds' where user_id=$1",[users[1]]);
  assert.equal((await as(0,'list_nearby')).items.length,0);
  assert.deepEqual(await as(0,'end_visibility',{session_id:v.session_id,sequence:3}),{});
  const old=await as(0,'update_presence',{session_id:v.session_id,sequence:2,latitude:0,longitude:0,accuracy:20,fix_at:new Date().toISOString()});assert.equal(old.error,'PRESENCE_EXPIRED');
  const next=await as(0,'start_visibility',{minutes:15,request_id:randomUUID()});
  assert.equal((await as(0,'end_visibility',{session_id:v.session_id,sequence:100})).error,'PRESENCE_EXPIRED');
  assert.equal((await as(0,'visibility_state')).session_id,next.session_id);
});
async function chat(){await visible(0);await visible(1,320);const r=await as(0,'request_chat',{target:users[1]});assert.ok(r.request_id,JSON.stringify(r));const c=await as(1,'respond_chat',{request_id:r.request_id,action:'accept'});assert.ok(c.conversation_id,JSON.stringify(c));return c.conversation_id;}
await check('T15 pending consent, reverse uniqueness and recipient-only acceptance',async()=>{
  await visible(0);await visible(1,320);
  assert.equal((await as(0,'request_chat',{target:users[0]})).error,'UNAVAILABLE');
  const r=await as(0,'request_chat',{target:users[1]});
  assert.equal((await as(1,'request_chat',{target:users[0]})).request_id,r.request_id);
  assert.equal((await as(0,'respond_chat',{request_id:r.request_id,action:'accept'})).error,'UNAVAILABLE');
  assert.equal((await as(0,'send_message',{conversation_id:randomUUID(),client_id:randomUUID(),body:'test'})).error,'UNAVAILABLE');
  assert.equal((await db.query('select count(*) n from private.messages')).rows[0].n,'0');
});
await check('T16 decline cooldown and expired acceptance',async()=>{
  await visible(0);await visible(1,320);const r=await as(0,'request_chat',{target:users[1]});
  await as(1,'respond_chat',{request_id:r.request_id,action:'decline'});
  assert.equal((await as(0,'request_chat',{target:users[1]})).error,'COOLDOWN');
  assert.equal((await as(1,'respond_chat',{request_id:r.request_id,action:'accept'})).error,'UNAVAILABLE');
});
await check('T17 T18 accepted chat persists, sends deduplicate and third account denied',async()=>{
  const cid=await chat();
  await db.query('delete from private.current_locations');
  const args={conversation_id:cid,client_id:randomUUID(),body:'হ্যালো @fictional https://example.invalid'};
  const first=await as(0,'send_message',args),retry=await as(0,'send_message',args);
  assert.equal(first.id,retry.id);assert.equal((await as(1,'list_messages',{conversation_id:cid})).items.length,1);
  assert.equal((await as(2,'list_messages',{conversation_id:cid})).error,'UNAVAILABLE');
  assert.equal((await as(2,'send_message',{...args,client_id:randomUUID()})).error,'UNAVAILABLE');
  await db.query('set local role authenticated');
  await db.query("select set_config('request.jwt.claims',$1,true)",[JSON.stringify({sub:users[2],session_id:sessions[2]})]);
  assert.equal((await db.query('select * from realtime.messages')).rows.length,0);await db.query('reset role');
  const invalidations=(await db.query("select payload from realtime.messages where topic=any($1::text[])",[users.map(id=>`inbox:${id}`)])).rows;
  assert.ok(invalidations.length>0,'Server notifications must actually be stored');
  for(const {payload} of invalidations){assert.deepEqual(Object.keys(payload),['id']);assert.match(payload.id,/^[0-9a-f-]{36}$/);}
});
await check('T19 separate friendship and unfriend preserves chat',async()=>{
  const cid=await chat();assert.equal((await as(0,'get_profile_card',{target:users[1]})).friendship,false);
  const f=await as(0,'request_friend',{target:users[1]});assert.equal((await as(0,'get_profile_card',{target:users[1]})).friendship,false);
  assert.equal((await as(0,'respond_friend',{request_id:f.request_id,action:'accept'})).error,'UNAVAILABLE');
  await as(1,'respond_friend',{request_id:f.request_id,action:'accept'});
  assert.equal((await as(0,'get_profile_card',{target:users[1]})).friendship,true);
  await as(0,'unfriend',{target:users[1]});
  assert.equal((await as(0,'get_profile_card',{target:users[1]})).friendship,false);
  assert.ok(!(await as(0,'list_messages',{conversation_id:cid})).error);
});
await check('T20 both block directions and fresh consent after unblock',async()=>{
  const cid=await chat();await as(0,'block_user',{target:users[1]});await as(1,'block_user',{target:users[0]});
  await as(0,'unblock_user',{target:users[1]});
  assert.equal((await as(0,'list_messages',{conversation_id:cid})).error,'UNAVAILABLE');
  assert.equal((await as(0,'request_chat',{target:users[1]})).error,'UNAVAILABLE');
  await as(1,'unblock_user',{target:users[0]});
  assert.equal((await as(0,'list_messages',{conversation_id:cid})).error,'UNAVAILABLE');
  const r=await as(0,'request_chat',{target:users[1]});const next=await as(1,'respond_chat',{request_id:r.request_id,action:'accept'});
  assert.ok(next.conversation_id);assert.notEqual(next.conversation_id,cid);
});
const fixture=JSON.parse(await fs.readFile('spec/rule_cases.json','utf8'));
for(const item of fixture.suites.find(s=>s.id==='N').cases) await check(`${item.id} ${item.name}`,async()=>{
  const v={...fixture.suites.find(s=>s.id==='N').defaults,...item.overrides};
  await visible(0);await visible(1,v.distance_m);
  if(!v.both_active)await db.query("update private.accounts set status='suspended' where id=$1",[users[1]]);
  for(const [i,prefix] of [[0,'viewer'],[1,'author']]){
    if(!v[`${prefix}_visible`])await db.query('update private.visibility set foreground=false where user_id=$1',[users[i]]);
    await db.query("update private.current_locations set received_at=now()-make_interval(secs=>$2) where user_id=$1",[users[i],v[`${prefix}_receipt_age_s`]]);
    await db.query("update private.visibility set until_at=now()+make_interval(secs=>$2) where user_id=$1",[users[i],v[`${prefix}_remaining_s`]]);
  }
  if(!v.accurate_samples)await db.query('delete from private.current_locations where user_id=$1',[users[1]]);
  if(v.blocked_by_viewer)await as(0,'block_user',{target:users[1]});if(v.blocked_by_author)await as(1,'block_user',{target:users[0]});
  const author=v.author_id===v.viewer_id?users[0]:users[1];
  assert.equal((await db.query('select private.nearby_pair($1,$2) allowed',[users[0],author])).rows[0].allowed,item.expected.eligible);
});
await check('T22 T23 T24 story audience, replies, expiry and idempotent publish',async()=>{
  await visible(0);await visible(1,320);
  const draft=await as(0,'create_draft',{client_id:randomUUID(),body:'Synthetic badminton story',audience:'friends'});
  const published=await as(0,'publish_story',{story_id:draft.id});assert.ok(published.expires_at,JSON.stringify(published));
  assert.equal((await as(1,'open_story',{story_id:draft.id})).error,'UNAVAILABLE');
  const near=await as(0,'create_draft',{client_id:randomUUID(),body:'Nearby story',audience:'nearby'});await as(0,'publish_story',{story_id:near.id});
  assert.equal((await as(1,'open_story',{story_id:near.id})).may_capture,false);
  const reply=await as(1,'reply_story',{story_id:near.id});assert.equal(reply.sent,false);
  assert.equal((await db.query('select count(*) n from private.messages')).rows[0].n,'0');
  const c=await as(0,'respond_chat',{request_id:reply.request_id,action:'accept'});
  const f=await as(0,'request_friend',{target:users[1]});await as(1,'respond_friend',{request_id:f.request_id,action:'accept'});
  assert.equal((await as(1,'open_story',{story_id:near.id})).may_capture,true);
  await db.query('delete from private.current_locations');
  assert.equal((await as(1,'open_story',{story_id:near.id})).error,'UNAVAILABLE');
  assert.ok((await as(1,'open_story',{story_id:draft.id})).id);
  assert.equal((await as(0,'publish_story',{story_id:draft.id})).expires_at,published.expires_at);
  await db.query("update private.stories set published_at=now()-interval '24 hours',expires_at=now() where id=$1",[draft.id]);
  assert.equal((await as(1,'open_story',{story_id:draft.id})).error,'UNAVAILABLE');
  assert.ok(!(await as(0,'list_messages',{conversation_id:c.conversation_id})).error);
});
async function worker(op,a={}){await db.query('set local role service_role');try{return (await db.query('select public.nearby_worker($1,$2) result',[op,a])).rows[0].result;}finally{try {await db.query('reset role');} catch { /* preserve original failure */ }}}
await check('T28 T29 media ownership, processing gate and copied object authorization',async()=>{
  await visible(0);await visible(1,320);
  const m=await as(0,'begin_media',{client_id:randomUUID(),kind:'photo',mime:'image/png',bytes:100});assert.ok(m.id,JSON.stringify(m));
  assert.equal((await as(1,'media_upload_info',{asset_id:m.id})).error,'UNAVAILABLE');
  assert.equal((await as(0,'attach_media_draft',{client_id:randomUUID(),asset_id:m.id})).error,'MEDIA_NOT_READY');
  const claim=await worker('claim_media',{asset_id:m.id,owner:users[0]});assert.ok(claim.token,JSON.stringify(claim));
  assert.equal((await worker('claim_media',{asset_id:m.id,owner:users[0]})).error,'UNAVAILABLE');
  assert.deepEqual(await worker('complete_media',{asset_id:m.id,token:claim.token,bytes:100,width:64,height:64,duration:0}),{});
  const draft=await as(0,'attach_media_draft',{client_id:randomUUID(),asset_id:m.id,audience:'nearby'});await as(0,'publish_story',{story_id:draft.id});
  assert.ok((await as(1,'read_media',{asset_id:m.id,variant:'main'})).object_key);
  assert.ok((await as(1,'read_media',{asset_id:m.id,variant:'thumb'})).object_key);
  assert.equal((await as(2,'read_media',{asset_id:m.id})).error,'UNAVAILABLE');
  await as(0,'block_user',{target:users[1]});
  assert.equal((await as(1,'read_media',{asset_id:m.id})).error,'UNAVAILABLE');
  assert.equal((await as(1,'read_media',{asset_id:m.id,variant:'thumb'})).error,'UNAVAILABLE');
});
await check('T30 cleanup protects live objects and retry publication preserves expiry',async()=>{
  const m=await as(0,'begin_media',{client_id:randomUUID(),kind:'video',mime:'video/mp4',bytes:100});
  const claim=await worker('claim_media',{asset_id:m.id,owner:users[0]});
  await worker('complete_media',{asset_id:m.id,token:claim.token,bytes:100,width:64,height:64,duration:1});
  const draft=await as(0,'attach_media_draft',{client_id:randomUUID(),asset_id:m.id});const posted=await as(0,'publish_story',{story_id:draft.id});
  assert.equal((await as(0,'publish_story',{story_id:draft.id})).expires_at,posted.expires_at);
  assert.equal((await worker('purge_complete',{asset_id:m.id})).error,'UNAVAILABLE');
  assert.equal((await worker('purge_candidates')).items.length,0);
  await db.query("update private.media_assets set created_at=now()-interval '25 hours' where id=$1",[m.id]);
  await db.query("update private.stories set published_at=now()-interval '24 hours',expires_at=now() where id=$1",[draft.id]);
  assert.equal((await as(0,'read_media',{asset_id:m.id})).error,'UNAVAILABLE');
  assert.equal((await worker('purge_candidates')).items.length,1);
  assert.deepEqual(await worker('purge_complete',{asset_id:m.id}),{});
  assert.deepEqual(await worker('purge_complete',{asset_id:m.id}),{});
});
await check('T31 report queue, staff spoofing and audited removal',async()=>{
  await visible(0);await visible(1,320);
  const draft=await as(0,'create_draft',{client_id:randomUUID(),body:'Reported synthetic Story',audience:'nearby'});await as(0,'publish_story',{story_id:draft.id});
  const report=await as(1,'report_item',{kind:'story',target_id:draft.id,reason:'privacy'});assert.ok(report.receipt,JSON.stringify(report));
  assert.equal((await as(1,'list_reports')).error,'UNAVAILABLE');
  await db.query('update auth.users set raw_user_meta_data=$2 where id=$1',[users[1],{role:'moderator'}]);
  assert.equal((await as(1,'moderator_status')).moderator,false);
  await db.query("insert into private.staff values($1,'moderator')",[users[2]]);
  const queue=await as(2,'list_reports');assert.equal(queue.items.length,1);assert.ok(!('reporter' in queue.items[0]));
  assert.deepEqual(await as(2,'moderate_report',{report_id:report.receipt,action:'remove'}),{});
  assert.equal((await as(1,'open_story',{story_id:draft.id})).error,'UNAVAILABLE');
  assert.equal((await db.query('select count(*) n from private.moderation_actions')).rows[0].n,'1');
});
await check('T32 message throttling does not disable blocking',async()=>{
  const cid=await chat();
  for(let i=0;i<30;i++)assert.ok((await as(0,'send_message',{conversation_id:cid,client_id:randomUUID(),body:`Synthetic ${i}`})).id);
  const denied=await as(0,'send_message',{conversation_id:cid,client_id:randomUUID(),body:'Limited'});assert.equal(denied.error,'RATE_LIMITED');assert.ok(denied.retry_after>0);
  assert.ok(!(await as(0,'block_user',{target:users[1]})).error);
  assert.equal((await as(0,'list_messages',{conversation_id:cid})).error,'UNAVAILABLE');
});
await check('T33 recent authentication, immediate deletion denial and idempotent completion',async()=>{
  await visible(0);await visible(1,320);
  await db.query("update auth.sessions set created_at=now()-interval '6 minutes' where id=$1",[sessions[0]]);
  assert.equal((await as(0,'request_account_deletion',{confirm:'DELETE'})).error,'RECENT_AUTH_REQUIRED');
  await db.query('update auth.sessions set created_at=now() where id=$1',[sessions[0]]);
  const result=await as(0,'request_account_deletion',{confirm:'DELETE'});assert.ok(result.receipt,JSON.stringify(result));
  assert.ok(['AUTH_REQUIRED','ACCOUNT_UNAVAILABLE'].includes((await as(0,'bootstrap')).error));
  assert.equal((await db.query('select count(*) n from private.current_locations where user_id=$1',[users[0]])).rows[0].n,'0');
  assert.equal((await worker('deletion_candidates')).items.length,1);
  assert.equal((await worker('finish_deletion',{job_id:result.receipt})).error,'UNAVAILABLE');
  await db.query('delete from auth.users where id=$1',[users[0]]);
  assert.deepEqual(await worker('finish_deletion',{job_id:result.receipt}),{});
  assert.deepEqual(await worker('finish_deletion',{job_id:result.receipt}),{});
  assert.equal((await db.query('select user_id from private.deletion_jobs where id=$1',[result.receipt])).rows[0].user_id,null);
});
for(const item of fixture.suites.find(s=>s.id==='C').cases)await check(`${item.id} ${item.name}`,async()=>{
  const v={...fixture.suites.find(s=>s.id==='C').defaults,...item.overrides};const cid=await chat();
  if(v.chat!=='accepted')await db.query('update private.conversations set open=false where id=$1',[cid]);
  if(v.friendship==='confirmed')await db.query('insert into private.friendships values(least($1::uuid,$2::uuid),greatest($1::uuid,$2::uuid),true)',users.slice(0,2));
  if(!v.both_active)await db.query("update private.accounts set status='suspended' where id=$1",[users[1]]);
  if(v.block_either_way)await as(0,'block_user',{target:users[1]});
  if(!v.in_range)await db.query('delete from private.current_locations');
  const actor=v.actor_is_participant?0:2;
  const sent=await as(actor,'send_message',{conversation_id:cid,client_id:randomUUID(),body:'Synthetic consent test'});
  assert.equal(!sent.error,item.expected.may_send_message);
  assert.equal((await db.query('select private.friends($1,$2) allowed',[users[actor],users[1]])).rows[0].allowed,item.expected.friend_privileges);
});
for(const item of fixture.suites.find(s=>s.id==='S').cases.filter(c=>c.id!=='S06'))await check(`${item.id} ${item.name}`,async()=>{
  const v={...fixture.suites.find(s=>s.id==='S').defaults,...item.overrides};
  await visible(0);await visible(1,320);
  if(v.friendship==='confirmed')await db.query('insert into private.friendships values(least($1::uuid,$2::uuid),greatest($1::uuid,$2::uuid),true)',users.slice(0,2));
  const draft=await as(0,'create_draft',{client_id:randomUUID(),body:'Synthetic audience test',audience:v.audience});await as(0,'publish_story',{story_id:draft.id});
  await db.query("update private.stories set published_at=now()-make_interval(secs=>$2),expires_at=now()-make_interval(secs=>$2)+interval '24 hours',state=$3 where id=$1",[draft.id,v.story_age_s,v.publication==='live'?'live':v.publication]);
  if(!v.nearby)await db.query('delete from private.current_locations');
  if(!v.active_author)await db.query("update private.accounts set status='suspended' where id=$1",[users[0]]);
  if(!v.eligible_viewer)await db.query("update private.accounts set status='suspended' where id=$1",[users[1]]);
  if(v.blocked)await as(0,'block_user',{target:users[1]});
  const result=await as(v.is_owner?0:1,'open_story',{story_id:draft.id});
  assert.equal(result.error?'deny':'view',item.expected.access,JSON.stringify(result));
  if(!result.error)assert.equal(result.may_capture?'allow':'restrict',item.expected.capture);
});
await check('T28 T29 private avatar processing, authorized context and active-avatar cleanup guard',async()=>{
  await visible(0);await visible(1,320);
  const avatar=await as(0,'begin_media',{client_id:randomUUID(),kind:'photo',mime:'image/png',bytes:100,purpose:'avatar'});
  assert.equal((await as(0,'save_avatar',{asset_id:avatar.id})).error,'UNAVAILABLE');
  const claim=await worker('claim_media',{asset_id:avatar.id,owner:users[0]});await worker('complete_media',{asset_id:avatar.id,token:claim.token,bytes:100,width:64,height:64,duration:0});
  assert.deepEqual(await as(0,'save_avatar',{asset_id:avatar.id}),{});
  assert.ok((await as(1,'read_media',{asset_id:avatar.id,variant:'thumb'})).object_key);
  assert.equal((await as(2,'read_media',{asset_id:avatar.id})).error,'UNAVAILABLE');
  await db.query("update private.media_assets set created_at=now()-interval '25 hours' where id=$1",[avatar.id]);
  assert.equal((await worker('purge_candidates')).items.length,0);
  await as(0,'block_user',{target:users[1]});assert.equal((await as(1,'read_media',{asset_id:avatar.id})).error,'UNAVAILABLE');
  await as(0,'request_account_deletion',{confirm:'DELETE'});assert.equal((await worker('purge_candidates')).items.length,1);
  assert.deepEqual(await worker('purge_complete',{asset_id:avatar.id}),{});
  assert.equal((await db.query('select avatar_id from private.profiles where id=$1',[users[0]])).rows[0].avatar_id,null);
});
await check('T23 T24 Story reference becomes unavailable and lease respects visibility end',async()=>{
  const cid=await chat();
  const s=await as(0,'create_draft',{client_id:randomUUID(),body:'Synthetic Story reference',audience:'nearby'});await as(0,'publish_story',{story_id:s.id});
  const deadline=(await db.query("update private.visibility set until_at=now()+interval '1 second' where user_id=$1 returning until_at",[users[0]])).rows[0].until_at;
  const opened=await as(1,'open_story',{story_id:s.id});assert.ok(new Date(opened.authorization_until)<=deadline);
  const r=await as(1,'reply_story',{story_id:s.id,client_id:randomUUID(),body:'Independent text reply'});assert.equal(r.sent,true);
  assert.equal((await as(1,'list_messages',{conversation_id:cid})).items[0].story.available,true);
  await as(0,'delete_story',{story_id:s.id});
  const messages=await as(1,'list_messages',{conversation_id:cid});assert.equal(messages.items[0].story.available,false);assert.ok(!('id' in messages.items[0].story));
  assert.equal(messages.items[0].body,'Independent text reply');
});
await check('T30 cleanup function removes stale points and expired text without changing live rows',async()=>{
  await visible(0);await visible(1,320);
  const s=await as(0,'create_draft',{client_id:randomUUID(),body:'Expired private text'});await as(0,'publish_story',{story_id:s.id});
  await db.query("update private.stories set published_at=now()-interval '24 hours',expires_at=now() where id=$1",[s.id]);
  await db.query("update private.current_locations set received_at=now()-interval '90 seconds' where user_id=$1",[users[0]]);
  await db.query('select private.cleanup_content()');await db.query('select private.cleanup_content()');
  assert.equal((await db.query('select body from private.stories where id=$1',[s.id])).rows[0].body,null);
  assert.equal((await db.query('select count(*) n from private.current_locations')).rows[0].n,'1');
});
await check('T34 every private table has RLS and privileged endpoints reject client roles',async()=>{
  assert.equal((await db.query("select count(*) n from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='private' and c.relkind='r' and not c.relrowsecurity")).rows[0].n,'0');
  assert.equal((await db.query("select has_function_privilege('authenticated','public.nearby_worker(text,jsonb)','execute') allowed")).rows[0].allowed,false);
  assert.equal((await db.query("select count(*) n from storage.buckets where id in ('nearby-media','nearby-staging') and public")).rows[0].n,'0');
  for(const fn of ['private.actor(boolean)','private.visible(uuid)','private.recent_session()','private.revoke_sessions(uuid)','private.auth_user_exists(uuid)','private.notify_user(uuid)']){
    assert.equal((await db.query("select has_function_privilege('authenticated',$1,'execute') allowed",[fn])).rows[0].allowed,false);
  }
  for(const role of ['nearby_api','nearby_worker']){
    assert.equal((await db.query("select has_schema_privilege($1,'auth','usage') allowed",[role])).rows[0].allowed,false);
  }
});
console.log(`DATABASE CHECKS ${count} passed. Native harness is SQL evidence only.`);
await db.end();
