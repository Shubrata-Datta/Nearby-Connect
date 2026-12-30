import {execFile} from 'node:child_process';
import {promisify} from 'node:util';
import {readFile} from 'node:fs/promises';

export const STAGING_REF='egipltbwzuxlfkbajwlj';
export const STAGING_NAME='Nearby-Connect-Staging';
export const STAGING_URL=`https://${STAGING_REF}.supabase.co`;
const exec=promisify(execFile);
export async function cli(args){
  try {
    const {stdout}=await exec(process.execPath,['node_modules/supabase/dist/supabase.js',...args],{windowsHide:true,timeout:120000,maxBuffer:8*1024*1024});
    return stdout;
  } catch(error){
    // CLI output can include privileged values. Callers receive a category only.
    throw Error(`STAGING_CLI_FAILED ${args[0]} ${args[1]??''} exit=${error.code??'unknown'}`);
  }
}
export async function verifyStaging(){
  const linked=(await readFile('supabase/.temp/project-ref','utf8')).trim();
  if(linked!==STAGING_REF)throw Error('STAGING_LINK_MISMATCH');
  const list=JSON.parse(await cli(['projects','list','--output','json']));
  const target=list.find(p=>(p.id??p.ref)===linked);
  if(!target||target.name!==STAGING_NAME||target.region!=='ap-southeast-1'||target.status!=='ACTIVE_HEALTHY'||!target.linked)throw Error('STAGING_IDENTITY_MISMATCH');
  return {ref:linked,name:target.name,region:target.region};
}
export async function stagingQuery(file,{readOnly=true}={}){
  await verifyStaging();
  const output=await cli(['db','query',`--remote=${STAGING_REF}`,'--file',file,...(readOnly?['--read-only']:['--yes'])]);
  return JSON.parse(output);
}
