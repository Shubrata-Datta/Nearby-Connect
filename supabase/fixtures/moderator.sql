-- Disposable LOCAL stack only, after scripts/seed-local.mjs.
-- Never run fixture scripts against production.
insert into private.staff(user_id,role)
select id,'moderator' from auth.users where email='operator@example.invalid'
on conflict(user_id) do nothing;
