import {execFile} from 'node:child_process';
import {promisify} from 'node:util';
const exec=promisify(execFile);
function redact(value){return value.replace(/eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+/g,'<local-token>').replace(/sb_(?:secret|publishable)_[A-Za-z0-9_-]+/g,'<local-key>').replace(/postgres(?:ql)?:\/\/[^\s"'<>]+/g,'<local-database>');}
try{
  const result=await exec(process.execPath,['node_modules/supabase/dist/supabase.js','start','--exclude','studio,postgres-meta,imgproxy,logflare,vector,supavisor,edge-runtime'],{timeout:1200000,maxBuffer:16*1024*1024,windowsHide:true});
  console.log(redact(result.stdout));console.log(redact(result.stderr));
}catch(error){console.error(redact((error.stdout??'')+'\n'+(error.stderr??'')));process.exitCode=1;}
