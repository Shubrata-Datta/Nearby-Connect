import test from 'node:test';
import assert from 'node:assert/strict';
import {startLocalStack} from '../../../scripts/start-local-stack.mjs';

const sensitive=[
  'a'.repeat(64),
  'sb_secret_synthetic_test_only',
  'eyJsynthetic.payload.signature',
  'postgresql://synthetic:private@127.0.0.1:54322/postgres',
  'unknown-future-credential-format',
];
const raw=`│ Secret Key │ ${sensitive[0]} │\n${sensitive.slice(1).join('\n')}`;
test('P8 CI startup never logs CLI credentials, including unknown formats, on success',async()=>{
  const output=[];
  const result=await startLocalStack({run:async()=>({stdout:raw,stderr:raw}),log:s=>output.push(s),error:s=>output.push(s)});
  assert.equal(result,true);assert.equal(output.length,1);assert.match(output[0],/services started/);
  for(const value of sensitive)assert.ok(!output.join('\n').includes(value));
});
test('P8 CI startup fails without logging error text, stdout or stderr credentials',async()=>{
  const output=[];
  const failure=Object.assign(Error(raw),{stdout:raw,stderr:raw});
  const result=await startLocalStack({run:async()=>{throw failure;},log:s=>output.push(s),error:s=>output.push(s)});
  assert.equal(result,false);assert.equal(output.length,1);assert.match(output[0],/startup failed/);
  for(const value of sensitive)assert.ok(!output.join('\n').includes(value));
});
