export async function cleanJobs(api,{deadline=Date.now()+100000}={}){
  const result={purged:0,retry:0};
  const jobs=await api.worker('purge_candidates');
  for(const job of jobs.items){
    if(Date.now()>=deadline){result.retry++;break;}
    try{
      await api.remove('nearby-staging',[job.staging_key]);
      await api.remove('nearby-media',[job.object_key,job.thumb_key]);
      await api.worker('purge_complete',{asset_id:job.id});result.purged++;
    }catch(_){result.retry++;}
  }
  return result;
}
export async function runJobs(api,{deadline=Date.now()+100000}={}){
  const result={purged:0,deleted:0,retry:0};
  try{Object.assign(result,await cleanJobs(api,{deadline}));}catch(_){result.retry++;}
  const jobs=await api.worker('deletion_candidates');
  for(const job of jobs.items){
    if(Date.now()>=deadline){result.retry++;break;}
    try{await api.deleteUser(job.user_id);await api.worker('finish_deletion',{job_id:job.id});result.deleted++;}
    catch(_){result.retry++;}
  }
  return result;
}
