import { localConfig,makeApi } from './gateway.mjs';
import { pathToFileURL } from 'node:url';
import path from 'node:path';

export async function clean(api){
  const jobs=await api.worker('purge_candidates');
  let purged=0;
  for(const job of jobs.items){
    // Storage API deletes first; repeat safely after an interrupted job.
    await api.remove('nearby-staging',[job.staging_key]);
    await api.remove('nearby-media',[job.object_key,job.thumb_key]);
    await api.worker('purge_complete',{asset_id:job.id});purged++;
  }
  return purged;
}
if(process.argv[1] && import.meta.url===pathToFileURL(path.resolve(process.argv[1])).href){console.log(`Purged ${await clean(makeApi(localConfig()))} eligible local assets`);}
