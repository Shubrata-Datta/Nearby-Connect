import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp,rm,writeFile,readFile } from 'node:fs/promises';
import path from 'node:path';
import os from 'node:os';
import { detectMime,validateProbe,processMedia,runFF,probeFile } from '../../functions/media/pipeline.mjs';
import { createGateway,validateRange,localConfig } from '../../functions/media/gateway.mjs';

test('T28 byte signatures, type limits and probe bounds fail closed',()=>{
  assert.throws(()=>detectMime(Buffer.from('not a media file')));
  assert.equal(detectMime(Buffer.from([255,216,255,0])),'image/jpeg');
  const p={streams:[{codec_type:'video',codec_name:'h264',width:64,height:64}],format:{duration:'16'}};
  assert.throws(()=>validateProbe(p,'video'));
  assert.throws(()=>validateProbe({...p,format:{duration:'1'},streams:[{...p.streams[0],width:100000}]},'video'));
  assert.throws(()=>validateProbe({...p,format:{duration:'1'},streams:[...p.streams,{codec_type:'attachment'}]},'video'));
  assert.throws(()=>validateProbe(p,'photo'));
});
test('T29 bounded ranges and local-only service configuration',()=>{
  assert.equal(validateRange('bytes=0-99'),'bytes=0-99');
  assert.equal(validateRange('bytes=100-'),'bytes=100-1048675');
  assert.throws(()=>validateRange('bytes=0-999999999'));
  assert.throws(()=>validateRange('bytes=0-1,3-9'));
  assert.throws(()=>localConfig({SUPABASE_URL:'https://outside.invalid',SUPABASE_PUBLISHABLE_KEY:'x',SUPABASE_SERVICE_ROLE_KEY:'x'}));
});
test('T28 real photo/video re-encoding and location metadata removal',{skip:!process.env.FFMPEG_PATH||!process.env.FFPROBE_PATH},async()=>{
  const directory=await mkdtemp(path.join(os.tmpdir(),'nearby-media-test-'));
  try{
    const photo=path.join(directory,'photo.png'),video=path.join(directory,'video.mp4'),long=path.join(directory,'long.mp4');
    const ff=process.env.FFMPEG_PATH;
    await runFF(ff,['-v','error','-f','lavfi','-i','color=c=teal:s=64x64','-frames:v','1',photo]);
    const image=await processMedia({input:photo,directory,kind:'photo',mime:'image/png'});
    assert.equal(detectMime(await readFile(image.output)),'image/jpeg');assert.equal(image.width,64);
    // Add a real TIFF GPS IFD to a synthetic JPEG, then verify the re-encode drops it.
    const tiff=Buffer.alloc(128);tiff.write('II');tiff.writeUInt16LE(42,2);tiff.writeUInt32LE(8,4);tiff.writeUInt16LE(1,8);
    tiff.writeUInt16LE(0x8825,10);tiff.writeUInt16LE(4,12);tiff.writeUInt32LE(1,14);tiff.writeUInt32LE(26,18);tiff.writeUInt16LE(4,26);
    for(const [at,tag,type,count,value] of [[28,1,2,2,78],[40,2,5,3,80],[52,3,2,2,69],[64,4,5,3,104]]){tiff.writeUInt16LE(tag,at);tiff.writeUInt16LE(type,at+2);tiff.writeUInt32LE(count,at+4);tiff.writeUInt32LE(value,at+8);}
    for(let at=80;at<128;at+=8)tiff.writeUInt32LE(1,at+4);
    const exif=Buffer.concat([Buffer.from('Exif\0\0'),tiff]),segment=Buffer.alloc(4);segment[0]=255;segment[1]=225;segment.writeUInt16BE(exif.length+2,2);
    const jpeg=await readFile(image.output),tagged=path.join(directory,'gps.jpg');await writeFile(tagged,Buffer.concat([jpeg.subarray(0,2),segment,exif,jpeg.subarray(2)]));
    const stripped=await processMedia({input:tagged,directory,kind:'photo',mime:'image/jpeg'});assert.ok(!(await readFile(stripped.output)).includes(Buffer.from('Exif\0\0')));
    const oversized=path.join(directory,'oversized');await writeFile(oversized,Buffer.alloc(8*1024*1024+1));await assert.rejects(processMedia({input:oversized,directory,kind:'photo',mime:'image/jpeg'}));
    await assert.rejects(processMedia({input:photo,directory,kind:'photo',mime:'image/jpeg'}));
    await runFF(ff,['-v','error','-f','lavfi','-i','color=c=teal:s=64x64:r=10','-t','1','-metadata','location=+00.0000+000.0000/','-c:v','libx264','-pix_fmt','yuv420p',video]);
    const encoded=await processMedia({input:video,directory,kind:'video',mime:'video/mp4'});
    assert.ok(encoded.duration<=15);assert.equal(encoded.mime,'video/mp4');
    const clean=await probeFile(encoded.output);assert.ok(!Object.keys(clean.format.tags??{}).some(k=>/location|GPS/i.test(k)));
    await runFF(ff,['-v','error','-f','lavfi','-i','color=c=teal:s=64x64:r=1','-t','16','-c:v','libx264',long]);
    await assert.rejects(processMedia({input:long,directory,kind:'video',mime:'video/mp4'}));
    const bad=path.join(directory,'malformed');await writeFile(bad,Buffer.from([255,216,255,0]));
    await assert.rejects(processMedia({input:bad,directory,kind:'photo',mime:'image/jpeg'}));
  }finally{await rm(directory,{recursive:true,force:true});}
});
test('T29 revocation during streaming prevents the next protected chunk',async()=>{
  let reads=0;
  const api={user:async()=>({id:'synthetic'}),call:async()=>{if(++reads>=3)throw Error('UNAVAILABLE');return {object_key:'key',mime:'video/mp4'};},get:async()=>new Response(Buffer.alloc(200000),{status:200})};
  const server=createGateway({api});server.listen(0,'127.0.0.1');await new Promise(resolve=>server.once('listening',resolve));
  try{await assert.rejects(async()=>{const response=await fetch(`http://127.0.0.1:${server.address().port}/media/00000000-0000-0000-0000-000000000001`,{headers:{Authorization:'Bearer synthetic'}});await response.arrayBuffer();});assert.equal(reads,3);}
  finally{server.closeAllConnections();await new Promise(resolve=>server.close(resolve));}
});
test('T29 gateway authorizes original, thumbnail and every range after account changes',async()=>{
  let blocked=false,reads=0;
  const api={
    user:async token=>{if(token!=='synthetic-user')throw Error('AUTH_REQUIRED');return {id:'owner'};},
    call:async(op,a,token)=>{reads++;if(blocked)throw Error('UNAVAILABLE');return {object_key:'random-key',mime:'image/jpeg'};},
    get:async()=>new Response(Buffer.from('synthetic bytes'),{status:206,headers:{'Content-Range':'bytes 0-14/15'}}),
  };
  const server=createGateway({api});server.listen(0,'127.0.0.1');await new Promise(resolve=>server.once('listening',resolve));
  const base=`http://127.0.0.1:${server.address().port}/media/00000000-0000-0000-0000-000000000001`;
  try{
    assert.equal((await fetch(base)).status,401);
    const headers={Authorization:'Bearer synthetic-user',Range:'bytes=0-14'};
    const first=await fetch(base,{headers});assert.equal(first.status,206);assert.equal(first.headers.get('cache-control'),'no-store, private, max-age=0');await first.arrayBuffer();assert.ok(reads>=2);
    blocked=true;
    assert.equal((await fetch(base,{headers})).status,403);
    assert.equal((await fetch(`${base}?variant=thumb`,{headers})).status,403);
  }finally{server.closeAllConnections();await new Promise(resolve=>server.close(resolve));}
});
