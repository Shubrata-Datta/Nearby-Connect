import {execFile} from 'node:child_process';
import {promisify} from 'node:util';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
const exec=promisify(execFile);
export async function startLocalStack({run=exec,log=console.log,error=console.error}={}){
  try{
    await run(process.execPath,['node_modules/supabase/dist/supabase.js','start','--exclude','studio,postgres-meta,imgproxy,logflare,vector,supavisor,edge-runtime'],{timeout:1200000,maxBuffer:16*1024*1024,windowsHide:true});
    // CLI table formats and credential types change. Never forward its output,
    // including stderr: pattern-based redaction cannot cover unknown formats.
    log('Disposable local Supabase services started; raw CLI output withheld.');
    return true;
  }catch{
    error('Disposable local Supabase startup failed; raw CLI output withheld because it can contain credentials.');
    return false;
  }
}
if(process.argv[1]&&path.resolve(process.argv[1])===fileURLToPath(import.meta.url))process.exitCode=await startLocalStack()?0:1;
