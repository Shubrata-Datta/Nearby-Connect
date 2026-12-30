import {randomUUID} from 'node:crypto';
import {readFile,writeFile,mkdir} from 'node:fs/promises';
import {setTimeout as wait} from 'node:timers/promises';
import assert from 'node:assert/strict';
import {stagingConfig} from '../supabase/functions/_shared/deployment.mjs';
import {verifyStaging} from './staging-cli.mjs';
import {workerHeaders} from './staging-worker-auth.mjs';
await verifyStaging();
export const config=stagingConfig(process.env);
export const runId=randomUUID();
export const accounts=[];
const ledger=`.local/staging-test-${runId}.json`;
const adminHeaders={apikey:config.secret,...(config.secret.startsWith('eyJ')?{Authorization:`Bearer ${config.secret}`}:{})};
export async function auth(route,body,{admin=false,token,method='POST'}={}){
  const response=await fetch(`${config.base}/auth/v1/${route}`,{method,signal:AbortSignal.timeout(15000),headers:{...(admin?adminHeaders:{apikey:config.pub,...(token?{Authorization:`Bearer ${token}`}:{})}),'Content-Type':'application/json'},body:body===undefined?undefined:JSON.stringify(body)});
  if(!response.ok){const detail=await response.json().catch(()=>({}));throw Error(`STAGING_AUTH_FAILED ${response.status} ${route.split('?')[0]} ${detail.error_code??detail.code??'UNKNOWN'}`);}
  return response.status===204?{}:response.json();
}
export async function rpc(token,operation,payload={}){
  const response=await fetch(`${config.base}/rest/v1/rpc/nearby`,{method:'POST',signal:AbortSignal.timeout(15000),headers:{apikey:config.pub,Authorization:`Bearer ${token}`,'Content-Type':'application/json'},body:JSON.stringify({operation,payload})});
  if(!response.ok)throw Error(`STAGING_RPC_FAILED ${response.status} ${operation}`);
  return response.json();
}
export async function saveLedger(){await mkdir('.local',{recursive:true});await writeFile(ledger,JSON.stringify({runId,accounts},null,2),{mode:0o600});}
export async function newAccount(index){
  const email=`p8-${runId}-${index}@example.invalid`,password=randomUUID()+'aA!9';
  const user=await auth('admin/users',{email,password,email_confirm:true},{admin:true});
  const account={id:user.id,email,password};accounts.push(account);await saveLedger();
  const session=await auth('token?grant_type=password',{email,password});account.token=session.access_token;account.refresh=session.refresh_token;await saveLedger();
  assert.equal((await rpc(account.token,'save_profile',{display_name:`P8 synthetic ${index}`,adult:true,terms:'pilot-1'})).onboarded,true);
  return account;
}
export async function invokeWorker(){
  const env=await readFile('.local/staging-edge.env','utf8');
  const token=/^NEARBY_WORKER_TOKEN=([a-f0-9]{64})$/m.exec(env)?.[1];
  if(!token)throw Error('STAGING_WORKER_SETTINGS_REQUIRED');
  for(let attempt=0;attempt<6;attempt++){
    const r=await fetch(`${config.base}/functions/v1/nearby-worker`,{method:'POST',signal:AbortSignal.timeout(115000),headers:workerHeaders(token)});
    const result=await r.json();
    // A scheduled invocation can already own this isolate. Retry only its
    // explicit busy response, with a fresh proof; never retry replay denial.
    if(r.status===409&&result.retry===1&&attempt<5){await wait(1000);continue;}
    assert.equal(r.status,200,'Hosted worker must run');assert.equal(result.retry,0,'Hosted worker must finish without retries');return result;
  }
}
export async function cleanupAccounts(){
  let failure;
  for(const account of accounts){
    try{
      // Only accounts created in this run are touched; no bulk Auth deletion.
      if(!account.email.startsWith(`p8-${runId}-`))throw Error('TEST_ACCOUNT_SCOPE_MISMATCH');
      const existing=await fetch(`${config.base}/auth/v1/admin/users/${account.id}`,{headers:adminHeaders});
      if(existing.status===404)continue; // A prior scheduled cleanup already finished.
      assert.equal(existing.status,200,'Isolated test account inspection');
      const current=await auth('token?grant_type=password',{email:account.email,password:account.password});account.token=current.access_token;
      const result=await rpc(account.token,'request_account_deletion',{confirm:'DELETE'});assert.ok(result.receipt,'Secure deletion receipt');
      assert.equal((await rpc(account.token,'bootstrap')).error,'AUTH_REQUIRED','Immediate old-token denial');
    }catch(error){failure??=error;}
  }
  await invokeWorker();
  for(const account of accounts){
    const response=await fetch(`${config.base}/auth/v1/admin/users/${account.id}`,{headers:adminHeaders});
    assert.equal(response.status,404,'Hosted worker removes each isolated Auth account');
  }
  if(failure)throw failure;
  await writeFile(ledger,JSON.stringify({runId,cleaned:true,accounts:accounts.map(a=>({id:a.id}))}),{mode:0o600});
}
export async function waitForScheduledDeletion(account){
  const result=await rpc(account.token,'request_account_deletion',{confirm:'DELETE'});assert.ok(result.receipt);
  const started=Date.now();
  while(Date.now()-started<125000){
    const r=await fetch(`${config.base}/auth/v1/admin/users/${account.id}`,{headers:adminHeaders});
    if(r.status===404){accounts.splice(accounts.indexOf(account),1);await saveLedger();return;}
    assert.equal(r.status,200);await wait(5000);
  }
  throw Error('HOSTED_SCHEDULED_DELETION_TIMEOUT');
}
