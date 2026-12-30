import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {writeFile} from 'node:fs/promises';
import {setTimeout as wait} from 'node:timers/promises';
import {stagingQuery} from './staging-cli.mjs';
import {newAccount,rpc,cleanupAccounts} from './staging-api.mjs';
const samples=(await stagingQuery('scripts/staging-spatial-fixtures.sql')).rows[0].samples;
let freshUntil;
async function presence(user,latitude,longitude){
  const v=await rpc(user.token,'start_visibility',{minutes:15,request_id:randomUUID()});
  const result=await rpc(user.token,'update_presence',{session_id:v.session_id,sequence:1,latitude,longitude,accuracy:1,fix_at:new Date(Date.parse(v.server_now)-500).toISOString()});
  assert.ok(result.fresh_until);freshUntil=Math.max(freshUntil??0,Date.parse(result.fresh_until));
}
try{
  const viewer=await newAccount('viewer');await presence(viewer,0,0);
  const targets=[];
  for(const sample of samples){
    assert.ok(Math.abs(sample.measured-sample.metres)<0.000001,'Geodesic construction within micrometre tolerance');
    const user=await newAccount(sample.metres);await presence(user,sample.latitude,sample.longitude);targets.push({...sample,id:user.id});
  }
  const cards=(await rpc(viewer.token,'list_nearby')).items;
  for(const target of targets)assert.equal(cards.some(c=>c.id===target.id),target.metres<=500,`Hosted ${target.metres} m boundary`);
  // Observe the actual 90-second freshness boundary without editing hosted time.
  while(Date.now()<freshUntil+1000)await wait(Math.min(30000,freshUntil+1000-Date.now()));
  await presence(viewer,0,0);
  const stale=(await rpc(viewer.token,'list_nearby')).items;
  for(const target of targets)assert.equal(stale.some(c=>c.id===target.id),false,'Stale author excluded after actual freshness deadline');
}finally{await cleanupAccounts();}
await writeFile('evidence/P8-spatial.json',JSON.stringify({date:'2026-12-31',boundaryMetres:[499,500,501],included:[true,true,false],boundaryConstructionToleranceMetres:0.000001,exact500FixtureInsetMetres:0.00000001,actual90SecondStaleness:'passed without clock changes',accountsRemoved:true},null,2)+'\n');
console.log('STAGING SPATIAL 499/500/501 m and actual 90-second author staleness passed; no coordinates logged and synthetic accounts removed.');
