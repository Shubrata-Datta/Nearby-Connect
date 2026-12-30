import {execFile} from 'node:child_process';
import {promisify} from 'node:util';
import {writeFile,mkdir} from 'node:fs/promises';
const exec=promisify(execFile);
const {stdout}=await exec(process.execPath,['node_modules/supabase/dist/supabase.js','status','--output','json'],{windowsHide:true});
const status=JSON.parse(stdout);
const values={SUPABASE_URL:status.API_URL??'http://127.0.0.1:54321',SUPABASE_PUBLISHABLE_KEY:status.PUBLISHABLE_KEY??status.ANON_KEY,SUPABASE_SERVICE_ROLE_KEY:status.SERVICE_ROLE_KEY??status.SECRET_KEY,LOCAL_DATABASE_URL:status.DB_URL,FFMPEG_PATH:'ffmpeg',FFPROBE_PATH:'ffprobe'};
if(!values.SUPABASE_PUBLISHABLE_KEY||!values.SUPABASE_SERVICE_ROLE_KEY||!values.LOCAL_DATABASE_URL)throw Error('LOCAL_STATUS_INCOMPLETE');
for(const value of Object.values(values)){if(typeof value!=='string'||/[\r\n]/.test(value))throw Error('INVALID_LOCAL_STATUS');}
await mkdir('.local',{recursive:true});
await writeFile('supabase/functions/.env.local',Object.entries(values).map(([k,v])=>`${k}=${v}`).join('\n')+'\n',{mode:0o600});
await writeFile('.local/flutter-service.json',JSON.stringify({SUPABASE_URL:values.SUPABASE_URL,SUPABASE_PUBLISHABLE_KEY:values.SUPABASE_PUBLISHABLE_KEY,LIVE_SERVICE_TEST:true}),{mode:0o600});
console.log('Ignored local service configuration created. No keys printed.');
