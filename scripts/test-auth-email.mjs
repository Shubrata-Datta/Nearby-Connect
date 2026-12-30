import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {setTimeout as wait} from 'node:timers/promises';
import {auth,rpc,config} from './local-api.mjs';
import {makeApi} from '../supabase/functions/media/gateway.mjs';
import {runJobs} from '../supabase/functions/safety/worker.mjs';

const email=`synthetic-${randomUUID()}@example.invalid`,password=randomUUID()+'aA!9',nextPassword=randomUUID()+'aA!9';
async function code(subject){
  for(let attempt=0;attempt<20;attempt++){
    const response=await fetch('http://127.0.0.1:54324/api/v1/messages');if(!response.ok)throw Error('LOCAL_MAILBOX_UNAVAILABLE');
    const list=await response.json();
    const message=(list.messages??[]).find(m=>m.Subject===subject&&(m.To??[]).some(to=>to.Address===email));
    if(message){const detail=await(await fetch(`http://127.0.0.1:54324/api/v1/message/${message.ID}`)).json();const token=/\b(\d{6})\b/.exec((detail.Text??'')+' '+(detail.HTML??''))?.[1];if(token)return token;}
    await wait(500);
  }
  throw Error('LOCAL_EMAIL_CODE_TIMEOUT');
}
let current;
try{
  const registered=await auth('signup',{email,password});assert.ok(!registered.access_token);
  current=await auth('verify',{email,token:await code('Verify your Nearby pilot email'),type:'signup'});assert.ok(current.access_token);
  assert.equal((await rpc(current.access_token,'save_profile',{display_name:'Synthetic email flow',adult:true,terms:'pilot-1'})).onboarded,true);
  await auth('recover',{email});
  current=await auth('verify',{email,token:await code('Recover your Nearby pilot account'),type:'recovery'});assert.ok(current.access_token);
  const changed=await fetch(`${config.base}/auth/v1/user`,{method:'PUT',headers:{apikey:config.pub,Authorization:`Bearer ${current.access_token}`,'Content-Type':'application/json'},body:JSON.stringify({password:nextPassword})});assert.ok(changed.ok);
  const logout=await fetch(`${config.base}/auth/v1/logout?scope=global`,{method:'POST',headers:{apikey:config.pub,Authorization:`Bearer ${current.access_token}`}});assert.ok(logout.ok);
  assert.equal((await rpc(current.access_token,'bootstrap')).error,'AUTH_REQUIRED');
  current=await auth('token?grant_type=password',{email,password:nextPassword});assert.ok((await rpc(current.access_token,'bootstrap')).onboarded);
  console.log('AUTH EMAIL CHECKS registration, local confirmation, recovery, password change, sign-out denial and restored sign-in passed.');
}finally{
  if(current?.access_token){try{await rpc(current.access_token,'request_account_deletion',{confirm:'DELETE'});}catch(_){/* Preserve the failed check; cleanup remains retryable. */}}
  await runJobs(makeApi(config));
}
