-- pg_net 0.20 has platform-owned PUBLIC queue grants that postgres cannot revoke.
-- Queue only a short-lived HMAC proof, never the Vault invocation secret itself.
create table private.worker_ticks (
  nonce uuid primary key,
  expires_at timestamptz not null
);
alter table private.worker_ticks enable row level security;
revoke all on private.worker_ticks from public,anon,authenticated,nearby_api;
grant select,insert,delete on private.worker_ticks to nearby_worker;
create policy worker_ticks_only on private.worker_ticks to nearby_worker using(true) with check(true);

create function private.cloud_worker_ops(op text,a jsonb) returns jsonb language plpgsql set search_path='' as $$
declare deadline timestamptz; inserted integer;
begin
  if op<>'claim_cloud_tick' then return null; end if;
  if exists(select 1 from jsonb_object_keys(a) k where k not in ('nonce','expires_at')) then raise exception 'INVALID_INPUT'; end if;
  deadline:=(a->>'expires_at')::timestamptz;
  if deadline is null or deadline<=now() or deadline>now()+interval '4 minutes' then raise exception 'UNAVAILABLE'; end if;
  delete from private.worker_ticks where expires_at<=now();
  insert into private.worker_ticks(nonce,expires_at) values((a->>'nonce')::uuid,deadline) on conflict do nothing;
  get diagnostics inserted=row_count;
  return jsonb_build_object('claimed',inserted=1);
end $$;
grant execute on function private.cloud_worker_ops(text,jsonb) to nearby_worker;

create or replace function private.worker_dispatch(operation text,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r jsonb;
begin
  if jsonb_typeof(payload)<>'object' then raise exception 'INVALID_INPUT'; end if;
  r:=coalesce(private.cloud_worker_ops(operation,payload),private.deletion_worker_ops(operation,payload),private.worker_ops(operation,payload));
  if r is null then raise exception 'INVALID_INPUT'; end if;
  return r;
exception when raise_exception then return jsonb_build_object('error','UNAVAILABLE');
end $$;

create or replace function private.invoke_cloud_worker() returns bigint
language plpgsql security definer set search_path='' as $$
declare origin text; invoke_token text; stamp text; nonce text; signature text; request_id bigint;
begin
  select value into origin from private.runtime_config where name='worker_origin';
  if origin is distinct from 'https://egipltbwzuxlfkbajwlj.supabase.co' then raise exception 'WORKER_NOT_CONFIGURED'; end if;
  select decrypted_secret into invoke_token from vault.decrypted_secrets where name='nearby_worker_invoke' limit 1;
  if invoke_token is null then raise exception 'WORKER_NOT_CONFIGURED'; end if;
  stamp:=floor(extract(epoch from clock_timestamp()))::bigint::text;
  nonce:=gen_random_uuid()::text;
  signature:=encode(extensions.hmac(stamp||'.'||nonce,invoke_token,'sha256'),'hex');
  select net.http_post(url:=origin||'/functions/v1/nearby-worker',
    headers:=jsonb_build_object('Content-Type','application/json','x-nearby-time',stamp,'x-nearby-nonce',nonce,'x-nearby-signature',signature),
    body:='{}'::jsonb,timeout_milliseconds:=110000) into request_id;
  return request_id;
end $$;

revoke execute on all functions in schema private from public,anon,authenticated;
grant execute on function private.dispatch(text,jsonb) to authenticated;
