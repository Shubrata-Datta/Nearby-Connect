// Staging-only test data helpers. No schema changes, shared clock changes,
// production accounts, or unscoped timestamp updates are permitted here.
import assert from 'node:assert/strict';
import {writeFile} from 'node:fs/promises';
import {accounts,runId} from './staging-api.mjs';
import {stagingQuery} from './staging-cli.mjs';

const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
function ownedFixture(account){
  assert.ok(accounts.includes(account),'Only this run may manage its fixture');
  assert.match(account.id,uuid);
  assert.ok(account.email.startsWith(`p8-${runId}-`));
  assert.match(account.email,/^p8-[a-f0-9-]+-[a-z0-9]+@example\.invalid$/);
  return account;
}
export async function fixtureMediaObjects(account){
  ownedFixture(account);
  const file=`.local/staging-media-objects-${runId}.sql`;
  await writeFile(file,`select coalesce(json_agg(json_build_object(
    'id',m.id,'staging_key',m.staging_key,'object_key',m.object_key,'thumb_key',m.thumb_key
  )),'[]'::json) as assets from private.media_assets m
  join auth.users u on u.id=m.owner
  where u.id='${account.id}' and u.email='${account.email}';`);
  return (await stagingQuery(file)).rows[0].assets;
}
export async function expireFixtureStory(account,storyId,assetId){
  ownedFixture(account);assert.match(storyId,uuid);assert.match(assetId,uuid);
  const file=`.local/staging-media-expiry-${runId}.sql`;
  await writeFile(file,`do $fixture$
  declare changed integer;
  begin
    update private.stories s
    set published_at=now()-interval '24 hours 1 minute',expires_at=now()-interval '1 minute'
    where s.id='${storyId}' and s.asset_id='${assetId}' and s.author='${account.id}'
      and s.state='live' and s.created_at>now()-interval '15 minutes'
      and exists(select 1 from auth.users u where u.id=s.author and u.email='${account.email}')
      and exists(select 1 from private.media_assets m where m.id=s.asset_id and m.owner=s.author);
    get diagnostics changed=row_count;
    if changed<>1 then raise exception 'EXPIRY_FIXTURE_SCOPE_MISMATCH'; end if;
  end $fixture$;`);
  await stagingQuery(file,{readOnly:false});
}

export function addSyntheticGpsExif(jpeg){
  // A real TIFF GPS IFD containing only synthetic zero coordinates.
  const tiff=Buffer.alloc(128);tiff.write('II');tiff.writeUInt16LE(42,2);tiff.writeUInt32LE(8,4);tiff.writeUInt16LE(1,8);
  tiff.writeUInt16LE(0x8825,10);tiff.writeUInt16LE(4,12);tiff.writeUInt32LE(1,14);tiff.writeUInt32LE(26,18);tiff.writeUInt16LE(4,26);
  for(const [at,tag,type,count,value] of [[28,1,2,2,78],[40,2,5,3,80],[52,3,2,2,69],[64,4,5,3,104]]){
    tiff.writeUInt16LE(tag,at);tiff.writeUInt16LE(type,at+2);tiff.writeUInt32LE(count,at+4);tiff.writeUInt32LE(value,at+8);
  }
  for(let at=80;at<128;at+=8)tiff.writeUInt32LE(1,at+4);
  const exif=Buffer.concat([Buffer.from('Exif\0\0'),tiff]),segment=Buffer.alloc(4);
  segment[0]=255;segment[1]=225;segment.writeUInt16BE(exif.length+2,2);
  return Buffer.concat([jpeg.subarray(0,2),segment,exif,jpeg.subarray(2)]);
}
