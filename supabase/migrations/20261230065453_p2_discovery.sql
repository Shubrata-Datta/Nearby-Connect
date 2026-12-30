create extension if not exists postgis with schema extensions;
create table private.visibility (
  user_id uuid primary key references private.accounts(id) on delete cascade,
  id uuid not null unique,
  auth_session_id uuid not null,
  until_at timestamptz not null,
  cancelled boolean not null default false,
  foreground boolean not null default false,
  sequence bigint not null default 0 check(sequence>=0)
);
create table private.visibility_intents (
  user_id uuid not null references private.accounts(id) on delete cascade,
  id uuid not null,
  until_at timestamptz not null,
  primary key(user_id,id)
);
create table private.current_locations (
  user_id uuid primary key references private.accounts(id) on delete cascade,
  session_id uuid not null,
  point extensions.geography(Point,4326) not null,
  accuracy double precision not null check(accuracy between 0 and 100),
  fix_at timestamptz not null,
  received_at timestamptz not null default now()
);
create index current_locations_point_gist on private.current_locations using gist(point);
create table private.blocks (
  blocker uuid not null references private.accounts(id) on delete cascade,
  target uuid not null references private.accounts(id) on delete cascade,
  primary key(blocker,target), check(blocker<>target)
);
create index blocks_target on private.blocks(target,blocker);
create table private.limits (
  user_id uuid not null references private.accounts(id) on delete cascade,
  kind text not null,
  bucket timestamptz not null,
  used integer not null,
  primary key(user_id,kind,bucket)
);
create table private.cursors (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references private.accounts(id) on delete cascade,
  kind text not null,
  last_id uuid not null,
  expires_at timestamptz not null default now()+interval '5 minutes'
);
do $$ declare t text; begin
  foreach t in array array['visibility','visibility_intents','current_locations','blocks','limits','cursors'] loop
    execute format('alter table private.%I enable row level security',t);
    execute format('create policy api_access on private.%I to nearby_api using (true) with check (true)',t);
    execute format('grant select,insert,update,delete on private.%I to nearby_api',t);
  end loop;
end $$;

create function private.consume(u uuid, k text, maximum integer, seconds integer) returns void language plpgsql set search_path='' as $$
declare n integer; b timestamptz := date_bin(make_interval(secs=>seconds),now(),'2000-01-01'::timestamptz);
begin
  insert into private.limits values(u,k,b,1) on conflict(user_id,kind,bucket) do update set used=private.limits.used+1 returning used into n;
  if n>maximum then raise exception 'RATE_LIMITED' using detail=ceil(extract(epoch from b+make_interval(secs=>seconds)-now()))::text; end if;
end $$;
create function private.blocked(a uuid,b uuid) returns boolean language sql stable set search_path='' as $$
  select exists(select 1 from private.blocks where (blocker=a and target=b) or (blocker=b and target=a))
$$;
create function private.active(u uuid) returns boolean language sql stable set search_path='' as $$
  select exists(select 1 from private.accounts a join private.profiles p on p.id=a.id
    where a.id=u and a.status='active' and a.terms_version='pilot-1' and a.adult_at is not null)
$$;
create function private.visible(u uuid) returns boolean language sql stable set search_path='' as $$
  select private.active(u) and exists(select 1 from private.visibility v join private.current_locations l
    on l.user_id=v.user_id and l.session_id=v.id join auth.sessions s on s.id=v.auth_session_id and s.user_id=u
    where v.user_id=u and not v.cancelled and v.foreground and now()<v.until_at
    and (s.not_after is null or now()<s.not_after) and l.received_at<=now() and l.received_at>now()-interval '90 seconds')
$$;
create function private.nearby_pair(a uuid,b uuid) returns boolean language sql stable set search_path='' as $$
  select a<>b and private.visible(a) and private.visible(b) and not private.blocked(a,b)
    and exists(select 1 from private.current_locations x join private.current_locations y on y.user_id=b
      where x.user_id=a and extensions.st_dwithin(x.point,y.point,500))
