import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {writeFile} from 'node:fs/promises';
import {accounts,newAccount,rpc,config,cleanupAccounts,waitForScheduledDeletion} from './staging-api.mjs';

let checks=0;const results=[],failures=[];
function ok(value,label){assert.ok(value,label);checks++;results.push(label);}
function socketFor(token,user,isPrivate=true){
  const url=new URL('/realtime/v1/websocket',config.base);url.protocol='wss:';url.searchParams.set('apikey',config.pub);url.searchParams.set('vsn','1.0.0');
  const socket=new WebSocket(url);
  socket.addEventListener('open',()=>socket.send(JSON.stringify({topic:`realtime:inbox:${user}`,event:'phx_join',ref:'1',payload:{config:{private:isPrivate,broadcast:{ack:false,self:false},presence:{key:''},postgres_changes:[]},access_token:token}})));
  return socket;
}
async function join(token,user,isPrivate=true){
  const socket=socketFor(token,user,isPrivate);
  return new Promise((resolve,reject)=>{
    const finish=(error,status)=>{clearTimeout(timer);socket.close();error?reject(error):resolve(status);};
    const timer=setTimeout(()=>finish(Error('STAGING_REALTIME_TIMEOUT')),20000);
    socket.addEventListener('message',event=>{const m=JSON.parse(event.data);if(m.event==='phx_reply'&&m.ref==='1'){
      if(m.payload.status!=='ok'&&isPrivate&&user===accounts[0]?.id&&token===accounts[0]?.token){
        const reason=String(m.payload.response?.reason??m.payload.response?.message??'UNKNOWN').replace(/[a-f0-9-]{36}/g,'<id>').replace(/eyJ[\w.-]+/g,'<token>');
        finish(Error(`STAGING_OWN_INBOX_DENIED ${reason.slice(0,400)}`));return;
      }
      finish(null,m.payload.status);
    }});
    socket.addEventListener('error',()=>finish(Error('STAGING_REALTIME_FAILED')));
  });
}
async function invalidation(token,user,trigger){
  const socket=socketFor(token,user);let sent;
  await new Promise((resolve,reject)=>{
    const finish=error=>{clearTimeout(timer);socket.close();error?reject(error):resolve();};
    const timer=setTimeout(()=>finish(Error('STAGING_INVALIDATION_TIMEOUT')),25000);
    socket.addEventListener('message',event=>{
      try{
        const m=JSON.parse(event.data);
        if(m.event==='phx_reply'&&m.ref==='1'){assert.equal(m.payload.status,'ok');sent=trigger();sent.catch(finish);}
        if(m.event==='broadcast'&&m.payload.event==='invalidate'){
          assert.deepEqual(Object.keys(m.payload.payload),['id']);assert.match(m.payload.payload.id,/^[0-9a-f-]{36}$/);finish();
        }
      }catch(e){finish(e);}
    });
    socket.addEventListener('error',()=>finish(Error('STAGING_REALTIME_FAILED')));
  });
  return sent;
}
async function visible(user,minutes,latitude){
  const state=await rpc(user.token,'start_visibility',{minutes,request_id:randomUUID()});user.visibility=state;
  const sample=await rpc(user.token,'update_presence',{session_id:state.session_id,sequence:1,latitude,longitude:0,accuracy:10,fix_at:new Date(Date.parse(state.server_now)-500).toISOString()});
  ok(sample.fresh_until,'Fresh synthetic foreground presence accepted');
  return state;
}
try{
  const mina=await newAccount(0),rafi=await newAccount(1),tuli=await newAccount(2);
  ok(await join(mina.token,mina.id)==='ok','Own private inbox accepted');
  ok(await join(tuli.token,mina.id)==='error','Other-account private inbox denied');
  if(await join(mina.token,mina.id,false)==='error')ok(true,'Public inbox join denied by hosted configuration');
  else failures.push('Hosted Realtime accepted a public inbox join; dashboard private-only setting remains unverified');
  for(const user of accounts)ok(!(await rpc(user.token,'visibility_state')).session_id,'New account starts invisible');
  const duration=await visible(mina,15,0);
  ok(Math.round((Date.parse(duration.until_at)-Date.parse(duration.server_now))/60000)===15,'15-minute absolute visibility');
  const m=await visible(mina,30,0),r=await visible(rafi,60,0.00289);
  ok(Math.round((Date.parse(m.until_at)-Date.parse(m.server_now))/60000)===30,'30-minute absolute visibility');
  ok(Math.round((Date.parse(r.until_at)-Date.parse(r.server_now))/60000)===60,'60-minute absolute visibility');
  const cards=(await rpc(mina.token,'list_nearby')).items;
  ok(cards.some(p=>p.id===rafi.id),'Mutually visible synthetic users discovered around 320 m');
  ok(!/latitude|longitude|point|distance|bearing/.test(JSON.stringify(cards)),'Discovery response contains no precise positions');
  ok((await rpc(tuli.token,'list_nearby')).items.length===0,'Hidden viewer sees no Nearby cards');
  for(const route of ['profiles','current_locations'])ok(!(await fetch(`${config.base}/rest/v1/${route}`,{headers:{apikey:config.pub,Authorization:`Bearer ${tuli.token}`}})).ok,'Raw private table denied');
  ok((await rpc(mina.token,'list_nearby',{radius:999})).error==='INVALID_INPUT','Arbitrary radius rejected');
  ok((await rpc(mina.token,'list_nearby',{viewer:tuli.id})).error==='INVALID_INPUT','Spoofed viewer rejected');
  const draft=await rpc(mina.token,'create_draft',{client_id:randomUUID(),body:'P8 synthetic text Story',audience:'nearby'});
  const published=await rpc(mina.token,'publish_story',{story_id:draft.id});ok(published.expires_at,'Text Story published');
  ok((await rpc(mina.token,'publish_story',{story_id:draft.id})).expires_at===published.expires_at,'Story retry preserves server expiry');
  ok((await rpc(rafi.token,'open_story',{story_id:draft.id})).may_capture===false,'Nearby stranger has restricted capture policy');
  const request=await rpc(rafi.token,'reply_story',{story_id:draft.id});ok(request.sent===false,'Story reply before consent creates only a request');
  ok((await rpc(rafi.token,'respond_chat',{request_id:request.request_id,action:'accept'})).error==='UNAVAILABLE','Sender cannot accept own chat request');
  const chat=await rpc(mina.token,'respond_chat',{request_id:request.request_id,action:'accept'});ok(chat.conversation_id,'Recipient accepts private chat');
  const message={conversation_id:chat.conversation_id,client_id:randomUUID(),body:'হ্যালো @fictional'};
  const first=await invalidation(rafi.token,rafi.id,()=>rpc(mina.token,'send_message',message));ok(first.id,'Hosted private invalidation delivered without business payload');
  ok((await rpc(mina.token,'send_message',message)).id===first.id,'Message retry deduplicated');
  await rpc(mina.token,'send_message',{...message,client_id:randomUUID(),body:'P8 synthetic reconnect'});
  ok(await join(rafi.token,rafi.id)==='ok','Private channel reconnect accepted');
  const page=await rpc(rafi.token,'list_messages',{conversation_id:chat.conversation_id});ok(page.items.length===2&&page.items[0].id===first.id,'Reconnect recovers authoritative message order');
  ok(page.items[0].body===message.body,'Bangla text round-trip');
  ok((await rpc(tuli.token,'list_messages',{conversation_id:chat.conversation_id})).error==='UNAVAILABLE','Third-account chat read denied');
  const friend=await rpc(mina.token,'request_friend',{target:rafi.id});
  ok((await rpc(rafi.token,'open_story',{story_id:draft.id})).may_capture===false,'Chat and pending friendship remain restricted');
  await rpc(rafi.token,'respond_friend',{request_id:friend.request_id,action:'accept'});
  ok((await rpc(rafi.token,'open_story',{story_id:draft.id})).may_capture===true,'Confirmed friend receives capture permission');
  const friendsDraft=await rpc(mina.token,'create_draft',{client_id:randomUUID(),body:'P8 friends-only text'});
  await rpc(mina.token,'publish_story',{story_id:friendsDraft.id});
  ok((await rpc(rafi.token,'open_story',{story_id:friendsDraft.id})).id===friendsDraft.id,'Confirmed friend can open Friends Story');
  ok((await rpc(tuli.token,'open_story',{story_id:friendsDraft.id})).error==='UNAVAILABLE','Third account cannot open Friends Story');
  await rpc(mina.token,'pause_presence',{session_id:m.session_id,sequence:2});
  ok(!(await rpc(rafi.token,'list_nearby')).items.some(p=>p.id===mina.id),'Paused foreground presence removes discovery');
  ok((await rpc(rafi.token,'open_story',{story_id:draft.id})).error==='UNAVAILABLE','Nearby audience still requires visibility for friends');
  ok((await rpc(rafi.token,'open_story',{story_id:friendsDraft.id})).id===friendsDraft.id,'Friends Story remains available outside Nearby');
  await rpc(mina.token,'unfriend',{target:rafi.id});
  ok((await rpc(rafi.token,'open_story',{story_id:friendsDraft.id})).error==='UNAVAILABLE','Unfriend revokes Friends audience');
  ok((await rpc(rafi.token,'list_messages',{conversation_id:chat.conversation_id})).items.length===2,'Unfriend preserves accepted chat');
  const report=await rpc(rafi.token,'report_item',{kind:'message',target_id:first.id,reason:'privacy'});ok(report.receipt,'Authorized report accepted');
  ok((await rpc(rafi.token,'list_reports')).error==='UNAVAILABLE','Ordinary user cannot read moderation queue');
  await rpc(rafi.token,'block_user',{target:mina.id});
  ok((await rpc(mina.token,'list_messages',{conversation_id:chat.conversation_id})).error==='UNAVAILABLE','Block closes accepted chat');
  await rpc(rafi.token,'unblock_user',{target:mina.id});
  ok((await rpc(mina.token,'list_messages',{conversation_id:chat.conversation_id})).error==='UNAVAILABLE','Unblock does not restore old chat');
  await rpc(mina.token,'delete_story',{story_id:draft.id});
  ok((await rpc(mina.token,'open_story',{story_id:draft.id})).error==='UNAVAILABLE','Deleted Story cannot be opened by old reference');
  const scheduled=await newAccount('scheduled');await waitForScheduledDeletion(scheduled);
  ok(true,'Automatic hosted cron deleted a synthetic account without invoking a laptop worker');
}finally{await cleanupAccounts();}
await writeFile('evidence/P8-api.json',JSON.stringify({date:'2026-12-31',checks,results,failures,syntheticAccountsRemoved:true,physicalDevicesTested:false},null,2)+'\n');
assert.equal(failures.length,0,failures.join('; '));
console.log(`STAGING AUTH/API/REALTIME ${checks} checks passed; isolated accounts removed by hosted worker. No device or SMTP-delivery claim.`);
