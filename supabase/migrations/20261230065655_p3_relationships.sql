create table private.chat_requests (
  id uuid primary key default gen_random_uuid(),
  sender uuid not null references private.accounts(id) on delete cascade,
  recipient uuid not null references private.accounts(id) on delete cascade,
  lo uuid generated always as (least(sender,recipient)) stored,
  hi uuid generated always as (greatest(sender,recipient)) stored,
  state text not null default 'pending' check(state in ('pending','accepted','declined','cancelled','expired','blocked')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now()+interval '24 hours',
  cooldown_until timestamptz,
  story_id uuid,
  check(sender<>recipient)
);
create unique index chat_requests_pending_pair on private.chat_requests(lo,hi) where state='pending';
create index chat_requests_inbox on private.chat_requests(recipient,created_at desc);
create index chat_requests_sender on private.chat_requests(sender,created_at desc);
create table private.conversations (
  id uuid primary key default gen_random_uuid(),
  lo uuid not null references private.accounts(id) on delete cascade,
  hi uuid not null references private.accounts(id) on delete cascade,
  open boolean not null default true,
  request_id uuid not null references private.chat_requests(id) on delete cascade,
  created_at timestamptz not null default now(),check(lo<hi)
);
create unique index conversations_open_pair on private.conversations(lo,hi) where open;
create index conversations_hi on private.conversations(hi,id);
create index conversations_lo on private.conversations(lo,id);
create table private.messages (
  id uuid primary key default gen_random_uuid(),
  ordinal bigint generated always as identity unique,
  conversation_id uuid not null references private.conversations(id) on delete cascade,
  sender uuid not null references private.accounts(id) on delete cascade,
  client_id uuid not null,
  body text not null check(char_length(btrim(body)) between 1 and 2000),
  story_id uuid,
  created_at timestamptz not null default now(),
  unique(conversation_id,sender,client_id)
);
create index messages_page on private.messages(conversation_id,ordinal);
create table private.friend_requests (
  id uuid primary key default gen_random_uuid(),
  sender uuid not null references private.accounts(id) on delete cascade,
  recipient uuid not null references private.accounts(id) on delete cascade,
  lo uuid generated always as (least(sender,recipient)) stored,
  hi uuid generated always as (greatest(sender,recipient)) stored,
  state text not null default 'pending' check(state in ('pending','accepted','declined','cancelled','blocked')),
  created_at timestamptz not null default now(),check(sender<>recipient)
);
create unique index friend_requests_pending_pair on private.friend_requests(lo,hi) where state='pending';
create index friend_requests_recipient on private.friend_requests(recipient,id);
create table private.friendships (
  lo uuid not null references private.accounts(id) on delete cascade,
  hi uuid not null references private.accounts(id) on delete cascade,
  active boolean not null default true,
  primary key(lo,hi),check(lo<hi)
);
do $$ declare t text; begin
  foreach t in array array['chat_requests','conversations','messages','friend_requests','friendships'] loop
    execute format('alter table private.%I enable row level security',t);
    execute format('create policy api_access on private.%I to nearby_api using (true) with check (true)',t);
    execute format('grant select,insert,update,delete on private.%I to nearby_api',t);
  end loop;
end $$;
grant usage,select on sequence private.messages_ordinal_seq to nearby_api;
-- P4 installs the audience-aware implementation once Stories exist.
create function private.check_story_reference(u uuid,t uuid,sid uuid) returns void language plpgsql set search_path='' as $$
begin if sid is not null then raise exception 'UNAVAILABLE'; end if; end $$;
create function private.story_reference(u uuid,sid uuid) returns jsonb language sql stable set search_path='' as $$ select null::jsonb $$;
create function private.lock_pair(a uuid,b uuid) returns void language plpgsql set search_path='' as $$
begin
  if a is null or b is null or a=b then raise exception 'UNAVAILABLE'; end if;
  perform pg_advisory_xact_lock(hashtextextended(least(a,b)::text||greatest(a,b)::text,0));
  -- Serialize account disable/deletion against a send or consent transition.
  perform 1 from private.accounts where id in (a,b) order by id for share;
end $$;
create function private.friends(a uuid,b uuid) returns boolean language sql stable set search_path='' as $$
  select a<>b and private.active(a) and private.active(b) and not private.blocked(a,b)
    and exists(select 1 from private.friendships where lo=least(a,b) and hi=greatest(a,b) and active)
$$;
create function private.chat_for(a uuid,b uuid) returns uuid language sql stable set search_path='' as $$
  select id from private.conversations where lo=least(a,b) and hi=greatest(a,b) and open
    and private.active(a) and private.active(b) and not private.blocked(a,b)
$$;
create function private.require_chat(u uuid,cid uuid) returns private.conversations language plpgsql set search_path='' as $$
declare c private.conversations;
begin
  select * into c from private.conversations where id=cid and u in (lo,hi);
  if c.id is null then raise exception 'UNAVAILABLE'; end if;
  perform private.lock_pair(c.lo,c.hi);
  select * into c from private.conversations where id=cid;
  if not c.open or not private.active(c.lo) or not private.active(c.hi) or private.blocked(c.lo,c.hi) then raise exception 'UNAVAILABLE'; end if;
  return c;
end $$;
create function private.notify_user(u uuid) returns void language plpgsql security definer set search_path='' as $$
begin
  if u is null then return; end if;
  perform realtime.send('{}'::jsonb,'invalidate','inbox:'||u::text,true);
end $$;
create function private.related(a uuid,b uuid) returns boolean language sql stable set search_path='' as $$
  select private.active(a) and private.active(b) and not private.blocked(a,b) and (
    private.nearby_pair(a,b) or private.friends(a,b) or private.chat_for(a,b) is not null or
    exists(select 1 from private.chat_requests where lo=least(a,b) and hi=greatest(a,b) and state='pending' and expires_at>now()))
$$;
create function private.relationship_card(a uuid,b uuid) returns jsonb language sql stable set search_path='' as $$
  select private.card(b)||jsonb_build_object('conversation_id',private.chat_for(a,b),'friendship',private.friends(a,b),
    'chat_request',(select jsonb_build_object('id',id,'sender',sender,'recipient',recipient) from private.chat_requests where lo=least(a,b) and hi=greatest(a,b) and state='pending' and expires_at>now()),
    'friend_request',(select jsonb_build_object('id',id,'sender',sender,'recipient',recipient) from private.friend_requests where lo=least(a,b) and hi=greatest(a,b) and state='pending'))
$$;
create function private.relationship_ops(op text,a jsonb) returns jsonb language plpgsql set search_path='' as $$
declare u uuid; t uuid; rid uuid; cid uuid; c private.conversations; r private.chat_requests; f private.friend_requests; m private.messages;
  action text; items jsonb; last uuid; item jsonb;
begin
  if op not in ('authorize_inbox','get_profile_card','request_chat','respond_chat','list_inbox','list_messages','send_message','request_friend','respond_friend','unfriend','list_friends','block_user','unblock_user','list_blocks') then return null; end if;
  u:=private.actor();
  if op='authorize_inbox' then perform private.only_keys(a,'{}'); return '{"allowed":true}'; end if;
  if op='get_profile_card' then
    perform private.only_keys(a,array['target']); t:=(a->>'target')::uuid;
    if not private.related(u,t) then raise exception 'UNAVAILABLE'; end if;
    return private.relationship_card(u,t);
  elsif op='list_inbox' then
    perform private.only_keys(a,array['kind','cursor']); last:=private.cursor_after(u,op||coalesce(a->>'kind','chats'),a);
    if a->>'kind'='requests' then
      select coalesce(jsonb_agg(jsonb_build_object('id',id,'sender',sender,'recipient',recipient,'profile',private.card(case when sender=u then recipient else sender end),'expires_at',expires_at,'story',private.story_reference(u,story_id)) order by id),'[]'),max(id::text)::uuid into items,last
        from (select * from private.chat_requests where u in (sender,recipient) and id>last and state='pending' and expires_at>now()
          and private.active(sender) and private.active(recipient) and not private.blocked(sender,recipient) order by id limit 20) q;
    elsif coalesce(a->>'kind','chats')='chats' then
      select coalesce(jsonb_agg(jsonb_build_object('id',id,'profile',private.card(case when lo=u then hi else lo end)) order by id),'[]'),max(id::text)::uuid into items,last
        from (select * from private.conversations where u in (lo,hi) and id>last and open
          and private.active(lo) and private.active(hi) and not private.blocked(lo,hi) order by id limit 20) q;
    else raise exception 'INVALID_INPUT'; end if;
    return private.page(u,op||coalesce(a->>'kind','chats'),items,last);
  elsif op='list_messages' then
    perform private.only_keys(a,array['conversation_id','before']);
    c:=private.require_chat(u,(a->>'conversation_id')::uuid);
    select coalesce(jsonb_agg(to_jsonb(q) order by ordinal),'[]') into items from (
      select id,ordinal,sender,client_id,body,created_at,private.story_reference(u,story_id) story from private.messages where conversation_id=c.id
        and (a->>'before' is null or ordinal<(a->>'before')::bigint) order by ordinal desc limit 50) q;
    return jsonb_build_object('items',items,'profile',private.card(case when c.lo=u then c.hi else c.lo end),'before',case when jsonb_array_length(items)=50 then items->0->'ordinal' else null end);
  elsif op='send_message' then
    perform private.only_keys(a,array['conversation_id','client_id','body','story_id']);
    c:=private.require_chat(u,(a->>'conversation_id')::uuid);
    select * into m from private.messages where conversation_id=c.id and sender=u and client_id=(a->>'client_id')::uuid;
    if m.id is null then
      perform private.check_story_reference(u,case when c.lo=u then c.hi else c.lo end,(a->>'story_id')::uuid);
      perform private.consume(u,'messages',30,60);
      insert into private.messages(conversation_id,sender,client_id,body,story_id) values(c.id,u,(a->>'client_id')::uuid,a->>'body',(a->>'story_id')::uuid) returning * into m;
      perform private.notify_user(c.lo); perform private.notify_user(c.hi);
    end if;
    return jsonb_build_object('id',m.id,'ordinal',m.ordinal,'sender',m.sender,'client_id',m.client_id,'body',m.body,'created_at',m.created_at);
  elsif op='list_friends' then
    perform private.only_keys(a,array['kind','cursor']); last:=private.cursor_after(u,op||coalesce(a->>'kind','friends'),a);
    if a->>'kind'='requests' then
      select coalesce(jsonb_agg(jsonb_build_object('id',id,'sender',sender,'recipient',recipient,'profile',private.card(case when sender=u then recipient else sender end)) order by id),'[]'),max(id::text)::uuid into items,last
        from (select * from private.friend_requests where u in (sender,recipient) and id>last and state='pending' and private.active(sender) and private.active(recipient) and not private.blocked(sender,recipient) order by id limit 20) q;
    elsif coalesce(a->>'kind','friends')='friends' then
      select coalesce(jsonb_agg(private.card(id) order by id),'[]'),max(id::text)::uuid into items,last from (
        select case when lo=u then hi else lo end id from private.friendships where u in (lo,hi) and active
          and private.friends(lo,hi) and case when lo=u then hi else lo end>last order by id limit 20) q;
    else raise exception 'INVALID_INPUT'; end if;
    return private.page(u,op||coalesce(a->>'kind','friends'),items,last);
  elsif op='list_blocks' then
    perform private.only_keys(a,array['cursor']); last:=private.cursor_after(u,op,a);
    select coalesce(jsonb_agg(jsonb_build_object('id',id,'display_name',(private.card(id)->>'display_name')) order by id),'[]'),max(id::text)::uuid into items,last from (
      select target id from private.blocks where blocker=u and target>last order by target limit 20) q;
    return private.page(u,op,items,last);
  end if;

  if op in ('respond_chat','respond_friend') then
    perform private.only_keys(a,array['request_id','action']); action:=a->>'action'; rid:=(a->>'request_id')::uuid;
    if action is null or action not in ('accept','decline','cancel') then raise exception 'INVALID_INPUT'; end if;
    if op='respond_chat' then
      select * into r from private.chat_requests where id=rid and u in (sender,recipient);
      if r.id is null then raise exception 'UNAVAILABLE'; end if;
      t:=case when r.sender=u then r.recipient else r.sender end;
    else
      select * into f from private.friend_requests where id=rid and u in (sender,recipient);
      if f.id is null then raise exception 'UNAVAILABLE'; end if;
      t:=case when f.sender=u then f.recipient else f.sender end;
    end if;
  else
    perform private.only_keys(a,case when op='request_chat' then array['target','story_id'] else array['target'] end); t:=(a->>'target')::uuid;
  end if;
  perform private.lock_pair(u,t);
  if op='block_user' then
    if not exists(select 1 from private.accounts where id=t) then return '{}'; end if;
    if not private.related(u,t) and not private.blocked(u,t) and not exists(select 1 from private.chat_requests where lo=least(u,t) and hi=greatest(u,t)) then return '{}'; end if;
    insert into private.blocks values(u,t) on conflict do nothing;
    update private.chat_requests set state='blocked',cooldown_until=null where lo=least(u,t) and hi=greatest(u,t) and state in ('pending','accepted');
    update private.friend_requests set state='blocked' where lo=least(u,t) and hi=greatest(u,t) and state in ('pending','accepted');
    update private.friendships set active=false where lo=least(u,t) and hi=greatest(u,t);
    update private.conversations set open=false where lo=least(u,t) and hi=greatest(u,t);
  elsif op='unblock_user' then
    delete from private.blocks where blocker=u and target=t;
  else
    if not private.active(t) or private.blocked(u,t) then raise exception 'UNAVAILABLE'; end if;
    if op='request_chat' then
      if not private.nearby_pair(u,t) then raise exception 'UNAVAILABLE'; end if;
      perform private.check_story_reference(u,t,(a->>'story_id')::uuid);
      cid:=private.chat_for(u,t);
      if cid is not null then return jsonb_build_object('conversation_id',cid); end if;
      update private.chat_requests set state='expired',cooldown_until=expires_at+interval '24 hours' where lo=least(u,t) and hi=greatest(u,t) and state='pending' and expires_at<=now();
      select * into r from private.chat_requests where lo=least(u,t) and hi=greatest(u,t) and state='pending';
      if r.id is null then
        if exists(select 1 from private.chat_requests where lo=least(u,t) and hi=greatest(u,t) and cooldown_until>now()) then raise exception 'COOLDOWN'; end if;
        perform private.consume(u,'chat_requests',5,3600);
        insert into private.chat_requests(sender,recipient,story_id) values(u,t,(a->>'story_id')::uuid) returning * into r;
      end if;
      rid:=r.id;
    elsif op='respond_chat' then
      select * into r from private.chat_requests where id=rid;
      if (action='cancel' and u<>r.sender) or (action<>'cancel' and u<>r.recipient) then raise exception 'UNAVAILABLE'; end if;
      if r.state='accepted' and action='accept' then
        cid:=private.chat_for(u,t); if cid is null then raise exception 'UNAVAILABLE'; end if;
      else
        if r.state<>'pending' or r.expires_at<=now() then raise exception 'UNAVAILABLE'; end if;
        update private.chat_requests set state=case action when 'accept' then 'accepted' when 'decline' then 'declined' else 'cancelled' end,
          cooldown_until=case when action<>'accept' then now()+interval '24 hours' end where id=rid;
        if action='accept' then insert into private.conversations(lo,hi,request_id) values(r.lo,r.hi,rid) returning id into cid; end if;
      end if;
    elsif op='request_friend' then
      if private.chat_for(u,t) is null or private.friends(u,t) then raise exception 'UNAVAILABLE'; end if;
      select id into rid from private.friend_requests where lo=least(u,t) and hi=greatest(u,t) and state='pending';
      if rid is null then
        perform private.consume(u,'friend_requests',10,3600);
        insert into private.friend_requests(sender,recipient) values(u,t) returning id into rid;
      end if;
    elsif op='respond_friend' then
      select * into f from private.friend_requests where id=rid;
      if (action='cancel' and u<>f.sender) or (action<>'cancel' and u<>f.recipient) or f.state<>'pending' then raise exception 'UNAVAILABLE'; end if;
      if private.chat_for(u,t) is null then raise exception 'UNAVAILABLE'; end if;
      update private.friend_requests set state=case action when 'accept' then 'accepted' when 'decline' then 'declined' else 'cancelled' end where id=rid;
      if action='accept' then insert into private.friendships values(least(u,t),greatest(u,t),true) on conflict(lo,hi) do update set active=true; end if;
    elsif op='unfriend' then
      update private.friendships set active=false where lo=least(u,t) and hi=greatest(u,t);
    end if;
  end if;
  perform private.notify_user(u); perform private.notify_user(t);
  return jsonb_build_object('request_id',rid,'conversation_id',cid);
end $$;
grant execute on all functions in schema private to nearby_api;

create policy nearby_inbox_read on realtime.messages for select to authenticated using (
  extension='broadcast' and topic='inbox:'||(select auth.uid())::text
  and (public.nearby('authorize_inbox')->>'allowed')::boolean
);
-- A restrictive boundary also constrains any service-provided permissive policy.
-- Authorization must match the requested channel, not only a probe row's topic.
create policy nearby_inbox_boundary on realtime.messages as restrictive for select to authenticated using (
  extension='broadcast' and (select realtime.topic())='inbox:'||(select auth.uid())::text
  and (public.nearby('authorize_inbox')->>'allowed')::boolean
);

create or replace function private.dispatch(operation text,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r jsonb; wait_text text;
begin
  if payload is null or jsonb_typeof(payload)<>'object' or octet_length(payload::text)>65536 then raise exception 'INVALID_INPUT'; end if;
  r:=coalesce(private.account_ops(operation,payload),private.relationship_ops(operation,payload),private.discovery_ops(operation,payload));
  if r is null then raise exception 'INVALID_INPUT'; end if;
  return r;
exception when raise_exception then
  get stacked diagnostics wait_text=pg_exception_detail;
  return jsonb_build_object('error',case when sqlerrm in ('AUTH_REQUIRED','ACCOUNT_UNAVAILABLE','ONBOARDING_REQUIRED','INVALID_INPUT','UNAVAILABLE','RATE_LIMITED','PRESENCE_EXPIRED','COOLDOWN','MEDIA_NOT_READY','RECENT_AUTH_REQUIRED') then sqlerrm else 'TEMPORARY_FAILURE' end,
    'retry_after',case when wait_text ~ '^[0-9]+$' then wait_text::integer else 60 end);
when invalid_text_representation or invalid_datetime_format or datetime_field_overflow or check_violation or not_null_violation or numeric_value_out_of_range or invalid_parameter_value then return jsonb_build_object('error','INVALID_INPUT');
end $$;
