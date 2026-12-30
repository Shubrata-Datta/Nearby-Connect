import {auth,rpc} from './local-api.mjs';

// Explicit, fictional, local-only demo credentials. Never reused outside this stack.
const password='Nearby-Synthetic!2026';
for(const [email,name] of [['mina@example.invalid','মিনা'],['rafi@example.invalid','Rafi'],['tuli@example.invalid','Tuli'],['operator@example.invalid','Pilot operator']]){
  try{await auth('admin/users',{email,password,email_confirm:true},{admin:true});}
  catch(_){/* Existing synthetic account: sign in without resetting its password. */}
  const session=await auth('token?grant_type=password',{email,password});
  const profile=await rpc(session.access_token,'save_profile',{display_name:name,terms:'pilot-1',adult:true,interests:['Badminton']});
  if(!profile.onboarded)throw Error('LOCAL_SEED_FAILED');
}
console.log('Four synthetic local accounts are ready and hidden. See LOCAL_SETUP.md for sign-in and moderator provisioning.');
