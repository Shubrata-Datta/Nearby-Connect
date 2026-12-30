-- Filter protected assets before LIMIT, then retain the existing post-lock check.
-- Otherwise 50 older active avatars can starve every eligible expired asset.
create or replace function private.worker_ops(op text,a jsonb) returns jsonb language plpgsql set search_path='' as $$
declare m private.media_assets; items jsonb;
begin
  if op in ('claim_media','complete_media','fail_media','purge_complete') then
    select * into m from private.media_assets where id=(a->>'asset_id')::uuid for update;
    if m.id is null then return '{}'; end if;
    if op='claim_media' then
      if m.owner is distinct from (a->>'owner')::uuid or not private.active(m.owner) then raise exception 'UNAVAILABLE'; end if;
      if m.state='ready' then return '{"ready":true}'; end if;
      if m.state not in ('uploading','failed','processing') or (m.state='processing' and m.locked_until>now()) then raise exception 'UNAVAILABLE'; end if;
      update private.media_assets set state='processing',token=gen_random_uuid(),locked_until=now()+interval '5 minutes' where id=m.id returning * into m;
      return jsonb_build_object('token',m.token,'staging_key',m.staging_key,'object_key',m.object_key,'thumb_key',m.thumb_key,'kind',m.kind,'mime',m.mime);
    elsif op in ('complete_media','fail_media') then
      if m.state<>'processing' or m.token is distinct from (a->>'token')::uuid then raise exception 'UNAVAILABLE'; end if;
      if op='complete_media' then
        if not (a ?& array['bytes','width','height','duration']) or a->>'bytes' is null or a->>'width' is null or a->>'height' is null or a->>'duration' is null
          or not private.active(m.owner) or (a->>'bytes')::bigint not between 1 and 26214400 or (a->>'width')::int not between 1 and 1920 or (a->>'height')::int not between 1 and 1920
          or (m.kind='video' and ((a->>'duration')::double precision not between 0.01 and 15.05)) then raise exception 'INVALID_INPUT'; end if;
        update private.media_assets set state='ready',output_bytes=(a->>'bytes')::bigint,width=(a->>'width')::int,height=(a->>'height')::int,duration=(a->>'duration')::double precision,locked_until=null,token=null where id=m.id;
      else update private.media_assets set state='failed',locked_until=null,token=null where id=m.id; end if;
      return '{}';
    elsif m.state<>'deleted' or ((exists(select 1 from private.profiles where avatar_id=m.id) or exists(select 1 from private.stories where asset_id=m.id and ((state='live' and expires_at>now()) or (state='draft' and created_at>now()-interval '24 hours'))))
      and exists(select 1 from private.accounts where id=m.owner and status<>'deleting')) then raise exception 'UNAVAILABLE';
    else delete from private.media_assets where id=m.id; return '{}'; end if;
  elsif op='purge_candidates' then
    items:='[]';
    for m in select assets.* from private.media_assets assets
      where (assets.state='deleted' or assets.created_at<=now()-interval '24 hours'
        or exists(select 1 from private.accounts where id=assets.owner and status='deleting'))
      and (not exists(select 1 from private.accounts where id=assets.owner and status<>'deleting')
        or ((assets.state<>'processing' or assets.locked_until<=now())
          and not exists(select 1 from private.profiles where avatar_id=assets.id)
          and not exists(select 1 from private.stories where asset_id=assets.id
            and ((state='live' and expires_at>now()) or (state='draft' and created_at>now()-interval '24 hours')))))
      order by assets.created_at limit 50 for update skip locked loop
      -- A fresh statement after locking sees any racing publication that committed.
      if exists(select 1 from private.accounts where id=m.owner and status<>'deleting') then
        if m.state='processing' and m.locked_until>now() then continue; end if;
        if exists(select 1 from private.profiles where avatar_id=m.id) then continue; end if;
        if exists(select 1 from private.stories where asset_id=m.id and ((state='live' and expires_at>now()) or (state='draft' and created_at>now()-interval '24 hours'))) then continue; end if;
      end if;
      update private.media_assets set state='deleted',token=null,locked_until=null where id=m.id;
      items:=items||jsonb_build_array(jsonb_build_object('id',m.id,'staging_key',m.staging_key,'object_key',m.object_key,'thumb_key',m.thumb_key));
    end loop;
    return jsonb_build_object('items',items);
  end if;
  return null;
end $$;

revoke execute on all functions in schema private from public,anon,authenticated;
grant execute on function private.dispatch(text,jsonb) to authenticated;
