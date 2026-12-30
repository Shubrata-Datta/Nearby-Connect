create table private.stories (
  id uuid primary key default gen_random_uuid(),
  author uuid not null references private.accounts(id) on delete cascade,
  client_id uuid not null,
  audience text not null default 'friends' check(audience in ('friends','nearby')),
  kind text not null default 'text' check(kind in ('text','photo','video')),
  body text check(char_length(body)<=500),
  asset_id uuid,
  state text not null default 'draft' check(state in ('draft','live','deleted','removed')),
  created_at timestamptz not null default now(),
  published_at timestamptz,
  expires_at timestamptz,
  unique(author,client_id),
  check(state<>'live' or (published_at is not null and expires_at=published_at+interval '24 hours'))
);
create index stories_feed on private.stories(author,id) where state='live';
create index stories_expiry on private.stories(expires_at) where state='live';
alter table private.messages add constraint message_story_fk foreign key(story_id) references private.stories(id) on delete set null;
alter table private.chat_requests add constraint request_story_fk foreign key(story_id) references private.stories(id) on delete set null;
alter table private.stories enable row level security;
create policy api_access on private.stories to nearby_api using(true) with check(true);
grant select,insert,update,delete on private.stories to nearby_api;

create function private.story_allowed(u uuid,sid uuid) returns boolean language sql stable set search_path='' as $$
  select exists(select 1 from private.stories s where s.id=sid and s.state='live' and s.expires_at>now()
    and private.active(u) and private.active(s.author) and (s.author=u or (not private.blocked(u,s.author)
      and case s.audience when 'friends' then private.friends(u,s.author) else private.nearby_pair(u,s.author) end)))
$$;
create or replace function private.check_story_reference(u uuid,t uuid,sid uuid) returns void language plpgsql set search_path='' as $$
begin
  if sid is not null and (not private.story_allowed(u,sid) or not exists(select 1 from private.stories where id=sid and author=t)) then raise exception 'UNAVAILABLE'; end if;
end $$;
create or replace function private.story_reference(u uuid,sid uuid) returns jsonb language sql stable set search_path='' as $$
  select case when sid is null then null when private.story_allowed(u,sid) then jsonb_build_object('id',sid,'available',true) else jsonb_build_object('available',false) end
$$;
create function private.notify_story_author(u uuid) returns void language plpgsql set search_path='' as $$
declare other uuid;
begin
  perform private.notify_user(u);
  for other in select case when lo=u then hi else lo end from private.friendships where u in (lo,hi) and active
    union select user_id from private.current_locations where user_id<>u and private.nearby_pair(u,user_id) loop
    perform private.notify_user(other);
  end loop;
end $$;
create function private.story_lease(u uuid,sid uuid) returns timestamptz language sql stable set search_path='' as $$
  select least(s.expires_at,now()+interval '3 seconds',case when s.audience='nearby' and s.author<>u then (
    select least(v.until_at,a.until_at,vl.received_at+interval '90 seconds',al.received_at+interval '90 seconds')
    from private.visibility v join private.visibility a on a.user_id=s.author
      join private.current_locations vl on vl.user_id=v.user_id join private.current_locations al on al.user_id=a.user_id
    where v.user_id=u
  ) else s.expires_at end) from private.stories s where s.id=sid
