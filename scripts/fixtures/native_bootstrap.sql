-- Test harness ONLY for an empty disposable native PostgreSQL instance.
-- This models the Supabase-owned SQL interfaces; it does not emulate HTTP Auth,
-- JWT signature validation, Storage transport or Realtime subscriptions.
do $$ begin create role anon nologin; exception when duplicate_object then null; end $$;
do $$ begin create role authenticated nologin; exception when duplicate_object then null; end $$;
do $$ begin create role service_role nologin bypassrls; exception when duplicate_object then null; end $$;
create schema auth;
create schema storage;
create schema realtime;
create function realtime.topic() returns text language sql stable as $$ select current_setting('realtime.topic',true) $$;
create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz,raw_user_meta_data jsonb default '{}');
create table auth.sessions(id uuid primary key,user_id uuid references auth.users(id) on delete cascade,created_at timestamptz default now(),not_after timestamptz);
create function auth.jwt() returns jsonb language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb $$;
create function auth.uid() returns uuid language sql stable as $$ select (auth.jwt()->>'sub')::uuid $$;
grant usage on schema auth to anon,authenticated;
grant execute on all functions in schema auth to anon,authenticated;
create table realtime.messages(id bigint generated always as identity,topic text,extension text,payload jsonb);
alter table realtime.messages enable row level security;
grant usage on schema realtime to authenticated;
grant select on realtime.messages to authenticated;
create function realtime.send(payload jsonb,event text,topic text,private boolean default true) returns void language sql security definer set search_path='' as $$
  insert into realtime.messages(topic,extension,payload) values(topic,'broadcast',payload||jsonb_build_object('id',gen_random_uuid()))
$$;
create table storage.buckets(id text primary key,name text,"public" boolean default false,file_size_limit bigint,allowed_mime_types text[]);
create table storage.objects(id uuid primary key default gen_random_uuid(),bucket_id text references storage.buckets(id),name text,owner_id text,metadata jsonb);
alter table storage.objects enable row level security;
grant usage on schema storage to anon,authenticated;
grant select,insert,update,delete on storage.objects to authenticated;
