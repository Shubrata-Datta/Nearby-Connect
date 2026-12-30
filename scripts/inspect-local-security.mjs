import pg from 'pg';
const connectionString=process.env.LOCAL_DATABASE_URL;
if(!connectionString||!['127.0.0.1','localhost'].includes(new URL(connectionString).hostname))throw Error('LOCAL_DATABASE_REQUIRED');
const db=new pg.Client({connectionString});await db.connect();
try{
  // Catalog definitions only: never identities, sessions, content or secrets.
  const table=(await db.query("select relrowsecurity,relforcerowsecurity from pg_class where oid='realtime.messages'::regclass")).rows;
  const policies=(await db.query("select policyname,permissive,roles,cmd,qual from pg_policies where schemaname='realtime' and tablename='messages' order by policyname")).rows;
  console.log(JSON.stringify({realtime_table:table,policies}));
}finally{await db.end();}
