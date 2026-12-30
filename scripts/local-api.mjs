import {localConfig} from '../supabase/functions/media/gateway.mjs';
export const config=localConfig();
export async function auth(path,body,{admin=false}={}){
  const r=await fetch(`${config.base}/auth/v1/${path}`,{method:'POST',headers:{apikey:admin?config.secret:config.pub,Authorization:`Bearer ${admin?config.secret:config.pub}`,'Content-Type':'application/json'},body:JSON.stringify(body)});
  if(!r.ok)throw Error(`LOCAL_AUTH_FAILED ${r.status} ${path.split('?')[0]}`);return r.json();
}
export async function rpc(token,operation,payload={}){
  const r=await fetch(`${config.base}/rest/v1/rpc/nearby`,{method:'POST',headers:{apikey:config.pub,Authorization:`Bearer ${token}`,'Content-Type':'application/json'},body:JSON.stringify({operation,payload})});
  if(!r.ok){const error=await r.json().catch(()=>({}));const code=/^[A-Z0-9]{5,16}$/.test(error.code??'')?error.code:'UNKNOWN';throw Error(`LOCAL_RPC_FAILED ${r.status} ${operation} ${code}`);}return r.json();
}