$$;
create function private.card(u uuid) returns jsonb language sql stable set search_path='' as $$
  select jsonb_build_object('id',id,'display_name',display_name,'bio',bio,'interests',interests,'avatar_id',avatar_id) from private.profiles where id=u
$$;
create function private.cursor_after(u uuid,k text,a jsonb) returns uuid language plpgsql stable set search_path='' as $$
declare last uuid;
begin
  if a->>'cursor' is null then return '00000000-0000-0000-0000-000000000000'; end if;
  select last_id into last from private.cursors where id=(a->>'cursor')::uuid and user_id=u and kind=k and now()<expires_at;
  if last is null then raise exception 'INVALID_INPUT'; end if;
  return last;
end $$;
create function private.page(u uuid,k text,items jsonb,last uuid) returns jsonb language plpgsql set search_path='' as $$
declare c uuid;
begin
  if jsonb_array_length(items)=20 then
    insert into private.cursors(user_id,kind,last_id) values(u,k,last) returning id into c;
  end if;
  return jsonb_build_object('items',items,'next_cursor',c);
end $$;
create function private.discovery_ops(op text,a jsonb) returns jsonb language plpgsql set search_path='' as $$
declare u uuid; v private.visibility; sid uuid; seq bigint; last uuid; items jsonb; n integer;
  lat double precision; lon double precision; acc double precision; ft timestamptz;
begin
  if op not in ('visibility_state','start_visibility','update_presence','pause_presence','end_visibility','list_nearby','get_profile_card') then return null; end if;
  u:=private.actor();
  if op in ('visibility_state','start_visibility','update_presence','pause_presence','end_visibility') then
    perform 1 from private.accounts where id=u for update;
    select * into v from private.visibility where user_id=u;
    if op='visibility_state' then
      perform private.only_keys(a,'{}');
      if v.id is null or v.cancelled or v.until_at<=now() or v.auth_session_id<>(auth.jwt()->>'session_id')::uuid then return '{}'; end if;
    elsif op='start_visibility' then
      perform private.only_keys(a,array['minutes','request_id']);
      n:=(a->>'minutes')::integer; sid:=(a->>'request_id')::uuid;
      if n is null or n not in (15,30,60) or sid is null then raise exception 'INVALID_INPUT'; end if;
      if exists(select 1 from private.visibility_intents where user_id=u and id=sid) then
        if v.id is distinct from sid or v.cancelled or v.until_at<=now() then return '{}'; end if;
      else
        perform private.consume(u,'visibility',10,3600);
        delete from private.current_locations where user_id=u;
        insert into private.visibility(user_id,id,auth_session_id,until_at) values(u,sid,(auth.jwt()->>'session_id')::uuid,now()+make_interval(mins=>n))
          on conflict(user_id) do update set id=excluded.id,auth_session_id=excluded.auth_session_id,until_at=excluded.until_at,cancelled=false,foreground=false,sequence=0 returning * into v;
        insert into private.visibility_intents values(u,sid,v.until_at);
      end if;
    else
      perform private.only_keys(a,case when op='update_presence' then array['session_id','sequence','latitude','longitude','accuracy','fix_at'] else array['session_id','sequence'] end);
      seq:=(a->>'sequence')::bigint;
      if v.id is null or v.id is distinct from (a->>'session_id')::uuid or v.auth_session_id<>(auth.jwt()->>'session_id')::uuid then raise exception 'PRESENCE_EXPIRED'; end if;
      if seq is null or seq<=v.sequence then raise exception 'PRESENCE_EXPIRED'; end if;
      if op='end_visibility' then
        update private.visibility set cancelled=true,foreground=false,sequence=seq where user_id=u;
        delete from private.current_locations where user_id=u; return '{}';
      elsif op='pause_presence' then
        update private.visibility set foreground=false,sequence=seq where user_id=u;
        delete from private.current_locations where user_id=u; return '{}';
      end if;
      if v.cancelled or v.until_at<=now() then raise exception 'PRESENCE_EXPIRED'; end if;
      lat:=(a->>'latitude')::double precision; lon:=(a->>'longitude')::double precision; acc:=(a->>'accuracy')::double precision; ft:=(a->>'fix_at')::timestamptz;
      if lat is null or lon is null or acc is null or ft is null or not(lat between -90 and 90) or not(lon between -180 and 180)
        or not(acc between 0 and 100) or ft>now() or ft<now()-interval '30 seconds' then raise exception 'INVALID_INPUT'; end if;
      perform private.consume(u,'presence',6,60);
      -- Large jumps in a single freshness interval require a later sample, not a revealing result.
      if exists(select 1 from private.current_locations where user_id=u and received_at>now()-interval '30 seconds'
        and not extensions.st_dwithin(point,extensions.st_setsrid(extensions.st_makepoint(lon,lat),4326)::extensions.geography,2000)) then raise exception 'INVALID_INPUT'; end if;
      insert into private.current_locations values(u,v.id,extensions.st_setsrid(extensions.st_makepoint(lon,lat),4326)::extensions.geography,acc,ft,now())
        on conflict(user_id) do update set session_id=excluded.session_id,point=excluded.point,accuracy=excluded.accuracy,fix_at=excluded.fix_at,received_at=excluded.received_at;
      update private.visibility set foreground=true,sequence=seq where user_id=u returning * into v;
      return jsonb_build_object('received_at',now(),'fresh_until',least(v.until_at,now()+interval '90 seconds'));
    end if;
    return jsonb_build_object('session_id',v.id,'until_at',v.until_at,'sequence',v.sequence,'server_now',now());
  elsif op='list_nearby' then
    perform private.only_keys(a,array['cursor']);
    perform private.consume(u,'nearby',12,60);
    last:=private.cursor_after(u,op,a);
    select coalesce(jsonb_agg(private.card(id)||jsonb_build_object('label','Within about 500 m') order by id),'[]'),max(id::text)::uuid into items,last
      from (select p.id from private.profiles p join private.current_locations l on l.user_id=p.id
        join private.current_locations viewer on viewer.user_id=u
        where p.id>last and extensions.st_dwithin(viewer.point,l.point,500) and private.nearby_pair(u,p.id) order by p.id limit 20) q;
    return private.page(u,op,items,last);
  else
    perform private.only_keys(a,array['target']);
    if not private.nearby_pair(u,(a->>'target')::uuid) then raise exception 'UNAVAILABLE'; end if;
    return private.card((a->>'target')::uuid);
  end if;
