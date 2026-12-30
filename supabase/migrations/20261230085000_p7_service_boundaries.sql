-- Supabase can have global default function grants that a per-schema default
-- REVOKE does not subtract. Make the final private API boundary explicit.
revoke execute on all functions in schema private from public,anon,authenticated;
grant execute on function private.dispatch(text,jsonb) to authenticated;

-- Repeat this explicit boundary after adding functions in future migrations.
-- The private schema must remain excluded from PostgREST exposed schemas.
