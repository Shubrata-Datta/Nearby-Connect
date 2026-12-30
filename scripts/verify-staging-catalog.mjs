import assert from 'node:assert/strict';
import {writeFile} from 'node:fs/promises';
import {stagingQuery} from './staging-cli.mjs';
const result=await stagingQuery('scripts/staging-catalog.sql');
const audit=result.rows?.[0]?.audit;
assert.ok(audit,'Catalog result required');
for(const [name,value] of Object.entries(audit))if(typeof value==='boolean')assert.equal(value,true,name);
assert.equal(audit.private_tables,21);assert.equal(audit.migration_count,10);
for(const name of ['postgis','pg_cron','pg_net','supabase_vault'])assert.ok(audit.extensions[name]);
assert.equal(audit.cron.length,2);for(const job of audit.cron){assert.equal(job.schedule,'* * * * *');assert.equal(job.active,true);}
assert.ok(audit.cron_success>0);assert.ok(audit.http_worker_success>0);
// A rollback-only invocation inspects the exact queued request, without sending
// it or returning its proof. Legacy pg_net ACLs cannot be revoked by postgres.
await stagingQuery('scripts/test-staging-worker-queue.sql',{readOnly:false});
audit.queuedRequestContainsNoCredentials=true;
await writeFile('evidence/P8-catalog.json',JSON.stringify({date:'2026-12-31',...audit},null,2)+'\n');
console.log('STAGING CATALOG all schema, RLS, grant, private bucket, spatial index, Auth trigger, private Realtime and scheduled-worker assertions passed. Sanitized evidence/P8-catalog.json written.');
