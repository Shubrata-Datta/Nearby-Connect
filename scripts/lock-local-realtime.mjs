import {execFile} from 'node:child_process';
import {promisify} from 'node:util';
import assert from 'node:assert/strict';
const exec=promisify(execFile);
const connectionString=process.env.LOCAL_DATABASE_URL;
if(!connectionString)throw Error('LOCAL_DATABASE_URL_REQUIRED');
const url=new URL(connectionString);
if(!['127.0.0.1','localhost'].includes(url.hostname)||url.port!=='54322')throw Error('LOCAL_STACK_ONLY');
const container='supabase_realtime_nearby-local-pilot';
const database='supabase_db_nearby-local-pilot';
// Inspect only its name, never container environments or service secrets.
for(const name of [container,database]){
  const {stdout}=await exec('docker',['inspect','--format','{{.Name}}',name],{windowsHide:true});
  assert.equal(stdout.trim(),`/${name}`);
}
// This service-owned setting requires its local container administrator. Do not
// broaden the application/migration role's grants on Supabase service tables.
const query=async sql=>(await exec('docker',['exec',database,'psql','-XAt','-U','supabase_admin','-d','postgres','-v','ON_ERROR_STOP=1','-c',sql],{windowsHide:true})).stdout.trim();
assert.equal(await query("select count(*) from _realtime.tenants where external_id='realtime-dev'"),'1','Expected exactly this local Realtime tenant');
await query("update _realtime.tenants set private_only=true where external_id='realtime-dev'");
assert.equal(await query("select private_only from _realtime.tenants where external_id='realtime-dev'"),'t');
// Invalidate the running release's tenant cache. Restarting the CLI container
// reruns its self-host seed and can restore the permissive tenant default.
await exec('docker',['exec',container,'/app/bin/realtime','rpc','Realtime.Tenants.Cache.distributed_invalidate_tenant_cache("realtime-dev")'],{windowsHide:true,timeout:30000});
assert.equal(await query("select private_only from _realtime.tenants where external_id='realtime-dev'"),'t');
console.log('This local Realtime tenant requires private channels. Run test:api to verify joins.');
