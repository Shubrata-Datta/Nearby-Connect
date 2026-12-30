import assert from 'node:assert/strict';
import {localConfig,makeApi} from '../supabase/functions/media/gateway.mjs';
import {runJobs} from '../supabase/functions/safety/worker.mjs';
export const config=localConfig();
export async function auth(path,body,{admin=false}={}){
  const r=await fetch(`${config.base}/auth/v1/${path}`,{method:'POST',headers:{apikey:admin?config.secret:config.pub,Authorization:`Bearer ${admin?config.secret:config.pub}`,'Content-Type':'application/json'},body:JSON.stringify(body)});
  if(!r.ok)throw Error(`LOCAL_AUTH_FAILED ${r.status} ${path.split('?')[0]}`);return r.json();
}
export async function rpc(token,operation,payload={}){
  const r=await fetch(`${config.base}/rest/v1/rpc/nearby`,{method:'POST',headers:{apikey:config.pub,Authorization:`Bearer ${token}`,'Content-Type':'application/json'},body:JSON.stringify({operation,payload})});
  if(!r.ok){const error=await r.json().catch(()=>({}));const code=/^[A-Z0-9]{5,16}$/.test(error.code??'')?error.code:'UNKNOWN';throw Error(`LOCAL_RPC_FAILED ${r.status} ${operation} ${code}`);}return r.json();
}
export async function cleanupAccounts(accounts,{verify=false}={}){
  let queued=0;
  for(const user of accounts){try{if((await rpc(user.token,'request_account_deletion',{confirm:'DELETE'})).receipt)queued++;}catch(_){/* Continue independent synthetic-account cleanup. */}}
  const api=makeApi(config),result=await runJobs(api);
  if(!verify)return;
  assert.equal(queued,accounts.length,'Every synthetic account must queue secure deletion');
  assert.equal(result.retry,0,'Actual local deletion worker must finish without retries');
  assert.ok(result.deleted>=accounts.length);
  assert.equal((await runJobs(api)).retry,0,'Repeated cleanup remains safe');
  for(const user of accounts){
    assert.equal((await rpc(user.token,'bootstrap')).error,'AUTH_REQUIRED','Deleted sessions remain denied');
    const response=await fetch(`${config.base}/auth/v1/admin/users/${user.id}`,{headers:{apikey:config.secret,Authorization:`Bearer ${config.secret}`}});
    assert.equal(response.status,404,'GoTrue Admin must confirm the Auth account was actually removed');
  }
}