$$;
create function private.story_ops(op text,a jsonb) returns jsonb language plpgsql set search_path='' as $$
declare u uuid; s private.stories; sid uuid; last uuid; items jsonb; cid uuid; r jsonb;
begin
  if op not in ('create_draft','publish_story','delete_story','list_stories','open_story','reply_story','list_drafts') then return null; end if;
  u:=private.actor();
  if op='create_draft' then
    perform private.only_keys(a,array['client_id','kind','audience','body']);
    if coalesce(a->>'kind','text')<>'text' then raise exception 'MEDIA_NOT_READY'; end if;
    if char_length(btrim(coalesce(a->>'body',''))) not between 1 and 500 then raise exception 'INVALID_INPUT'; end if;
    select * into s from private.stories where author=u and client_id=(a->>'client_id')::uuid;
    if s.id is null then
      perform private.consume(u,'stories',10,3600);
      insert into private.stories(author,client_id,audience,body) values(u,(a->>'client_id')::uuid,coalesce(a->>'audience','friends'),a->>'body') returning * into s;
    end if;
    return jsonb_build_object('id',s.id,'state',s.state,'audience',s.audience);
  elsif op in ('list_stories','list_drafts') then
    perform private.only_keys(a,array['audience','cursor']); last:=private.cursor_after(u,op||coalesce(a->>'audience','friends'),a);
    select coalesce(jsonb_agg(jsonb_build_object('id',id,'author',private.card(author),'kind',kind,'audience',audience,'expires_at',expires_at) order by id),'[]'),max(id::text)::uuid into items,last
      from (select * from private.stories where id>last and
        case when op='list_drafts' then author=u and state='draft'
          when a->>'audience'='own' then author=u and private.story_allowed(u,id)
          else audience=coalesce(a->>'audience','friends') and private.story_allowed(u,id) and author<>u end order by id limit 20) q;
    return private.page(u,op||coalesce(a->>'audience','friends'),items,last);
  end if;
  perform private.only_keys(a,case when op='reply_story' then array['story_id','client_id','body'] else array['story_id'] end);
  sid:=(a->>'story_id')::uuid;
  select * into s from private.stories where id=sid;
  if op in ('delete_story','publish_story') then select * into s from private.stories where id=sid for update; end if;
  if s.id is null then raise exception 'UNAVAILABLE'; end if;
  if op='delete_story' then
    if s.author<>u then raise exception 'UNAVAILABLE'; end if;
    update private.stories set state='deleted' where id=sid and state<>'removed';
    perform private.notify_story_author(u); return '{}';
  elsif op='publish_story' then
    if s.author<>u then raise exception 'UNAVAILABLE'; end if;
    if s.kind<>'text' then raise exception 'MEDIA_NOT_READY'; end if;
    if s.state='draft' then
      update private.stories set state='live',published_at=now(),expires_at=now()+interval '24 hours' where id=sid returning * into s;
      perform private.notify_story_author(u);
    elsif s.state<>'live' or s.expires_at<=now() then raise exception 'UNAVAILABLE'; end if;
    return jsonb_build_object('id',s.id,'expires_at',s.expires_at);
  end if;
  if not private.story_allowed(u,sid) then raise exception 'UNAVAILABLE'; end if;
  if op='reply_story' then
    perform private.lock_pair(u,s.author);
    if not private.story_allowed(u,sid) then raise exception 'UNAVAILABLE'; end if;
    cid:=private.chat_for(u,s.author);
    if cid is null then
      -- No unsolicited text or Story content is saved before chat acceptance.
      perform private.only_keys(a,array['story_id']);
      return private.relationship_ops('request_chat',jsonb_build_object('target',s.author,'story_id',sid))||jsonb_build_object('sent',false);
    end if;
    r:=private.relationship_ops('send_message',jsonb_build_object('conversation_id',cid,'client_id',a->>'client_id','body',a->>'body','story_id',sid));
    return r||jsonb_build_object('sent',true,'conversation_id',cid);
  end if;
  return jsonb_build_object('id',s.id,'author',private.card(s.author),'audience',s.audience,'kind',s.kind,'body',s.body,'asset_id',s.asset_id,
    'expires_at',s.expires_at,'server_now',now(),'authorization_until',private.story_lease(u,s.id),
    'may_capture',s.author=u or private.friends(u,s.author),'conversation_id',private.chat_for(u,s.author));
end $$;
grant execute on all functions in schema private to nearby_api;

create or replace function private.dispatch(operation text,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r jsonb; wait_text text;
begin
  if payload is null or jsonb_typeof(payload)<>'object' or octet_length(payload::text)>65536 then raise exception 'INVALID_INPUT'; end if;
  r:=coalesce(private.account_ops(operation,payload),private.story_ops(operation,payload),private.relationship_ops(operation,payload),private.discovery_ops(operation,payload));
  if r is null then raise exception 'INVALID_INPUT'; end if;
  return r;
exception when raise_exception then
  get stacked diagnostics wait_text=pg_exception_detail;
  return jsonb_build_object('error',case when sqlerrm in ('AUTH_REQUIRED','ACCOUNT_UNAVAILABLE','ONBOARDING_REQUIRED','INVALID_INPUT','UNAVAILABLE','RATE_LIMITED','PRESENCE_EXPIRED','COOLDOWN','MEDIA_NOT_READY','RECENT_AUTH_REQUIRED') then sqlerrm else 'TEMPORARY_FAILURE' end,
    'retry_after',case when wait_text ~ '^[0-9]+$' then wait_text::integer else 60 end);
when invalid_text_representation or invalid_datetime_format or datetime_field_overflow or check_violation or not_null_violation or numeric_value_out_of_range or invalid_parameter_value then return jsonb_build_object('error','INVALID_INPUT');
end $$;
