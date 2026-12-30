import {randomUUID} from 'node:crypto';
import {writeFile} from 'node:fs/promises';
import {auth} from './staging-api.mjs';
import {STAGING_REF} from './staging-cli.mjs';
const file='.local/staging-phone-accounts.json',run=randomUUID();
const record={project_ref:STAGING_REF,purpose:'Synthetic private two-phone checks only; delete in-app after testing',created:'2026-12-31',accounts:['A','B'].map(label=>({label,email:`p8-phone-${run}-${label.toLowerCase()}@example.invalid`,password:randomUUID()+'aA!9'}))};
// Refuse to replace existing phone accounts or the owner's edited credentials.
await writeFile(file,JSON.stringify(record,null,2)+'\n',{flag:'wx',mode:0o600});
for(const account of record.accounts){
  const user=await auth('admin/users',{email:account.email,password:account.password,email_confirm:true},{admin:true});account.id=user.id;
  await writeFile(file,JSON.stringify(record,null,2)+'\n',{mode:0o600});
}
console.log('Created two isolated, confirmed synthetic phone accounts. Open ignored .local/staging-phone-accounts.json in your editor for credentials; no passwords printed. Complete profile/guidelines in the app.');