end $$;

create function private.cleanup_presence() returns void language sql set search_path='' as $$
  delete from private.current_locations l where l.received_at<=now()-interval '90 seconds'
    or not exists(select 1 from private.visibility v where v.user_id=l.user_id and v.id=l.session_id and not v.cancelled and v.foreground and v.until_at>now());
  delete from private.cursors where expires_at<=now();
  delete from private.limits where bucket<now()-interval '1 day';
$$;
revoke all on function private.cleanup_presence() from public,anon,authenticated;
grant execute on all functions in schema private to nearby_api;

create or replace function private.dispatch(operation text,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r jsonb; wait_text text;
begin
  if payload is null or jsonb_typeof(payload)<>'object' or octet_length(payload::text)>65536 then raise exception 'INVALID_INPUT'; end if;
  r:=coalesce(private.account_ops(operation,payload),private.discovery_ops(operation,payload));
  if r is null then raise exception 'INVALID_INPUT'; end if;
  return r;
exception when raise_exception then
  get stacked diagnostics wait_text=pg_exception_detail;
  return jsonb_build_object('error',case when sqlerrm in ('AUTH_REQUIRED','ACCOUNT_UNAVAILABLE','ONBOARDING_REQUIRED','INVALID_INPUT','UNAVAILABLE','RATE_LIMITED','PRESENCE_EXPIRED','COOLDOWN','MEDIA_NOT_READY','RECENT_AUTH_REQUIRED') then sqlerrm else 'TEMPORARY_FAILURE' end,
    'retry_after',case when wait_text ~ '^[0-9]+$' then wait_text::integer else 60 end);
when invalid_text_representation or invalid_datetime_format or datetime_field_overflow or check_violation or not_null_violation or numeric_value_out_of_range or invalid_parameter_value then return jsonb_build_object('error','INVALID_INPUT');
end $$;
