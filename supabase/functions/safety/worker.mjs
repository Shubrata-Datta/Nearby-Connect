import { clean } from '../media/cleanup.mjs';
import { localConfig,makeApi } from '../media/gateway.mjs';
import { pathToFileURL } from 'node:url';
import path from 'node:path';

export async function runJobs(api){
  const result={purged:0,deleted:0,retry:0};
  try{result.purged=await clean(api);}catch(_){result.retry++;}
  const jobs=await api.worker('deletion_candidates');
  for(const job of jobs.items){
    try{await api.deleteUser(job.user_id);await api.worker('finish_deletion',{job_id:job.id});result.deleted++;}
    catch(_){result.retry++;}
  }
  return result;
}
if(process.argv[1] && import.meta.url===pathToFileURL(path.resolve(process.argv[1])).href){
  const api=makeApi(localConfig());
  if(process.argv.includes('--once'))console.log(JSON.stringify(await runJobs(api)));
  else {
    let running=false;
    const tick=async()=>{if(running)return;running=true;try{console.log(JSON.stringify(await runJobs(api)));}catch(_){console.log('LOCAL_WORKER_RETRY');}finally{running=false;}};
    await tick();setInterval(tick,60000);
  }
}
