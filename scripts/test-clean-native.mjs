import pg from 'pg';
import {randomUUID} from 'node:crypto';
import {readFile,readdir} from 'node:fs/promises';
import {execFileSync} from 'node:child_process';
const name='nearby_p8_'+randomUUID().replaceAll('-','');
const admin=new pg.Client({connectionString:'postgresql://postgres@127.0.0.1:55432/postgres'});await admin.connect();
let db;
try{
  await admin.query(`create database ${name}`);
  const url=`postgresql://postgres@127.0.0.1:55432/${name}`;
  db=new pg.Client({connectionString:url});await db.connect();
  await db.query(await readFile('scripts/fixtures/native_bootstrap.sql','utf8'));
  for(const file of (await readdir('supabase/migrations')).filter(f=>f.endsWith('.sql')).sort()){
    await db.query('begin');try{await db.query(await readFile(`supabase/migrations/${file}`,'utf8'));await db.query('commit');console.log(`NATIVE REPLAY PASS ${file}`);}catch(error){await db.query('rollback');throw error;}
  }
  await db.end();db=null;
  for(const script of ['test-db.mjs','test-concurrency.mjs','test-cleanup-batch.mjs'])execFileSync(process.execPath,[`scripts/${script}`],{stdio:'inherit',env:{...process.env,LOCAL_DATABASE_URL:url}});
}finally{
  await db?.end();
  if(!/^nearby_p8_[a-f0-9]{32}$/.test(name))throw Error('DISPOSABLE_DATABASE_NAME_REQUIRED');
  await admin.query(`drop database if exists ${name} with (force)`);await admin.end();
}
