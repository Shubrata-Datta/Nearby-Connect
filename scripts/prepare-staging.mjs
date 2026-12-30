import {mkdir,readFile,writeFile} from 'node:fs/promises';
import {cli,verifyStaging,STAGING_REF,STAGING_URL} from './staging-cli.mjs';

await verifyStaging();
await mkdir('.local/staging-cli/supabase/.temp',{recursive:true});
await writeFile('.local/staging-cli/supabase/.temp/project-ref',STAGING_REF,{mode:0o600});
await writeFile('.local/staging-cli/supabase/config.jsonc',await readFile('supabase/staging.config.jsonc'),{mode:0o600});
await mkdir('.local/staging-cli/supabase/templates',{recursive:true});
for(const template of ['confirmation','recovery'])await writeFile(`.local/staging-cli/supabase/templates/${template}.html`,await readFile(`supabase/templates/${template}.html`),{mode:0o600});
// Capture keys directly into ignored files; never display CLI key output.
const raw=JSON.parse(await cli(['projects','api-keys',`--remote=${STAGING_REF}`,'--reveal','--output','json']));
const keys=Array.isArray(raw)?raw:raw.api_keys??raw.keys;
if(!Array.isArray(keys))throw Error('STAGING_KEY_FORMAT_UNEXPECTED');
const pub=keys.find(k=>k.type==='publishable'||k.api_key?.startsWith('sb_publishable_'))?.api_key??keys.find(k=>k.name==='anon')?.api_key;
const secret=keys.find(k=>k.type==='secret'||k.api_key?.startsWith('sb_secret_'))?.api_key??keys.find(k=>k.name==='service_role')?.api_key;
if(!pub||!secret)throw Error('STAGING_KEYS_UNAVAILABLE');
const config={NEARBY_ENV:'staging',SUPABASE_URL:STAGING_URL,SUPABASE_PUBLISHABLE_KEY:pub,MEDIA_URL:`${STAGING_URL}/functions/v1/nearby-media`};
await writeFile('mobile/staging.json',JSON.stringify(config,null,2)+'\n',{mode:0o600});
await writeFile('.local/staging.env',`NEARBY_ENV=staging\nSUPABASE_URL=${STAGING_URL}\nSUPABASE_PUBLISHABLE_KEY=${pub}\nSUPABASE_SERVICE_ROLE_KEY=${secret}\n`,{mode:0o600});
console.log('Verified staging identity; wrote ignored mobile/staging.json, .local/staging.env and isolated CLI configuration. No keys printed.');
