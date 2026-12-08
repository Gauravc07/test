-- Deleting an account removes its service profile, packages, saves,
-- direct messages and notifications. Commits its setup (as in real life,
-- deletion happens later), then cleans up.
\set ON_ERROR_STOP on
begin;
create function public.t_check(ok boolean, what text) returns void language plpgsql as $$
begin if ok is not true then raise exception 'FAIL: %', what; end if; raise notice 'ok: %', what; end $$;
grant execute on function public.t_check(boolean, text) to authenticated;
create function public.t_as(p uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true) $$;
grant execute on function public.t_as(uuid) to authenticated;

\set pro '''00000000-0000-0000-0000-0000000000e1'''
\set cr  '''00000000-0000-0000-0000-0000000000e2'''
insert into auth.users (id, email, raw_user_meta_data) values
  (:pro, 'e1@test.dev', '{"role":"professional","full_name":"Del Pro"}'),
  (:cr,  'e2@test.dev', '{"role":"creator","full_name":"Del Creator"}');
update public.service_profiles
   set headline = 'Photographer for brand shoots', professions = '{photographer}', listed = true
 where id = :pro;
insert into public.service_packages (provider_id, title, price) values (:pro, 'Half-day shoot', 8000);
insert into public.service_saves (user_id, provider_id) values (:cr, :pro);
set local role authenticated;
select public.t_as(:cr);
select public.open_dm(:pro) as thread \gset
insert into public.dm_messages (thread_id, body) values (:'thread', 'Are you free on Saturday?');
reset role;
commit;

begin;
set local role authenticated;
select public.t_as(:pro);
select public.delete_my_account();
reset role;
select public.t_check(not exists (select 1 from auth.users where id = :pro), 'login deleted');
select public.t_check(not exists (select 1 from public.service_profiles where id = :pro), 'service profile deleted');
select public.t_check(not exists (select 1 from public.service_packages where provider_id = :pro), 'packages deleted');
select public.t_check(not exists (select 1 from public.service_saves where provider_id = :pro), 'saves of them deleted');
select public.t_check(not exists (select 1 from public.dm_threads where :pro in (user_a, user_b)), 'their threads deleted');
select public.t_check(not exists (select 1 from public.dm_messages where thread_id = :'thread'), 'their messages deleted');
select public.t_check(not exists (select 1 from public.notifications where dm_thread_id = :'thread'), 'message notifications deleted');
\echo ALL DELETION CHECKS PASSED
delete from auth.users where id = :cr;
drop function public.t_check(boolean, text);
drop function public.t_as(uuid);
commit;
