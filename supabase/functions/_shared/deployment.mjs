export const stagingRef='egipltbwzuxlfkbajwlj';
export const stagingOrigin=`https://${stagingRef}.supabase.co`;
export function stagingConfig(env){
  const base=new URL(env.SUPABASE_URL??'');
  if(env.NEARBY_ENV!=='staging'||base.href!==stagingOrigin+'/')throw Error('STAGING_TARGET_REQUIRED');
  let pub=env.SUPABASE_PUBLISHABLE_KEY,secret=env.SUPABASE_SERVICE_ROLE_KEY;
  if(env.SUPABASE_PUBLISHABLE_KEYS)pub=JSON.parse(env.SUPABASE_PUBLISHABLE_KEYS).default??pub;
  if(env.SUPABASE_SECRET_KEYS)secret=JSON.parse(env.SUPABASE_SECRET_KEYS).default??secret;
  if(!pub||!secret||pub.startsWith('sb_secret_'))throw Error('STAGING_CONFIG_REQUIRED');
  for(const [value,role] of [[pub,'anon'],[secret,'service_role']]){
    if(value.startsWith('eyJ')){
      const claim=JSON.parse(atob(value.split('.')[1].replace(/-/g,'+').replace(/_/g,'/')));
      if(claim.role!==role||claim.ref!==stagingRef)throw Error('STAGING_KEY_MISMATCH');
    }else if(!value.startsWith(role==='anon'?'sb_publishable_':'sb_secret_'))throw Error('STAGING_KEY_TYPE');
  }
  return {base:stagingOrigin,pub,secret};
}
export function processorOrigin(value){
  if(!value)return null;
  const uri=new URL(value);
  if(uri.protocol!=='https:'||uri.username||uri.password||uri.port||uri.pathname!=='/'||uri.search||uri.hash||!uri.hostname.endsWith('.onrender.com'))throw Error('STAGING_PROCESSOR_ORIGIN_REQUIRED');
  return uri.origin;
}
