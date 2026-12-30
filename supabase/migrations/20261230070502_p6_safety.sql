create table private.staff (
  user_id uuid primary key references private.accounts(id) on delete cascade,
  role text not null check(role in ('moderator','operator'))
);
create table private.reports (
  id uuid primary key default gen_random_uuid(),
  reporter uuid references private.accounts(id) on delete set null,
  target_user uuid references private.accounts(id) on delete set null,
  kind text not null check(kind in ('profile','story','message','request')),
  target_id uuid not null,
  reason text not null check(reason in ('harassment','privacy','threat','spam','other')),
  comment text not null default '' check(char_length(comment)<=500),
  content text,
  state text not null default 'open' check(state in ('open','reviewing','resolved')),
  created_at timestamptz not null default now()
);
create index reports_queue on private.reports(state,id);
create table private.moderation_actions (
  id uuid primary key default gen_random_uuid(),
  staff_id uuid references private.accounts(id) on delete set null,
  report_id uuid references private.reports(id) on delete set null,
  action text not null check(action in ('review','resolve','remove','suspend')),
  created_at timestamptz not null default now()
);
create table private.deletion_jobs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid unique,
  state text not null default 'pending' check(state in ('pending','complete')),
  created_at timestamptz not null default now(),
  completed_at timestamptz
);
do $$ declare t text; begin
  foreach t in array array['staff','reports','moderation_actions','deletion_jobs'] loop
    execute format('alter table private.%I enable row level security',t);
    execute format('create policy api_access on private.%I to nearby_api using(true) with check(true)',t);
  end loop;
end $$;
grant select on private.staff to nearby_api;
grant select,insert,update,delete on private.reports,private.moderation_actions,private.deletion_jobs to nearby_api;
grant select,update on private.deletion_jobs to nearby_worker;
grant delete on private.reports to nearby_worker;
create policy worker_jobs on private.deletion_jobs to nearby_worker using(true) with check(true);
create policy worker_reports on private.reports to nearby_worker using(true) with check(true);

create function private.is_staff(u uuid) returns boolean language sql stable set search_path='' as $$
  select private.active(u) and exists(select 1 from private.staff where user_id=u)
$$;
create function private.recent_session() returns boolean language sql stable security definer set search_path='' as $$
  select exists(select 1 from auth.sessions where id=private.session_id() and user_id=auth.uid() and created_at>now()-interval '5 minutes')
$$;
create function private.revoke_sessions(target uuid) returns void language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or (target is distinct from auth.uid() and not private.is_staff(auth.uid())) then raise exception 'UNAVAILABLE'; end if;
  delete from auth.sessions where user_id=target;
end $$;
create function private.auth_user_exists(target uuid) returns boolean language sql stable security definer set search_path='' as $$
  select exists(select 1 from auth.users where id=target)
$$;
revoke all on function private.recent_session(),private.revoke_sessions(uuid),private.auth_user_exists(uuid) from public,anon,authenticated;
grant execute on function private.recent_session(),private.revoke_sessions(uuid) to nearby_api;
grant execute on function private.auth_user_exists(uuid) to nearby_worker;
create function private.invalidate_account(u uuid) returns void language plpgsql set search_path='' as $$
declare other uuid;
begin
  update private.visibility set cancelled=true,foreground=false,sequence=sequence+1 where user_id=u;
  delete from private.current_locations where user_id=u;
  perform private.notify_user(u);
  for other in select case when lo=u then hi else lo end from private.conversations where u in (lo,hi)
    union select case when lo=u then hi else lo end from private.friendships where u in (lo,hi) loop
    perform private.notify_user(other);
  end loop;
end $$;
create function private.safety_ops(op text,a jsonb) returns jsonb language plpgsql set search_path='' as $$
declare u uuid; target uuid; content_text text; r private.reports; rid uuid; items jsonb; last uuid;
  kind text; action text; c private.conversations; s private.stories; m private.media_assets;
