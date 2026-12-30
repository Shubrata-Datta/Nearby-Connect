import {createHmac,randomUUID} from 'node:crypto';
export function workerHeaders(token,{time=Math.floor(Date.now()/1000),nonce=randomUUID()}={}){
  const stamp=String(time);
  return {'x-nearby-time':stamp,'x-nearby-nonce':nonce,'x-nearby-signature':createHmac('sha256',token).update(`${stamp}.${nonce}`).digest('hex')};
}
