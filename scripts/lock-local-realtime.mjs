import pg from 'pg';
import {execFile} from 'node:child_process';
import {promisify} from 'node:util';
import assert from 'node:assert/strict';
const exec=promisify(execFile);
const connectionString=process.env.LOCAL_DATABASE_URL;
if(!connectionString)throw Error('LOCAL_DATABASE_URL_REQUIRED');
const url=new URL(connectionString);
if(!['127.0.0.1','localhost'].includes(url.hostname)||url.port!=='54322')throw Error('LOCAL_STACK_ONLY');
const container='supabase_realtime_nearby-local-pilot';
// Inspect only its name, never container environments or service secrets.
const {stdout}=await exec('docker',['inspect','--format','{{.Name}}',container],{windowsHide:true});
assert.equal(stdout.trim(),`/${container}`);
const db=new pg.Client({connectionString});await db.connect();
try{
  const tenant=(await db.query("select external_id from _realtime.tenants where external_id='realtime-dev'")).rows;
  assert.equal(tenant.length,1,'Expected exactly this local Realtime tenant');
  await db.query("update _realtime.tenants set private_only=true where external_id='realtime-dev'");
  await exec('docker',['restart',container],{windowsHide:true,timeout:60000});
  assert.equal((await db.query("select private_only from _realtime.tenants where external_id='realtime-dev'")).rows[0].private_only,true);
  console.log('This local Realtime tenant requires private channels. Run test:api to verify joins.');
}finally{await db.end();}