begin
  if op not in ('report_item','moderator_status','list_reports','moderate_report','request_account_deletion','read_media') then return null; end if;
  if op='read_media' then
    u:=private.actor();
    if not private.is_staff(u) then return null; end if;
    perform private.only_keys(a,array['asset_id','variant']);
    select * into m from private.media_assets where id=(a->>'asset_id')::uuid and state='ready';
    if m.id is null or not exists(select 1 from private.reports rp join private.stories st on st.id=rp.target_id
      where rp.kind='story' and rp.state in ('open','reviewing') and st.asset_id=m.id) then return null; end if;
    if coalesce(a->>'variant','main') not in ('main','thumb') then raise exception 'INVALID_INPUT'; end if;
    return jsonb_build_object('id',m.id,'object_key',case when a->>'variant'='thumb' then m.thumb_key else m.object_key end,
      'mime',case when a->>'variant'='thumb' or m.kind='photo' then 'image/jpeg' else 'video/mp4' end,'bytes',m.output_bytes);
  end if;
  u:=private.actor(op<>'request_account_deletion');
  if op='moderator_status' then perform private.only_keys(a,'{}'); return jsonb_build_object('moderator',private.is_staff(u)); end if;
  if op='request_account_deletion' then
    perform private.only_keys(a,array['confirm']);
    if a->>'confirm' is distinct from 'DELETE' then raise exception 'INVALID_INPUT'; end if;
    if not private.recent_session() then raise exception 'RECENT_AUTH_REQUIRED'; end if;
    perform 1 from private.accounts where id=u for update;
    update private.accounts set status='deleting' where id=u;
    perform private.invalidate_account(u);
    update private.conversations set open=false where u in (lo,hi);
    update private.friendships set active=false where u in (lo,hi);
    update private.chat_requests set state='blocked' where u in (sender,recipient) and state in ('pending','accepted');
    update private.friend_requests set state='blocked' where u in (sender,recipient) and state in ('pending','accepted');
    update private.stories set state='deleted' where author=u;
    update private.media_assets set state='deleted' where owner=u;
    delete from private.reports where reporter=u;
    update private.reports set content=null,comment='' where target_user=u;
    insert into private.deletion_jobs(user_id) values(u) on conflict(user_id) do update set user_id=excluded.user_id returning id into rid;
    perform private.revoke_sessions(u);
    return jsonb_build_object('receipt',rid);
  elsif op='report_item' then
    perform private.only_keys(a,array['kind','target_id','reason','comment']); kind:=a->>'kind';rid:=(a->>'target_id')::uuid;
    if kind='profile' then
      target:=rid;
      if not private.related(u,target) and not exists(select 1 from private.blocks where blocker=u and private.blocks.target=rid) then raise exception 'UNAVAILABLE'; end if;
      select display_name into content_text from private.profiles where id=target;
    elsif kind='story' then
      if not private.story_allowed(u,rid) then raise exception 'UNAVAILABLE'; end if;
      select author,body into target,content_text from private.stories where id=rid;
    elsif kind='message' then
      select sender,body,conversation_id into target,content_text,last from private.messages where id=rid;
      if target is null then raise exception 'UNAVAILABLE'; end if;
      c:=private.require_chat(u,last);
    elsif kind='request' then
      select case when sender=u then recipient else sender end into target from private.chat_requests where id=rid and u in (sender,recipient);
      if target is null then raise exception 'UNAVAILABLE'; end if;
    else raise exception 'INVALID_INPUT'; end if;
    perform private.consume(u,'reports',10,3600);
    insert into private.reports(reporter,target_user,kind,target_id,reason,comment,content) values(u,target,kind,rid,a->>'reason',coalesce(a->>'comment',''),content_text) returning id into rid;
    return jsonb_build_object('receipt',rid);
  end if;
  if not private.is_staff(u) then raise exception 'UNAVAILABLE'; end if;
  if op='list_reports' then
    perform private.only_keys(a,array['cursor']);last:=private.cursor_after(u,op,a);
    select coalesce(jsonb_agg(jsonb_build_object('id',id,'kind',rp_kind,'reason',reason,'comment',comment,'content',content,'state',state,'asset_id',asset_id,'media_kind',media_kind) order by id),'[]'),max(id::text)::uuid into items,last
      from (select rp.id,rp.kind rp_kind,rp.reason,rp.comment,rp.content,rp.state,st.asset_id,st.kind media_kind from private.reports rp
        left join private.stories st on rp.kind='story' and st.id=rp.target_id where rp.id>last and rp.state<>'resolved' order by rp.id limit 20) q;
    return private.page(u,op,items,last);
  end if;
  perform private.only_keys(a,array['report_id','action']);action:=a->>'action';
  if action is null or action not in ('review','resolve','remove','suspend') then raise exception 'INVALID_INPUT'; end if;
  select * into r from private.reports where id=(a->>'report_id')::uuid for update;
  if r.id is null then raise exception 'UNAVAILABLE'; end if;
  if action='remove' then
    if r.kind='story' then update private.stories set state='removed' where id=r.target_id; perform private.notify_story_author(r.target_user);
    elsif r.kind='message' then update private.messages set body='Message removed by moderation' where id=r.target_id;
    else raise exception 'INVALID_INPUT'; end if;
  elsif action='suspend' then
    if r.target_user=u or private.is_staff(r.target_user) then raise exception 'UNAVAILABLE'; end if;
    update private.accounts set status='suspended' where id=r.target_user;
    perform private.invalidate_account(r.target_user);
    perform private.revoke_sessions(r.target_user);
  end if;
  update private.reports set state=case when action='review' then 'reviewing' else 'resolved' end where id=r.id;
  insert into private.moderation_actions(staff_id,report_id,action) values(u,r.id,action);
  perform private.notify_user(r.reporter);perform private.notify_user(r.target_user);
  return '{}';
