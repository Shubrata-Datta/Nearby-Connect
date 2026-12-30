create schema if not exists private;
create schema if not exists extensions;

do $$ begin create role nearby_api nologin noinherit; exception when duplicate_object then null; end $$;
alter role nearby_api nologin noinherit nobypassrls;
grant nearby_api to postgres;
grant create on schema private to nearby_api;
grant usage on schema private, public, extensions to nearby_api;

revoke all on schema private from public, anon, authenticated;
-- Only the dispatcher is executable by the client; private is never an API schema.
grant usage on schema private to authenticated;
alter default privileges in schema public revoke execute on functions from public;
alter default privileges in schema private revoke execute on functions from public;

create table private.accounts (
  id uuid primary key references auth.users(id) on delete cascade,
  status text not null default 'active' check (status in ('active','suspended','deleting')),
  terms_version text,
  terms_at timestamptz,
  adult_at timestamptz,
  created_at timestamptz not null default now()
);
create table private.profiles (
  id uuid primary key references private.accounts(id) on delete cascade,
  display_name text not null check (char_length(btrim(display_name)) between 1 and 60),
  bio text not null default '' check (char_length(bio) <= 240),
  interests text[] not null default '{}' check (cardinality(interests) <= 10)
  ,avatar_id uuid
);
alter table private.accounts enable row level security;
alter table private.profiles enable row level security;
create policy api_accounts on private.accounts to nearby_api using (true) with check (true);
create policy api_profiles on private.profiles to nearby_api using (true) with check (true);
grant select, insert, update on private.accounts, private.profiles to nearby_api;

create function private.new_account() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into private.accounts(id) values(new.id);
  return new;
end $$;
revoke all on function private.new_account() from public, anon, authenticated;
create trigger nearby_new_account after insert on auth.users for each row execute function private.new_account();
insert into private.accounts(id) select id from auth.users on conflict do nothing;

create function private.actor(onboarded boolean default true) returns uuid
language plpgsql stable security definer set search_path = '' as $$
declare u uuid := auth.uid(); sid uuid;
begin
  if u is null then raise exception 'AUTH_REQUIRED'; end if;
  sid := (auth.jwt()->>'session_id')::uuid;
  if sid is null or not exists(select 1 from auth.sessions s where s.id=sid and s.user_id=u and (s.not_after is null or s.not_after > now())) then
    raise exception 'AUTH_REQUIRED';
  end if;
  if not exists(select 1 from auth.users where id=u and email_confirmed_at is not null)
    or not exists(select 1 from private.accounts where id=u and status='active') then
    raise exception 'ACCOUNT_UNAVAILABLE';
  end if;
  if onboarded and not exists(select 1 from private.accounts a join private.profiles p using(id)
      where a.id=u and a.terms_version='pilot-1' and a.adult_at is not null) then
    raise exception 'ONBOARDING_REQUIRED';
  end if;
  return u;
end $$;

-- Only trusted request claims, without granting service-owned Auth schema access
-- to the application role. The actor above checks the actual live session.
create function private.session_id() returns uuid language sql stable set search_path='' as $$
  select (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'session_id')::uuid
$$;

create function private.only_keys(a jsonb, allowed text[]) returns void language plpgsql immutable set search_path = '' as $$
begin
  if jsonb_typeof(a) <> 'object' or exists(select 1 from jsonb_object_keys(a) k where not k=any(allowed)) then
    raise exception 'INVALID_INPUT';
  end if;
end $$;

create function private.account_ops(op text, a jsonb) returns jsonb language plpgsql set search_path = '' as $$
declare u uuid; p private.profiles; tags text[];
begin
  if op not in ('bootstrap','save_profile') then return null; end if;
  u := private.actor(false);
  if op='save_profile' then
    perform private.only_keys(a,array['display_name','bio','interests','terms','adult']);
    if a ? 'terms' and a->>'terms' <> 'pilot-1' then raise exception 'INVALID_INPUT'; end if;
    if not exists(select 1 from private.accounts where id=u and terms_at is not null and adult_at is not null) then
      if a->>'terms' is distinct from 'pilot-1' or a->>'adult' is distinct from 'true' then raise exception 'INVALID_INPUT'; end if;
      update private.accounts set terms_version='pilot-1',terms_at=now(),adult_at=now() where id=u;
    end if;
    select coalesce(array_agg(btrim(v)), '{}') into tags from jsonb_array_elements_text(coalesce(a->'interests','[]')) v;
    if exists(select 1 from unnest(tags) v where char_length(v) not between 1 and 40) then raise exception 'INVALID_INPUT'; end if;
    insert into private.profiles(id,display_name,bio,interests)
      values(u,btrim(a->>'display_name'),coalesce(a->>'bio',''),tags)
      on conflict(id) do update set display_name=excluded.display_name,bio=excluded.bio,interests=excluded.interests;
  else perform private.only_keys(a,'{}'); end if;
  select * into p from private.profiles where id=u;
  return jsonb_build_object('id',u,'display_name',p.display_name,'bio',p.bio,'interests',coalesce(p.interests,'{}'),'avatar_id',p.avatar_id,
    'onboarded',exists(select 1 from private.accounts where id=u and terms_version='pilot-1' and adult_at is not null and p.id is not null));
end $$;

create function private.dispatch(operation text, payload jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare r jsonb;
begin
  if payload is null or jsonb_typeof(payload) <> 'object' or octet_length(payload::text)>65536 then raise exception 'INVALID_INPUT'; end if;
  r := private.account_ops(operation,payload);
  if r is null then raise exception 'INVALID_INPUT'; end if;
  return r;
exception
  when raise_exception then
    return jsonb_build_object('error',case when sqlerrm in ('AUTH_REQUIRED','ACCOUNT_UNAVAILABLE','ONBOARDING_REQUIRED','INVALID_INPUT','UNAVAILABLE','RATE_LIMITED','PRESENCE_EXPIRED','COOLDOWN','MEDIA_NOT_READY','RECENT_AUTH_REQUIRED') then sqlerrm else 'TEMPORARY_FAILURE' end,'retry_after',60);
  when invalid_text_representation or check_violation or not_null_violation or numeric_value_out_of_range or invalid_parameter_value then
    return jsonb_build_object('error','INVALID_INPUT');
end $$;

grant execute on all functions in schema private to nearby_api;
alter function private.dispatch(text,jsonb) owner to nearby_api;
revoke create on schema private from nearby_api;
revoke all on function private.dispatch(text,jsonb) from public,anon,authenticated;
grant execute on function private.dispatch(text,jsonb) to authenticated;

create function public.nearby(operation text, payload jsonb default '{}') returns jsonb
language sql security invoker set search_path = '' as $$ select private.dispatch(operation,payload) $$;
revoke all on function public.nearby(text,jsonb) from public, anon;
grant execute on function public.nearby(text,jsonb) to authenticated;
