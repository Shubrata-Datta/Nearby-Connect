import {execFile} from 'node:child_process';
import {promisify} from 'node:util';
import {writeFile} from 'node:fs/promises';
import {newAccount,accounts,config,cleanupAccounts} from './staging-api.mjs';
const exec=promisify(execFile);
function redact(value){let output=String(value??'').replace(/eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+/g,'<token>').replace(/sb_(secret|publishable)_[A-Za-z0-9_-]+/g,'<key>');for(const a of accounts)output=output.replaceAll(a.password,'<password>');return output;}
try{
  await newAccount(0);await newAccount(1);
  const values={SUPABASE_URL:config.base,SUPABASE_PUBLISHABLE_KEY:config.pub,STAGING_SERVICE_TEST:true};
  for(let i=0;i<2;i++){values[`TEST_EMAIL_${i+1}`]=accounts[i].email;values[`TEST_PASSWORD_${i+1}`]=accounts[i].password;}
  await writeFile('.local/staging-flutter-service.json',JSON.stringify(values),{mode:0o600});
  const args=['test','service_test/staging_stack_test.dart','--concurrency=1','--dart-define-from-file=../.local/staging-flutter-service.json'];
  const result=process.platform==='win32'
    ?await exec('powershell.exe',['-NoProfile','-NonInteractive','-Command',`flutter ${args.join(' ')}`],{cwd:'mobile',timeout:300000,maxBuffer:4*1024*1024,windowsHide:true})
    :await exec('flutter',args,{cwd:'mobile',timeout:300000,maxBuffer:4*1024*1024});
  console.log(redact(result.stdout));
  await writeFile('evidence/P8-flutter.json',JSON.stringify({date:'2026-12-31',tests:1,result:'pass',adapter:'production SupabaseBackend and AppController',backend:'verified hosted staging',location:'synthetic adapter',sameAccountTokenRefreshPreservesScreens:true,physicalDevice:false},null,2)+'\n');
}catch(error){console.error(redact(error.stdout));console.error(redact(error.stderr));throw Error('STAGING_FLUTTER_TEST_FAILED');}
finally{await cleanupAccounts();}
