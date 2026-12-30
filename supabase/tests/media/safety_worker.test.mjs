import test from 'node:test';
import assert from 'node:assert/strict';
import { runJobs } from '../../functions/safety/worker.mjs';
test('T33 interrupted deletion job is retried; independent jobs continue',async()=>{
  let failed=true;const deleted=[];const completed=[];
  const api={worker:async(op,a)=>op==='purge_candidates'?{items:[]}:op==='deletion_candidates'?{items:[{id:'one',user_id:'user-one'},{id:'two',user_id:'user-two'}]}:op==='finish_deletion'?(completed.push(a.job_id),{}):{},remove:async()=>{},deleteUser:async id=>{if(failed && id==='user-one')throw Error('retry');deleted.push(id);}};
  const first=await runJobs(api);assert.equal(first.deleted,1);assert.equal(first.retry,1);assert.deepEqual(completed,['two']);
  failed=false;const second=await runJobs(api);assert.equal(second.deleted,2);assert.ok(deleted.includes('user-one'));
});
