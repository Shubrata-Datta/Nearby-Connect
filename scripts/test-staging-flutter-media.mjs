import {execFile} from 'node:child_process';
import {promisify} from 'node:util';
import {mkdir,mkdtemp,writeFile,rm} from 'node:fs/promises';
import path from 'node:path';
import {newAccount,accounts,config,cleanupAccounts} from './staging-api.mjs';
import {runFF} from '../supabase/functions/media/pipeline.mjs';

const exec=promisify(execFile);
await mkdir('.local',{recursive:true});
const directory=await mkdtemp(path.resolve('.local','p9-flutter-media-'));
let evidence;
try{
  await newAccount('flutter-media-owner');await newAccount('flutter-media-outsider');
  const photo=path.join(directory,'photo.png'),video=path.join(directory,'video.mp4'),ff=process.env.FFMPEG_PATH??'ffmpeg';
  await runFF(ff,['-v','error','-f','lavfi','-i','color=c=purple:s=64x64','-frames:v','1',photo]);
  await runFF(ff,['-v','error','-f','lavfi','-i','testsrc2=s=64x64:r=10','-t','1','-c:v','libx264','-pix_fmt','yuv420p',video]);
  const values={SUPABASE_URL:config.base,SUPABASE_PUBLISHABLE_KEY:config.pub,STAGING_SERVICE_TEST:true,TEST_PHOTO:photo,TEST_VIDEO:video};
  for(let i=0;i<2;i++){values[`TEST_EMAIL_${i+1}`]=accounts[i].email;values[`TEST_PASSWORD_${i+1}`]=accounts[i].password;}
  const settings=path.join(directory,'config.json');await writeFile(settings,JSON.stringify(values),{mode:0o600,flag:'wx'});
  const args=['test','service_test/staging_media_test.dart','--concurrency=1',`--dart-define-from-file=../${path.relative(process.cwd(),settings).replaceAll('\\','/')}`];
  const result=process.platform==='win32'
    ?await exec('powershell.exe',['-NoProfile','-NonInteractive','-Command',`flutter ${args.map(a=>`'${a.replaceAll("'","''")}'`).join(' ')}`],{cwd:'mobile',timeout:750000,maxBuffer:4*1024*1024,windowsHide:true})
    :await exec('flutter',args,{cwd:'mobile',timeout:750000,maxBuffer:4*1024*1024});
  if(!result.stdout.includes('All tests passed!'))throw Error('FLUTTER_MEDIA_RESULT_MISSING');
  evidence={date:new Date().toLocaleDateString('en-CA',{timeZone:'Asia/Dhaka'}),tests:1,result:'pass',adapter:'production Drafts, SupabaseBackend and bounded HTTP uploader',backend:'verified hosted staging; Render FFmpeg processing, Supabase Edge and private Storage',observed:['photo and video upload/publication','canonical JPEG and MP4 download','anonymous 401 and unrelated account 403','32-byte authorized ranges','ready upload retry idempotence','exactly two Friends Stories'],fixtures:'isolated synthetic accounts and generated media; removed through normal worker'};
}catch(error){
  let diagnostics=String(error.stdout??'')+'\n'+String(error.stderr??'');
  for(const account of accounts)for(const field of ['email','password','token','refresh'])if(account[field])diagnostics=diagnostics.replaceAll(account[field],'<redacted>');
  diagnostics=diagnostics.replace(/eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+/g,'<token>').replace(/sb_(secret|publishable)_[A-Za-z0-9_-]+/g,'<key>');
  await writeFile('.local/p9-flutter-media-failure.log',diagnostics);
  // SDK diagnostics may contain credentials. Only a safe category leaves this runner.
  throw Error('STAGING_FLUTTER_MEDIA_FAILED');
}finally{
  try{await cleanupAccounts();}finally{await rm(directory,{recursive:true,force:true});}
}
await writeFile('evidence/P9-flutter-media.json',JSON.stringify(evidence,null,2)+'\n');
console.log('STAGING FLUTTER MEDIA: production photo/video pipeline passed, including private reads and idempotent retry.');
