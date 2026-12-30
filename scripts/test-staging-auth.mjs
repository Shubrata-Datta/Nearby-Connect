import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {writeFile} from 'node:fs/promises';
import {accounts,runId,auth,rpc,config,saveLedger,cleanupAccounts} from './staging-api.mjs';
const email=`p8-${runId}-email@example.invalid`,password=randomUUID()+'aA!9',nextPassword=randomUUID()+'aA!9';
let mailRegistration='not-run',mailFailure;
await saveLedger();
try{
  try{await auth('signup',{email,password});mailRegistration='accepted-delivery-unverified';}
  catch(error){mailRegistration='blocked';mailFailure=error.message;}
  // Admin-generated codes exercise hosted verification and recovery without
  // sending mail to an external person. This does not prove SMTP delivery.
  const generated=await auth('admin/generate_link',{type:'signup',email,password,options:{redirect_to:'com.nearby.pilot://auth'}},{admin:true});
  const account={id:(generated.user??generated).id,email,password};accounts.push(account);await saveLedger();
  const code=(generated.properties??generated).email_otp;assert.match(code,/^\d{8}$/);
  const confirmed=await auth('verify',{email,token:code,type:'signup'});account.token=confirmed.access_token;
  assert.equal((await rpc(account.token,'save_profile',{display_name:'P8 synthetic email',adult:true,terms:'pilot-1'})).onboarded,true);
  const recovery=await auth('admin/generate_link',{type:'recovery',email},{admin:true});
  const session=await auth('verify',{email,token:(recovery.properties??recovery).email_otp,type:'recovery'});account.token=session.access_token;
  await auth('user',{password:nextPassword},{token:account.token,method:'PUT'});account.password=nextPassword;await saveLedger();
  const response=await fetch(`${config.base}/auth/v1/logout?scope=global`,{method:'POST',headers:{apikey:config.pub,Authorization:`Bearer ${account.token}`}});
  assert.ok(response.ok);assert.equal((await rpc(account.token,'bootstrap')).error,'AUTH_REQUIRED');
  const restored=await auth('token?grant_type=password',{email,password:nextPassword});account.token=restored.access_token;
  assert.equal((await rpc(account.token,'bootstrap')).onboarded,true);
}finally{await cleanupAccounts();}
await writeFile('evidence/P8-auth.json',JSON.stringify({date:'2026-12-31',core:'pass',verificationCodeLength:8,adminGeneratedSignupAndRecovery:true,passwordChange:true,logoutRevocation:true,restoredSignIn:true,syntheticAccountRemoved:true,mailRegistration,mailFailure,smtpDelivery:'not verified'},null,2)+'\n');
console.log(`STAGING AUTH verification/recovery/password/logout/sign-in/deletion passed using isolated admin-generated codes. Normal email signup: ${mailRegistration}; SMTP delivery is not verified.`);
