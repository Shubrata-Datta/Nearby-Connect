import pg from 'pg';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
const url=process.env.LOCAL_DATABASE_URL??'postgresql://postgres@127.0.0.1:55432/nearby_test';
if(!['127.0.0.1','localhost','::1'].includes(new URL(url).hostname))throw Error('LOCAL_DATABASE_ONLY');
const clients=await Promise.all([0,1,2].map(async()=>{const c=new pg.Client({connectionString:url});await c.connect();await c.query("set statement_timeout='10s';set lock_timeout='5s'");return c;}));
const [admin,a,b]=clients;
let passed=0;
async function race(kind){
  const users=[randomUUID(),randomUUID()],sessions=[randomUUID(),randomUUID()];
  const call=async(c,i,op,args={})=>{
    await c.query('set local role authenticated');await c.query("select set_config('request.jwt.claims',$1,true)",[JSON.stringify({sub:users[i],session_id:sessions[i],role:'authenticated'})]);
    return (await c.query('select public.nearby($1,$2) result',[op,args])).rows[0].result;
  };
  try{
    await admin.query('begin');
    for(let i=0;i<2;i++){
      await admin.query('insert into auth.users(id,email_confirmed_at) values($1,now())',[users[i]]);
      await admin.query('insert into auth.sessions(id,user_id,created_at) values($1,$2,now())',[sessions[i],users[i]]);
      await call(admin,i,'save_profile',{display_name:`Synthetic ${i}`,terms:'pilot-1',adult:true});await admin.query('reset role');
      const v=await call(admin,i,'start_visibility',{minutes:30,request_id:randomUUID()});await admin.query('reset role');
      await admin.query("insert into private.current_locations values($1,$2,'SRID=4326;POINT(0 0)'::extensions.geography,20,now(),now())",[users[i],v.session_id]);
      await admin.query('update private.visibility set foreground=true where user_id=$1',[users[i]]);
    }
    const request=await call(admin,0,'request_chat',{target:users[1]});await admin.query('reset role');
    let conversation;
    if(kind==='send-block'){conversation=(await call(admin,1,'respond_chat',{request_id:request.request_id,action:'accept'})).conversation_id;await admin.query('reset role');}
    if(kind==='reverse-request'){
      // Remove the seed request; both real sessions now request in reverse order.
      await admin.query('delete from private.chat_requests where id=$1',[request.request_id]);
    }
    await admin.query('commit');
    await a.query('begin');
    const first=await call(a,0,kind==='reverse-request'?'request_chat':'block_user',{target:users[1]});
    await b.query('begin');
    const second=call(b,1,kind==='send-block'?'send_message':kind==='accept-block'?'respond_chat':'request_chat',
      kind==='send-block'?{conversation_id:conversation,client_id:randomUUID(),body:'Should not be sent'}:kind==='accept-block'?{request_id:request.request_id,action:'accept'}:{target:users[0]});
    await a.query('commit');
    const result=await second;await b.query('commit');
    if(kind==='reverse-request')assert.equal(result.request_id,first.request_id);
    else {assert.equal(result.error,'UNAVAILABLE');assert.equal((await admin.query('select count(*) n from private.messages where sender=any($1::uuid[])',[users])).rows[0].n,'0');}
    passed++;console.log(`PASS concurrent ${kind}`);
  }finally{
    for(const c of clients){await c.query('rollback');await c.query('reset role');}
    await admin.query('delete from auth.users where id=any($1::uuid[])',[users]);
  }
}
try{for(const kind of ['reverse-request','accept-block','send-block'])await race(kind);console.log(`CONCURRENCY CHECKS ${passed} passed`);}
finally{await Promise.all(clients.map(c=>c.end()));}
