import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {auth,rpc,config} from './local-api.mjs';
import {makeApi} from '../supabase/functions/media/gateway.mjs';
import {runJobs} from '../supabase/functions/safety/worker.mjs';

const accounts=[];let checks=0;
const ok=(v)=>{assert.ok(v);checks++;};
async function join(token,user,isPrivate=true){
  const url=new URL('/realtime/v1/websocket',config.base);url.protocol='ws:';url.searchParams.set('apikey',config.pub);url.searchParams.set('vsn','1.0.0');
  const socket=new WebSocket(url);
  return new Promise((resolve,reject)=>{
    const timer=setTimeout(()=>{socket.close();reject(Error('LOCAL_REALTIME_TIMEOUT'));},10000);
    socket.addEventListener('open',()=>socket.send(JSON.stringify({topic:`realtime:inbox:${user}`,event:'phx_join',ref:'1',payload:{config:{private:isPrivate,broadcast:{ack:false,self:false},presence:{key:''},postgres_changes:[]},access_token:token}})));
    socket.addEventListener('message',event=>{const message=JSON.parse(event.data);if(message.event==='phx_reply'&&message.ref==='1'){clearTimeout(timer);socket.close();resolve(message.payload.status);}});
    socket.addEventListener('error',()=>{clearTimeout(timer);socket.close();reject(Error('LOCAL_REALTIME_FAILED'));});
  });
}
async function invalidation(token,user,trigger){
  const url=new URL('/realtime/v1/websocket',config.base);url.protocol='ws:';url.searchParams.set('apikey',config.pub);url.searchParams.set('vsn','1.0.0');
  const socket=new WebSocket(url);let sent;
  await new Promise((resolve,reject)=>{
    const finish=(error)=>{clearTimeout(timer);socket.close();error?reject(error):resolve();};
    const timer=setTimeout(()=>finish(Error('LOCAL_INVALIDATION_TIMEOUT')),15000);
    socket.addEventListener('open',()=>socket.send(JSON.stringify({topic:`realtime:inbox:${user}`,event:'phx_join',ref:'1',payload:{config:{private:true,broadcast:{ack:false,self:false},presence:{key:''},postgres_changes:[]},access_token:token}})));
    socket.addEventListener('message',event=>{
      try{
        const message=JSON.parse(event.data);
        if(message.event==='phx_reply'&&message.ref==='1'){
          assert.equal(message.payload.status,'ok');sent=trigger();sent.catch(finish);
        }
        if(message.event==='broadcast'&&message.payload.event==='invalidate'){
          // Supabase adds a random event ID to an empty business payload.
          assert.deepEqual(Object.keys(message.payload.payload),['id']);assert.match(message.payload.payload.id,/^[0-9a-f-]{36}$/);finish();
        }
      }catch(error){finish(error);}
    });
    socket.addEventListener('error',()=>finish(Error('LOCAL_REALTIME_FAILED')));
  });
  return sent;
}
try{
  for(let i=0;i<3;i++){
    const email=`synthetic-${randomUUID()}@example.invalid`,password=randomUUID()+'aA!9';
    const user=await auth('admin/users',{email,password,email_confirm:true},{admin:true});
    const session=await auth('token?grant_type=password',{email,password});accounts.push({id:user.id,token:session.access_token});
    const me=await rpc(session.access_token,'save_profile',{display_name:`Synthetic ${i}`,adult:true,terms:'pilot-1'});ok(me.onboarded);
  }
  const [mina,rafi,tuli]=accounts;
  assert.equal(await join(mina.token,mina.id),'ok','Own private inbox join');checks++;
  assert.equal(await join(tuli.token,mina.id),'error','Third account must not join another private inbox');checks++;
  assert.equal(await join(mina.token,mina.id,false),'error','Public channel join must be denied');checks++;
  for(const [i,user] of [mina,rafi].entries()){
    const state=await rpc(user.token,'visibility_state');ok(!state.session_id);
    const visibility=await rpc(user.token,'start_visibility',{minutes:30,request_id:randomUUID()});user.visibility=visibility;
    ok(visibility.session_id);
    ok((await rpc(user.token,'update_presence',{session_id:visibility.session_id,sequence:1,latitude:i===0?0:0.00289,longitude:0,accuracy:20,fix_at:new Date().toISOString()})).fresh_until);
  }
  ok((await rpc(mina.token,'list_nearby')).items.some(p=>p.id===rafi.id));
  ok((await rpc(tuli.token,'list_nearby')).items.length===0);
  for(const route of ['profiles','current_locations']){
    const raw=await fetch(`${config.base}/rest/v1/${route}`,{headers:{apikey:config.pub,Authorization:`Bearer ${tuli.token}`}});ok(!raw.ok);
  }
  ok((await rpc(mina.token,'list_nearby',{radius:999})).error==='INVALID_INPUT');
  const draft=await rpc(mina.token,'create_draft',{client_id:randomUUID(),body:'Synthetic Story',audience:'nearby'});ok((await rpc(mina.token,'publish_story',{story_id:draft.id})).expires_at);
  ok((await rpc(rafi.token,'open_story',{story_id:draft.id})).may_capture===false);
  const request=await rpc(rafi.token,'reply_story',{story_id:draft.id});ok(request.sent===false);
  ok((await rpc(rafi.token,'respond_chat',{request_id:request.request_id,action:'accept'})).error==='UNAVAILABLE');
  const chat=await rpc(mina.token,'respond_chat',{request_id:request.request_id,action:'accept'});ok(chat.conversation_id);
  const message={conversation_id:chat.conversation_id,client_id:randomUUID(),body:'হ্যালো @fictional'};
  const first=await invalidation(rafi.token,rafi.id,()=>rpc(mina.token,'send_message',message));ok(first.id);
  const retry=await rpc(mina.token,'send_message',message);ok(first.id===retry.id);
  const offline=await rpc(mina.token,'send_message',{...message,client_id:randomUUID(),body:'Synthetic reconnect check'});ok(offline.id);
  ok(await join(rafi.token,rafi.id)==='ok');
  const refreshed=await rpc(rafi.token,'list_messages',{conversation_id:chat.conversation_id});
  ok(refreshed.items.length===2&&refreshed.items[0].id===first.id&&refreshed.items[1].id===offline.id);
  ok(refreshed.items[0].body===message.body);
  ok((await rpc(tuli.token,'list_messages',{conversation_id:chat.conversation_id})).error==='UNAVAILABLE');
  const f=await rpc(mina.token,'request_friend',{target:rafi.id});ok((await rpc(rafi.token,'open_story',{story_id:draft.id})).may_capture===false);
  await rpc(rafi.token,'respond_friend',{request_id:f.request_id,action:'accept'});ok((await rpc(rafi.token,'open_story',{story_id:draft.id})).may_capture===true);
  await rpc(mina.token,'unfriend',{target:rafi.id});ok((await rpc(rafi.token,'open_story',{story_id:draft.id})).may_capture===false);
  const report=await rpc(rafi.token,'report_item',{kind:'story',target_id:draft.id,reason:'privacy'});ok(report.receipt);ok((await rpc(rafi.token,'list_reports')).error==='UNAVAILABLE');
  await rpc(rafi.token,'block_user',{target:mina.id});ok((await rpc(mina.token,'list_messages',{conversation_id:chat.conversation_id})).error==='UNAVAILABLE');
  console.log(`LOCAL AUTH/API CHECKS ${checks} passed (no device or media transport claim).`);
}finally{
  for(const user of accounts){try{await rpc(user.token,'request_account_deletion',{confirm:'DELETE'});}catch(_){/* Worker retries any persisted deletion job. */}}
  await runJobs(makeApi(config));
}
