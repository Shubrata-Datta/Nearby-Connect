import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { readFile, stat } from 'node:fs/promises';
import path from 'node:path';

const exec=promisify(execFile);
export const limits={photo:8*1024*1024,video:25*1024*1024};
export function detectMime(bytes){
  if(bytes.length>=3 && bytes[0]===255 && bytes[1]===216 && bytes[2]===255)return 'image/jpeg';
  if(bytes.subarray(0,8).equals(Buffer.from([137,80,78,71,13,10,26,10])))return 'image/png';
  if(bytes.length>=12 && bytes.toString('ascii',0,4)==='RIFF' && bytes.toString('ascii',8,12)==='WEBP')return 'image/webp';
  if(bytes.length>=12 && bytes.toString('ascii',4,8)==='ftyp')return bytes.toString('ascii',8,12)==='qt  '?'video/quicktime':'video/mp4';
  throw Error('INVALID_MEDIA');
}
export function validateProbe(probe,kind){
  const streams=probe.streams??[],video=streams.filter(s=>s.codec_type==='video');
  if(video.length!==1 || streams.some(s=>!['video','audio'].includes(s.codec_type)) || streams.length>2)throw Error('INVALID_MEDIA');
  const v=video[0],width=+v.width,height=+v.height,duration=+(probe.format?.duration??v.duration??0);
  if(!Number.isFinite(width)||!Number.isFinite(height)||width<1||height<1||width>8192||height>8192||width*height>20000000)throw Error('INVALID_MEDIA');
  if(kind==='photo' && (!['mjpeg','png','webp'].includes(v.codec_name)||streams.length!==1))throw Error('INVALID_MEDIA');
  if(kind==='video' && (!Number.isFinite(duration)||duration<=0||duration>15))throw Error('INVALID_MEDIA');
  return {width,height,duration:kind==='photo'?0:duration};
}
export async function runFF(binary,args,timeout=45000){
  try{return await exec(binary,args,{timeout,maxBuffer:1024*1024,windowsHide:true});}
  catch(_){throw Error('MEDIA_PROCESSING_FAILED');}
}
export async function probeFile(file,ffprobe=process.env.FFPROBE_PATH??'ffprobe'){
  const {stdout}=await runFF(ffprobe,['-v','error','-max_alloc','67108864','-protocol_whitelist','file,pipe','-show_format','-show_streams','-of','json',file],10000);
  return JSON.parse(stdout);
}
export async function processMedia({input,directory,kind,mime,ffmpeg=process.env.FFMPEG_PATH??'ffmpeg',ffprobe=process.env.FFPROBE_PATH??'ffprobe'}){
  if(!['photo','video'].includes(kind))throw Error('INVALID_MEDIA');
  const size=(await stat(input)).size;
  if(size<=0||size>limits[kind])throw Error('INVALID_MEDIA');
  const header=(await readFile(input)).subarray(0,32);
  const actual=detectMime(header);
  if(actual!==mime || (kind==='photo')!==actual.startsWith('image/'))throw Error('INVALID_MEDIA');
  validateProbe(await probeFile(input,ffprobe),kind);
  const output=path.join(directory,kind==='photo'?'sanitized.jpg':'sanitized.mp4');
  const thumb=path.join(directory,'thumb.jpg');
  const common=['-nostdin','-hide_banner','-loglevel','error','-y','-max_alloc','67108864','-threads','1','-protocol_whitelist','file,pipe','-i',input,'-map','0:v:0','-map_metadata','-1','-map_chapters','-1','-sn','-dn','-filter_threads','1'];
  const scale="scale=w='min(1920,iw)':h='min(1920,ih)':force_original_aspect_ratio=decrease:force_divisible_by=2,setsar=1";
  if(kind==='photo')await runFF(ffmpeg,[...common,'-an','-frames:v','1','-vf',scale,'-q:v','3','-threads','1',output]);
  else await runFF(ffmpeg,[...common,'-map','0:a:0?','-t','15','-vf',scale,'-r','30','-c:v','libx264','-preset','fast','-crf','25','-pix_fmt','yuv420p','-c:a','aac','-ac','2','-ar','48000','-threads','1','-movflags','+faststart','-fs','26214401',output]);
  const outputSize=(await stat(output)).size;
  if(outputSize<=0||outputSize>limits[kind])throw Error('INVALID_MEDIA');
  const checked=validateProbe(await probeFile(output,ffprobe),kind);
  await runFF(ffmpeg,['-nostdin','-hide_banner','-loglevel','error','-y','-threads','1','-i',output,'-map','0:v:0','-an','-frames:v','1','-vf',"scale=w='min(256,iw)':h='min(256,ih)':force_original_aspect_ratio=decrease",'-map_metadata','-1','-map_chapters','-1','-q:v','5','-threads','1',thumb]);
  return {output,thumb,bytes:outputSize,...checked,mime:kind==='photo'?'image/jpeg':'video/mp4'};
}
