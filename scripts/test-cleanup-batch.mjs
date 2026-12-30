import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import pg from 'pg';
const url=process.env.LOCAL_DATABASE_URL??'postgresql://postgres@127.0.0.1:55432/nearby_test';
if(!['127.0.0.1','localhost'].includes(new URL(url).hostname))throw Error('DISPOSABLE_LOOPBACK_DATABASE_REQUIRED');
const db=new pg.Client({connectionString:url});await db.connect();
try{
  await db.query('begin');const protectedAssets=[];
  for(let i=0;i<52;i++){
    const user=randomUUID(),asset=randomUUID();
    await db.query('insert into auth.users(id,email,email_confirmed_at) values($1,$2,now())',[user,`cleanup-${user}@example.invalid`]);
    await db.query("insert into private.media_assets(id,owner,client_id,kind,purpose,mime,declared_bytes,state,created_at) values($1,$2,$3,'photo','avatar','image/jpeg',10,'ready',now()-interval '48 hours')",[asset,user,randomUUID()]);
    await db.query("insert into private.profiles(id,display_name,avatar_id) values($1,'Synthetic cleanup fixture',$2)",[user,asset]);
    protectedAssets.push(asset);
  }
  const owner=randomUUID(),expired=randomUUID();
  await db.query('insert into auth.users(id,email,email_confirmed_at) values($1,$2,now())',[owner,`cleanup-${owner}@example.invalid`]);
  await db.query("insert into private.media_assets(id,owner,client_id,kind,mime,declared_bytes,state,created_at) values($1,$2,$3,'photo','image/jpeg',10,'ready',now()-interval '25 hours')",[expired,owner,randomUUID()]);
  await db.query('set local role service_role');
  const result=(await db.query("select public.nearby_worker('purge_candidates') result")).rows[0].result;
  await db.query('reset role');
  assert.ok(result.items.some(item=>item.id===expired),'Expired asset must not starve behind a full batch of protected avatars');
  assert.ok(!result.items.some(item=>protectedAssets.includes(item.id)),'Current avatars remain protected');
  console.log('CLEANUP BATCH 52 protected avatars do not starve an eligible expired asset; live objects preserved.');
}finally{await db.query('rollback');await db.end();}