end $$;
grant execute on function private.is_staff(uuid),private.invalidate_account(uuid),private.safety_ops(text,jsonb) to nearby_api;

create function private.deletion_worker_ops(op text,a jsonb) returns jsonb language plpgsql set search_path='' as $$
declare items jsonb; j private.deletion_jobs;
begin
  if op='deletion_candidates' then
    select coalesce(jsonb_agg(jsonb_build_object('id',id,'user_id',user_id)),'[]') into items from (
      select id,user_id from private.deletion_jobs where state='pending' and not exists(select 1 from private.media_assets where owner=user_id) order by created_at limit 20) q;
    return jsonb_build_object('items',items);
  elsif op='finish_deletion' then
    select * into j from private.deletion_jobs where id=(a->>'job_id')::uuid for update;
    if j.id is null or j.state='complete' then return '{}'; end if;
    if private.auth_user_exists(j.user_id) then raise exception 'UNAVAILABLE'; end if;
    update private.deletion_jobs set state='complete',completed_at=now(),user_id=null where id=j.id;
    return '{}';
  end if;
  return null;
end $$;
grant execute on function private.deletion_worker_ops(text,jsonb) to nearby_worker;
create or replace function private.worker_dispatch(operation text,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r jsonb;
begin
  if jsonb_typeof(payload)<>'object' then raise exception 'INVALID_INPUT'; end if;
  r:=coalesce(private.deletion_worker_ops(operation,payload),private.worker_ops(operation,payload));
  if r is null then raise exception 'INVALID_INPUT'; end if;
  return r;
exception when raise_exception then return jsonb_build_object('error','UNAVAILABLE');
end $$;

create or replace function private.dispatch(operation text,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r jsonb; wait_text text;
begin
  if payload is null or jsonb_typeof(payload)<>'object' or octet_length(payload::text)>65536 then raise exception 'INVALID_INPUT'; end if;
  r:=coalesce(private.account_ops(operation,payload),private.safety_ops(operation,payload),private.media_ops(operation,payload),private.story_ops(operation,payload),private.relationship_ops(operation,payload),private.discovery_ops(operation,payload));
  if r is null then raise exception 'INVALID_INPUT'; end if;
  return r;
exception when raise_exception then
  get stacked diagnostics wait_text=pg_exception_detail;
  return jsonb_build_object('error',case when sqlerrm in ('AUTH_REQUIRED','ACCOUNT_UNAVAILABLE','ONBOARDING_REQUIRED','INVALID_INPUT','UNAVAILABLE','RATE_LIMITED','PRESENCE_EXPIRED','COOLDOWN','MEDIA_NOT_READY','RECENT_AUTH_REQUIRED') then sqlerrm else 'TEMPORARY_FAILURE' end,
    'retry_after',case when wait_text ~ '^[0-9]+$' then wait_text::integer else 60 end);
when invalid_text_representation or invalid_datetime_format or datetime_field_overflow or check_violation or not_null_violation or numeric_value_out_of_range or invalid_parameter_value or unique_violation or foreign_key_violation then return jsonb_build_object('error','INVALID_INPUT');
end $$;

create function private.cleanup_content() returns void language plpgsql set search_path='' as $$
begin
  perform private.cleanup_presence();
  update private.stories set body=null where body is not null and (expires_at<=now() or state in ('deleted','removed'));
end $$;
revoke all on function private.cleanup_content() from public,anon,authenticated;
-- Runtime cleanup is optional in the native SQL harness; Supabase ships pg_cron.
do $$ begin
  if exists(select 1 from pg_available_extensions where name='pg_cron') then
    create extension if not exists pg_cron;
    perform cron.schedule('nearby-presence-cleanup','* * * * *','select private.cleanup_content()');
  end if;
end $$;
