-- Optional cloud execution is configured separately, after identity verification.
-- Existing local stacks do not gain a remote URL, token or scheduled HTTP job.
create table private.runtime_config (
  name text primary key check(name='worker_origin'),
  value text not null check(value='https://egipltbwzuxlfkbajwlj.supabase.co')
);
alter table private.runtime_config enable row level security;
revoke all on private.runtime_config from public,anon,authenticated,nearby_api,nearby_worker;

do $$ begin
  if exists(select 1 from pg_available_extensions where name='pg_net') then
    create extension if not exists pg_net with schema extensions;
    -- Older hosted pg_net versions grant public access to queued HTTP headers.
    -- The queue contains the limited worker invocation token, never a service key.
    revoke all on schema net from public,anon,authenticated,nearby_api,nearby_worker;
    revoke all on all tables in schema net from public,anon,authenticated,nearby_api,nearby_worker;
    revoke execute on all functions in schema net from public,anon,authenticated,nearby_api,nearby_worker;
  end if;
end $$;

create function private.invoke_cloud_worker() returns bigint
language plpgsql security definer set search_path='' as $$
declare origin text; invoke_token text; request_id bigint;
begin
  select value into origin from private.runtime_config where name='worker_origin';
  if origin is distinct from 'https://egipltbwzuxlfkbajwlj.supabase.co' then raise exception 'WORKER_NOT_CONFIGURED'; end if;
  select decrypted_secret into invoke_token from vault.decrypted_secrets where name='nearby_worker_invoke' limit 1;
  if invoke_token is null then raise exception 'WORKER_NOT_CONFIGURED'; end if;
  select net.http_post(url:=origin||'/functions/v1/nearby-worker',
    headers:=jsonb_build_object('Content-Type','application/json','x-nearby-worker',invoke_token),
    body:='{}'::jsonb,timeout_milliseconds:=110000) into request_id;
  return request_id;
end $$;

-- Platform-created event trigger requires no public RPC execution privileges.
do $$ begin
  if to_regprocedure('public.rls_auto_enable()') is not null then
    revoke execute on function public.rls_auto_enable() from public,anon,authenticated;
  end if;
end $$;

revoke execute on all functions in schema private from public,anon,authenticated;
grant execute on function private.dispatch(text,jsonb) to authenticated;
