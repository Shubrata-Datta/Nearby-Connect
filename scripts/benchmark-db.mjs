import pg from 'pg';
import {performance} from 'node:perf_hooks';
import {writeFile} from 'node:fs/promises';
const url=process.env.LOCAL_DATABASE_URL??'postgresql://postgres@127.0.0.1:55432/nearby_test';
if(!['127.0.0.1','localhost','::1'].includes(new URL(url).hostname))throw Error('LOCAL_DATABASE_ONLY');
const db=new pg.Client({connectionString:url});await db.connect();
const size=10000;
try{
  await db.query('begin');
  await db.query("insert into auth.users(id,email_confirmed_at) select md5('nearby-bench-user-'||i)::uuid,now() from generate_series(1,$1) i",[size]);
  await db.query("insert into auth.sessions(id,user_id,created_at) select md5('nearby-bench-session-'||i)::uuid,md5('nearby-bench-user-'||i)::uuid,now() from generate_series(1,$1) i",[size]);
  await db.query("update private.accounts set terms_version='pilot-1',terms_at=now(),adult_at=now()");
  await db.query("insert into private.profiles(id,display_name) select md5('nearby-bench-user-'||i)::uuid,'Synthetic participant' from generate_series(1,$1) i",[size]);
  await db.query("insert into private.visibility(user_id,id,auth_session_id,until_at,foreground) select md5('nearby-bench-user-'||i)::uuid,md5('nearby-bench-visibility-'||i)::uuid,md5('nearby-bench-session-'||i)::uuid,now()+interval '30 minutes',true from generate_series(1,$1) i",[size]);
  await db.query("insert into private.current_locations select md5('nearby-bench-user-'||i)::uuid,md5('nearby-bench-visibility-'||i)::uuid,extensions.st_project('SRID=4326;POINT(0 0)'::extensions.geography,(i*10)::double precision,0::double precision),20,now(),now() from generate_series(1,$1) i",[size]);
  await db.query('analyze private.current_locations;analyze private.profiles;analyze private.accounts;analyze private.visibility;analyze auth.sessions');
  const identity=(await db.query("select md5('nearby-bench-user-1')::uuid id,md5('nearby-bench-session-1')::uuid session")).rows[0];
  const plan=(await db.query("explain(analyze,buffers,format json) select p.id from private.profiles p join private.current_locations l on l.user_id=p.id join private.current_locations viewer on viewer.user_id=$1 where extensions.st_dwithin(viewer.point,l.point,500) and private.nearby_pair($1,p.id) order by p.id limit 20",[identity.id])).rows[0]['QUERY PLAN'][0];
  const nodes=[];function scan(n){nodes.push({type:n['Node Type'],relation:n['Relation Name'],index:n['Index Name'],rows:n['Actual Rows'],shared_hits:n['Shared Hit Blocks']});for(const child of n.Plans??[])scan(child);}scan(plan.Plan);
  await db.query('set local role authenticated');await db.query("select set_config('request.jwt.claims',$1,true)",[JSON.stringify({sub:identity.id,session_id:identity.session,role:'authenticated'})]);
  const times=[];let cards=0;for(let i=0;i<10;i++){const start=performance.now();const r=(await db.query("select public.nearby('list_nearby') result")).rows[0].result;if(r.error)throw Error(r.error);cards=r.items.length;times.push(+(performance.now()-start).toFixed(3));}
  await db.query('reset role');
  const versions=(await db.query('select version() postgres,extensions.postgis_lib_version() postgis')).rows[0];
  const sorted=[...times].sort((a,b)=>a-b);
  const evidence={environment:{...versions,platform:process.platform,node:process.version},synthetic_accounts:size,returned_cards:cards,api_ms:times,median_ms:sorted[5],p95_ms:sorted[9],query_execution_ms:plan['Execution Time'],query_planning_ms:plan['Planning Time'],spatial_index_used:nodes.some(n=>n.index==='current_locations_point_gist'),plan_nodes:nodes,limitations:'Native SQL harness; no phone frame profiling, websocket, Storage network transfer or battery evidence. Synthetic rows rolled back.'};
  await writeFile('evidence/performance.json',JSON.stringify(evidence,null,2)+'\n');console.log(JSON.stringify(evidence));
}finally{await db.query('rollback');await db.end();}
