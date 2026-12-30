import {processorOrigin} from './deployment.mjs';
const privateHeaders={'Cache-Control':'no-store, private, max-age=0','X-Content-Type-Options':'nosniff'};
export function mediaRange(value){
  if(value==null)return null;
  const match=/^bytes=(\d+)-(\d*)$/.exec(value);if(!match)throw Error('INVALID_RANGE');
  const start=Number(match[1]),end=match[2]?Number(match[2]):start+1048575;
  if(!Number.isSafeInteger(start)||!Number.isSafeInteger(end)||end<start||end-start>=1048576)throw Error('INVALID_RANGE');
  return `bytes=${start}-${end}`;
}
export function mediaHandler(api,{processorUrl,fetcher=fetch}={}){
  const processor=processorOrigin(processorUrl);
  return async(request)=>{
    if(request.headers.has('origin'))return new Response(null,{status:403,headers:privateHeaders});
    const url=new URL(request.url),pathname=url.pathname.replace(/^\/(?:functions\/v1\/)?nearby-media(?=\/|$)/,'');
    const match=/^\/media\/([0-9a-f-]{36})$/.exec(pathname);
    if(!match||!['GET','PUT'].includes(request.method))return new Response(null,{status:404,headers:privateHeaders});
    try{
      const id=match[1],token=/^Bearer (.+)$/.exec(request.headers.get('authorization')??'')?.[1];
      const user=await api.user(token);
      if(request.method==='PUT'){
        const info=await api.call('media_upload_info',{asset_id:id},token);
        if(info.owner!==user.id)throw Error('UNAVAILABLE');
        if(!processor)return Response.json({error:'MEDIA_PROCESSOR_UNAVAILABLE'},{status:503,headers:privateHeaders});
        const declared=Number(request.headers.get('content-length'));
        if(request.headers.get('content-type')!==info.mime||(declared&&declared!==Number(info.bytes)))throw Error('INVALID_MEDIA');
        if(!['photo','video'].includes(info.kind)||Number(info.bytes)>(info.kind==='photo'?8388608:26214400))throw Error('INVALID_MEDIA');
        const upstream=await fetcher(`${processor}/media/${id}`,{method:'PUT',redirect:'error',signal:AbortSignal.timeout(120000),duplex:'half',headers:{Authorization:`Bearer ${token}`,'Content-Type':info.mime},body:request.body});
        if(![200,401,403,422,429].includes(upstream.status)||!upstream.headers.get('content-type')?.includes('application/json'))throw Error('MEDIA_PROCESSOR_UNAVAILABLE');
        const result=await upstream.text();
        if(result.length>2048)throw Error('MEDIA_PROCESSOR_UNAVAILABLE');
        return new Response(result,{status:upstream.status,headers:{...privateHeaders,'Content-Type':'application/json'}});
      }
      const variant=url.searchParams.get('variant')??'main';
      if(!['main','thumb'].includes(variant))throw Error('UNAVAILABLE');
      const args={asset_id:id,variant};
      const grant=await api.call('read_media',args,token);
      const range=mediaRange(request.headers.get('range'));
      const upstream=await api.get(grant.object_key,range);
      const reader=upstream.body.getReader();let pending,offset=0;
      const body=new ReadableStream({
        async pull(controller){
          try{
            if(!pending||offset>=pending.length){const next=await reader.read();if(next.done){controller.close();return;}pending=next.value;offset=0;}
            await api.call('read_media',args,token);
            controller.enqueue(pending.subarray(offset,offset+65536));offset+=65536;
          }catch(_){await reader.cancel().catch(()=>{});controller.error(Error('UNAVAILABLE'));}
        },
        cancel:()=>reader.cancel(),
      });
      const headers={...privateHeaders,'Content-Type':grant.mime,'Accept-Ranges':'bytes'};
      for(const name of ['content-range','content-length'])if(upstream.headers.has(name))headers[name]=upstream.headers.get(name);
      return new Response(body,{status:upstream.status===206?206:200,headers});
    }catch(error){
      const status=error.message==='AUTH_REQUIRED'?401:error.message==='INVALID_RANGE'?416:error.message==='INVALID_MEDIA'?422:error.message==='MEDIA_PROCESSOR_UNAVAILABLE'?503:403;
      return Response.json({error:status===503?'MEDIA_PROCESSOR_UNAVAILABLE':status===401?'AUTH_REQUIRED':status===422?'INVALID_MEDIA':'UNAVAILABLE'},{status,headers:privateHeaders});
    }
  };
}
