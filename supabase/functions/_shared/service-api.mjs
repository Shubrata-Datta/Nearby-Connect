// Fetch-only transport shared by Node and Supabase Edge. Never logs responses,
// tokens, object keys, user content or coordinates.
export function serviceApi(config,fetcher=fetch){
  const admin={apikey:config.secret,...(config.secret.startsWith('eyJ')?{Authorization:`Bearer ${config.secret}`}:{})};
  async function request(route,options={}){
    const r=await fetcher(`${config.base}${route}`,{signal:AbortSignal.timeout(15000),...options});
    if(!r.ok)throw Error(r.status===401?'AUTH_REQUIRED':'UNAVAILABLE');
    return r;
  }
  async function rpc(name,operation,payload,token){
    const r=await request(`/rest/v1/rpc/${name}`,{method:'POST',headers:{...(token?{apikey:config.pub,Authorization:`Bearer ${token}`}:admin),'Content-Type':'application/json'},body:JSON.stringify({operation,payload})});
    const result=await r.json();if(result.error)throw Error(result.error);return result;
  }
  return {
    user:async(token)=>{if(!token)throw Error('AUTH_REQUIRED');return (await request('/auth/v1/user',{headers:{apikey:config.pub,Authorization:`Bearer ${token}`}})).json();},
    call:(op,a={},token)=>rpc('nearby',op,a,token),
    worker:(op,a={})=>rpc('nearby_worker',op,a),
    putBytes:async(bucket,key,bytes,mime)=>{await request(`/storage/v1/object/${bucket}/${encodeURIComponent(key)}`,{method:'POST',headers:{...admin,'Content-Type':mime,'x-upsert':'true'},body:bytes});},
    remove:async(bucket,keys)=>{await request(`/storage/v1/object/${bucket}`,{method:'DELETE',headers:{...admin,'Content-Type':'application/json'},body:JSON.stringify({prefixes:keys})});},
    get:(key,range)=>request(`/storage/v1/object/authenticated/nearby-media/${encodeURIComponent(key)}`,{headers:{...admin,...(range?{Range:range}:{})}}),
    deleteUser:async(id)=>{
      if(!/^[0-9a-f-]{36}$/.test(id))throw Error('INVALID_INPUT');
      const r=await fetcher(`${config.base}/auth/v1/admin/users/${id}`,{method:'DELETE',signal:AbortSignal.timeout(15000),headers:admin});
      if(!r.ok&&r.status!==404)throw Error('DELETION_RETRY');
    },
  };
}
