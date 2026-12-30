begin;
do $$ declare rid bigint; h jsonb; b jsonb; begin
  rid:=private.invoke_cloud_worker();
  select headers,convert_from(body,'UTF8')::jsonb into h,b from net.http_request_queue where id=rid;
  if h is null or h ?| array['x-nearby-worker','Authorization','authorization','apikey'] then raise exception 'QUEUE_CONTAINS_CREDENTIALS'; end if;
  if not(h ?& array['x-nearby-time','x-nearby-nonce','x-nearby-signature']) or h->>'x-nearby-signature' !~ '^[0-9a-f]{64}$' or b<>'{}'::jsonb then raise exception 'SIGNED_QUEUE_REQUEST_REQUIRED'; end if;
end $$;
rollback;
select true as queue_proof_verified;
