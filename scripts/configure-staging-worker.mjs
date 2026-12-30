import {mkdir,writeFile} from 'node:fs/promises';
import {cli,verifyStaging,stagingQuery,STAGING_REF,STAGING_URL} from './staging-cli.mjs';
import {workerHeaders} from './staging-worker-auth.mjs';
await verifyStaging();
await mkdir('.local',{recursive:true});
const sql='.local/p8-worker-config.sql';
await writeFile(sql,`do $$ declare existing uuid; begin
  if exists(select 1 from cron.job where jobname='nearby-cloud-worker') then perform cron.unschedule('nearby-cloud-worker'); end if;
  select id into existing from vault.secrets where name='nearby_worker_invoke' limit 1;
  if existing is null then
    perform vault.create_secret(encode(extensions.gen_random_bytes(32),'hex'),'nearby_worker_invoke','Limited Nearby staging worker invocation');
  else
    perform vault.update_secret(existing,encode(extensions.gen_random_bytes(32),'hex'));
  end if;
end $$;
insert into private.runtime_config(name,value) values('worker_origin','${STAGING_URL}') on conflict(name) do update set value=excluded.value;
select true as configured;`,{mode:0o600});
await stagingQuery(sql,{readOnly:false});
await writeFile(sql,"select decrypted_secret as invoke_token from vault.decrypted_secrets where name='nearby_worker_invoke';",{mode:0o600});
// Vault decrypt requires the administrative connection. This SELECT is still
// non-mutating; the CLI's restricted read-only role cannot decrypt Vault values.
const result=await stagingQuery(sql,{readOnly:false});
const token=result.rows?.[0]?.invoke_token;
if(!/^[0-9a-f]{64}$/.test(token??''))throw Error('WORKER_TOKEN_UNAVAILABLE');
await writeFile('.local/staging-edge.env',`NEARBY_WORKER_TOKEN=${token}\n`,{mode:0o600});
await cli(['secrets','set',`--remote=${STAGING_REF}`,'--env-file','.local/staging-edge.env','--yes']);
await cli(['functions','deploy','nearby-worker','nearby-media',`--remote=${STAGING_REF}`,'--use-api','--no-verify-jwt','--yes']);
const response=await fetch(`${STAGING_URL}/functions/v1/nearby-worker`,{method:'POST',headers:workerHeaders(token)});
if(!response.ok)throw Error(`WORKER_DEPLOYMENT_CHECK_FAILED ${response.status}`);
const summary=await response.json();
if(summary.retry!==0)throw Error('WORKER_DEPLOYMENT_RETRY');
await writeFile(sql,"select cron.schedule('nearby-cloud-worker','* * * * *','select private.invoke_cloud_worker()') as job_id;",{mode:0o600});
await stagingQuery(sql,{readOnly:false});
console.log('Verified staging only: deployed media authorization gateway and protected cleanup worker; worker invocation passed; scheduled once per minute. Upload processing still needs NEARBY_PROCESSOR_URL.');
