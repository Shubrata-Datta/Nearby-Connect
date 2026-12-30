import { localConfig,makeApi } from '../media/gateway.mjs';
import {runJobs} from '../_shared/jobs.mjs';
export {runJobs} from '../_shared/jobs.mjs';
import { pathToFileURL } from 'node:url';
import path from 'node:path';

if(process.argv[1] && import.meta.url===pathToFileURL(path.resolve(process.argv[1])).href){
  const api=makeApi(localConfig());
  if(process.argv.includes('--once'))console.log(JSON.stringify(await runJobs(api)));
  else {
    let running=false;
    const tick=async()=>{if(running)return;running=true;try{console.log(JSON.stringify(await runJobs(api)));}catch(_){console.log('LOCAL_WORKER_RETRY');}finally{running=false;}};
    await tick();setInterval(tick,60000);
  }
}
