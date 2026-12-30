create table private.media_assets (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null references private.accounts(id) on delete cascade,
  client_id uuid not null,
  kind text not null check(kind in ('photo','video')),
  purpose text not null default 'story' check(purpose in ('story','avatar')),
  mime text not null,
  declared_bytes bigint not null check(declared_bytes>0 and declared_bytes<=26214400),
  state text not null default 'uploading' check(state in ('uploading','processing','ready','failed','deleted')),
  staging_key text not null unique default gen_random_uuid()::text,
  object_key text not null unique default gen_random_uuid()::text,
  thumb_key text not null unique default gen_random_uuid()::text,
  token uuid,
  locked_until timestamptz,
  output_bytes bigint,
  width integer,
  height integer,
  duration double precision,
  created_at timestamptz not null default now(),
  unique(owner,client_id)
);
create index media_assets_cleanup on private.media_assets(state,created_at);
alter table private.media_assets enable row level security;
create policy api_access on private.media_assets to nearby_api using(true) with check(true);
grant select,insert,update,delete on private.media_assets to nearby_api;
alter table private.stories add constraint stories_asset_fk foreign key(asset_id) references private.media_assets(id) on delete set null;
alter table private.profiles add constraint profiles_avatar_fk foreign key(avatar_id) references private.media_assets(id) on delete set null;
create unique index stories_one_asset on private.stories(asset_id) where asset_id is not null;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values
  ('nearby-staging','nearby-staging',false,26214400,array['image/jpeg','image/png','image/webp','video/mp4','video/quicktime']),
  ('nearby-media','nearby-media',false,26214400,array['image/jpeg','video/mp4']) on conflict(id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;
-- No client listing, raw upload, signed link or direct original/thumbnail read.
create policy nearby_gateway_only on storage.objects as restrictive for all to anon,authenticated
  using(bucket_id not in ('nearby-staging','nearby-media')) with check(bucket_id not in ('nearby-staging','nearby-media'));

create function private.media_ops(op text,a jsonb) returns jsonb language plpgsql set search_path='' as $$
declare u uuid; m private.media_assets; s private.stories; variant text;
begin
  if op not in ('begin_media','media_upload_info','attach_media_draft','publish_story','read_media','discard_media','save_avatar') then return null; end if;
  if op='publish_story' and not exists(select 1 from private.stories where id=(a->>'story_id')::uuid and kind<>'text') then return null; end if;
  u:=private.actor();
  if op='begin_media' then
    perform private.only_keys(a,array['client_id','kind','mime','bytes','purpose']);
    if a->>'purpose'='avatar' and a->>'kind'<>'photo' then raise exception 'INVALID_INPUT'; end if;
    if (a->>'kind'='photo' and (a->>'mime' not in ('image/jpeg','image/png','image/webp') or (a->>'bytes')::bigint>8388608))
      or (a->>'kind'='video' and a->>'mime' not in ('video/mp4','video/quicktime')) then raise exception 'INVALID_INPUT'; end if;
    select * into m from private.media_assets where owner=u and client_id=(a->>'client_id')::uuid;
    if m.id is null then
      perform private.consume(u,'uploads',5,3600);
      insert into private.media_assets(owner,client_id,kind,mime,declared_bytes,purpose) values(u,(a->>'client_id')::uuid,a->>'kind',a->>'mime',(a->>'bytes')::bigint,coalesce(a->>'purpose','story')) returning * into m;
    end if;
    return jsonb_build_object('id',m.id,'state',m.state,'kind',m.kind);
  elsif op in ('attach_media_draft','publish_story') then
    if op='attach_media_draft' then
      perform private.only_keys(a,array['client_id','asset_id','audience']);
      select * into m from private.media_assets where id=(a->>'asset_id')::uuid and owner=u for update;
      if m.id is null then raise exception 'UNAVAILABLE'; end if;
      if m.state<>'ready' or m.purpose<>'story' then raise exception 'MEDIA_NOT_READY'; end if;
      select * into s from private.stories where author=u and client_id=(a->>'client_id')::uuid;
      if s.id is null then
        perform private.consume(u,'stories',10,3600);
        insert into private.stories(author,client_id,audience,kind,asset_id) values(u,(a->>'client_id')::uuid,coalesce(a->>'audience','friends'),m.kind,m.id) returning * into s;
      end if;
      return jsonb_build_object('id',s.id,'state',s.state);
    end if;
    perform private.only_keys(a,array['story_id']);
    select * into s from private.stories where id=(a->>'story_id')::uuid and author=u;
    if s.id is null then raise exception 'UNAVAILABLE'; end if;
    select * into m from private.media_assets where id=s.asset_id and owner=u for update;
    if m.id is null or m.state<>'ready' then raise exception 'MEDIA_NOT_READY'; end if;
    select * into s from private.stories where id=(a->>'story_id')::uuid and author=u for update;
    if s.state='draft' then
      update private.stories set state='live',published_at=now(),expires_at=now()+interval '24 hours' where id=s.id returning * into s;
      perform private.notify_story_author(u);
    elsif s.state<>'live' or s.expires_at<=now() then raise exception 'UNAVAILABLE'; end if;
    return jsonb_build_object('id',s.id,'expires_at',s.expires_at);
  end if;
  perform private.only_keys(a,case when op='read_media' then array['asset_id','variant'] else array['asset_id'] end);
  if op='save_avatar' and a->>'asset_id' is null then update private.profiles set avatar_id=null where id=u; return '{}'; end if;
  if op in ('discard_media','save_avatar') then select * into m from private.media_assets where id=(a->>'asset_id')::uuid for update;
  else select * into m from private.media_assets where id=(a->>'asset_id')::uuid; end if;
  if m.id is null then raise exception 'UNAVAILABLE'; end if;
  if op='save_avatar' then
    if m.owner<>u or m.state<>'ready' or m.kind<>'photo' or m.purpose<>'avatar' then raise exception 'UNAVAILABLE'; end if;
    update private.profiles set avatar_id=m.id where id=u; return '{}';
  end if;
  if op='media_upload_info' then
    if m.owner<>u or (m.state not in ('uploading','failed','ready') and not(m.state='processing' and m.locked_until<=now())) then raise exception 'UNAVAILABLE'; end if;
    return jsonb_build_object('id',m.id,'owner',m.owner,'state',m.state,'kind',m.kind,'mime',m.mime,'bytes',m.declared_bytes);
  elsif op='discard_media' then
    if m.owner<>u or exists(select 1 from private.profiles where avatar_id=m.id) or exists(select 1 from private.stories where asset_id=m.id and state='live' and expires_at>now()) then raise exception 'UNAVAILABLE'; end if;
    update private.stories set state='deleted' where asset_id=m.id and state='draft';
    update private.media_assets set state='deleted' where id=m.id;
    return '{}';
  end if;
  if m.state<>'ready' or not (
    exists(select 1 from private.stories where asset_id=m.id and private.story_allowed(u,id))
    or (m.purpose='avatar' and exists(select 1 from private.profiles where avatar_id=m.id and (id=u or private.related(u,id))))
    or (m.owner=u and not exists(select 1 from private.stories where asset_id=m.id and state<>'draft'))
  ) then raise exception 'UNAVAILABLE'; end if;
  variant:=coalesce(a->>'variant','main');
  if variant not in ('main','thumb') then raise exception 'INVALID_INPUT'; end if;
  return jsonb_build_object('id',m.id,'object_key',case when variant='thumb' then m.thumb_key else m.object_key end,
    'mime',case when variant='thumb' or m.kind='photo' then 'image/jpeg' else 'video/mp4' end,'bytes',m.output_bytes);
end $$;

do $$ begin create role nearby_worker nologin noinherit; exception when duplicate_object then null; end $$;
alter role nearby_worker nologin noinherit nobypassrls;
grant nearby_worker to postgres;
grant create on schema private to nearby_worker;
grant usage on schema private,public,auth to nearby_worker;
grant select,update,delete on private.media_assets to nearby_worker;
grant select,update on private.stories to nearby_worker;
grant select on private.accounts,private.profiles to nearby_worker;
create policy worker_media on private.media_assets to nearby_worker using(true) with check(true);
create policy worker_stories on private.stories to nearby_worker using(true) with check(true);
create policy worker_accounts on private.accounts to nearby_worker using(true) with check(true);
create policy worker_profiles on private.profiles to nearby_worker using(true) with check(true);
grant execute on function private.active(uuid) to nearby_worker;
create function private.worker_ops(op text,a jsonb) returns jsonb language plpgsql set search_path='' as $$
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
    for m in select assets.* from private.media_assets assets where assets.state='deleted' or assets.created_at<=now()-interval '24 hours'
      or exists(select 1 from private.accounts where id=assets.owner and status='deleting') order by assets.created_at limit 50 for update skip locked loop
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
create function private.worker_dispatch(operation text,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r jsonb;
begin
  r:=private.worker_ops(operation,payload);
  if r is null then raise exception 'INVALID_INPUT'; end if;
  return r;
exception when raise_exception then return jsonb_build_object('error','UNAVAILABLE');
end $$;
alter function private.worker_dispatch(text,jsonb) owner to nearby_worker;
revoke create on schema private from nearby_worker;
revoke all on function private.worker_dispatch(text,jsonb) from public,anon,authenticated;
grant execute on function private.worker_dispatch(text,jsonb) to service_role;
grant usage on schema private to service_role;
grant execute on function private.worker_ops(text,jsonb) to nearby_worker;
create function public.nearby_worker(operation text,payload jsonb default '{}') returns jsonb language sql security invoker set search_path='' as $$ select private.worker_dispatch(operation,payload) $$;
revoke all on function public.nearby_worker(text,jsonb) from public,anon,authenticated;
grant execute on function public.nearby_worker(text,jsonb) to service_role;
grant execute on function private.media_ops(text,jsonb) to nearby_api;

create or replace function private.dispatch(operation text,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r jsonb; wait_text text;
begin
  if payload is null or jsonb_typeof(payload)<>'object' or octet_length(payload::text)>65536 then raise exception 'INVALID_INPUT'; end if;
  r:=coalesce(private.account_ops(operation,payload),private.media_ops(operation,payload),private.story_ops(operation,payload),private.relationship_ops(operation,payload),private.discovery_ops(operation,payload));
  if r is null then raise exception 'INVALID_INPUT'; end if;
  return r;
exception when raise_exception then
  get stacked diagnostics wait_text=pg_exception_detail;
  return jsonb_build_object('error',case when sqlerrm in ('AUTH_REQUIRED','ACCOUNT_UNAVAILABLE','ONBOARDING_REQUIRED','INVALID_INPUT','UNAVAILABLE','RATE_LIMITED','PRESENCE_EXPIRED','COOLDOWN','MEDIA_NOT_READY','RECENT_AUTH_REQUIRED') then sqlerrm else 'TEMPORARY_FAILURE' end,
    'retry_after',case when wait_text ~ '^[0-9]+$' then wait_text::integer else 60 end);
when invalid_text_representation or invalid_datetime_format or datetime_field_overflow or check_violation or not_null_violation or numeric_value_out_of_range or invalid_parameter_value or unique_violation then return jsonb_build_object('error','INVALID_INPUT');
end $$;
