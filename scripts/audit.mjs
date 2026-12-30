import fs from 'node:fs/promises';
import path from 'node:path';
import assert from 'node:assert/strict';
async function files(root){const found=[];for(const e of await fs.readdir(root,{withFileTypes:true})){const p=path.join(root,e.name);if(e.isDirectory())found.push(...await files(p));else found.push(p);}return found;}
const mobile=await files('mobile/lib');let checks=0;
for(const file of mobile){const source=await fs.readFile(file,'utf8');assert.ok(!/\b(print|debugPrint)\s*\(/.test(source),`${file}: no sensitive console logging`);assert.ok(!/sb_secret_|SUPABASE_SERVICE_ROLE_KEY/.test(source.replace("!key.startsWith('sb_secret_')",'')),`${file}: no server secrets in mobile source`);checks++;}
const manifest=await fs.readFile('mobile/android/app/src/main/AndroidManifest.xml','utf8');
assert.ok(!/ACCESS_BACKGROUND_LOCATION|READ_CONTACTS|BLUETOOTH_SCAN|AD_ID|BILLING/.test(manifest));checks++;
const pubspec=await fs.readFile('mobile/pubspec.yaml','utf8');assert.ok(!/in_app_purchase|purchases_flutter|facebook|firebase_analytics|google_mobile_ads|contacts_service/.test(pubspec));checks++;
const config=JSON.parse((await fs.readFile('supabase/config.jsonc','utf8')).replace(/^\uFEFF/,''));assert.deepEqual(config.api.schemas,['public']);assert.equal(config.analytics.enabled,false);assert.equal(config.auth.email.enable_confirmations,true);checks++;
for(const bucket of ['nearby-staging','nearby-media'])assert.ok((await fs.readFile('supabase/migrations/20261230070459_p5_media.sql','utf8')).includes(`'${bucket}','${bucket}',false`));checks++;
assert.ok((await fs.readFile('.gitignore','utf8')).includes('!mobile/local.example.json'));checks++;
console.log(`PRIVACY/CONFIG REVIEW ${checks} checks passed. This static review supplements authorization tests.`);
