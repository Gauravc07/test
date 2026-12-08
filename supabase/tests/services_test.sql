-- Services marketplace and direct messages. Rolls back.
\set ON_ERROR_STOP on
begin;
create function public.t_check(ok boolean, what text) returns void language plpgsql as $$
begin if ok is not true then raise exception 'FAIL: %', what; end if; raise notice 'ok: %', what; end $$;
grant execute on function public.t_check(boolean, text) to authenticated;
create function public.t_as(p uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true) $$;
grant execute on function public.t_as(uuid) to authenticated;
create function public.t_fails(p_sql text, p_msg text, what text) returns void language plpgsql as $$
begin
  begin execute p_sql; exception when others then
    if sqlerrm ilike '%' || p_msg || '%' then raise notice 'ok: %', what; return; end if;
    raise exception 'FAIL: % (got: %)', what, sqlerrm;
  end;
  raise exception 'FAIL: % (no error)', what;
end $$;
grant execute on function public.t_fails(text, text, text) to authenticated;

\set pro   '''00000000-0000-0000-0000-0000000000d1'''
\set cr    '''00000000-0000-0000-0000-0000000000d2'''
\set brand '''00000000-0000-0000-0000-0000000000d3'''
\set other '''00000000-0000-0000-0000-0000000000d4'''
insert into auth.users (id, email, raw_user_meta_data) values
  (:pro,   'pro@test.dev',   '{"role":"professional","full_name":"Meera Editor"}'),
  (:cr,    'cr@test.dev',    '{"role":"creator","full_name":"Riya"}'),
  (:brand, 'br@test.dev',    '{"role":"brand","company_name":"Glow"}'),
  (:other, 'ot@test.dev',    '{"role":"creator","full_name":"Other"}');

select public.t_check(p.role = 'professional' and exists (select 1 from public.service_profiles s where s.id = p.id)
                      and not exists (select 1 from public.creator_profiles c where c.id = p.id),
                      'professionals sign up with a service profile, not a creator profile')
  from public.profiles p where p.id = :pro;

set local role authenticated;
select public.t_as(:pro);
select public.t_fails($q$update public.service_profiles set listed = true where id = auth.uid()$q$,
  'service_profiles_check', 'an empty profile can''t be listed');
select public.t_fails($q$update public.service_profiles set professions = '{astronaut}' where id = auth.uid()$q$,
  'professions_check', 'only known professions are allowed');
select public.t_fails($q$update public.service_profiles set portfolio_links = '{http://insecure.example.com}' where id = auth.uid()$q$,
  'portfolio_links_check', 'portfolio links must be https');
update public.service_profiles
   set headline = 'Reels editor for beauty and food creators', professions = '{video_editor}',
       experience_years = 4, cities = '{Pune}', languages = '{Hindi,English}', rate_from = 1500,
       portfolio_links = '{https://drive.example.com/reels}', listed = true
 where id = :pro;
insert into public.service_packages (provider_id, title, deliverables, price, price_unit, delivery_days)
select :pro, 'Reel edit ' || g, '{"1 reel up to 60s","2 revisions"}', 1500 + g * 100, 'per_video', 2
  from generate_series(1, 6) g;
select public.t_fails($q$insert into public.service_packages (provider_id, title) values (auth.uid(), 'One too many')$q$,
  'at most 6 packages', 'at most 6 packages');

select public.t_as(:cr);
select public.t_check(count(*) = 1 and min(min_package_price) = 1600 and min(package_count) = 6,
                      'creators find the listed professional with packages and starting price')
  from public.service_directory where id = :pro;
update public.service_profiles set headline = 'hacked headline here' where id = :pro;
select public.t_check((select headline from public.service_directory where id = '00000000-0000-0000-0000-0000000000d1')
                      = 'Reels editor for beauty and food creators', 'the profile was not changed');
insert into public.service_saves (user_id, provider_id) values (:cr, :pro);
select public.t_check(count(*) = 1, 'creators save professionals') from public.service_saves;

-- Direct messages.
select public.t_fails($q$select public.open_dm(auth.uid())$q$, 'message yourself', 'no messaging yourself');
select public.open_dm(:pro) as thread \gset
select public.t_check(public.open_dm(:pro) = :'thread', 'the same pair always gets the same thread');
insert into public.dm_messages (thread_id, body) values (:'thread', '  Hi Meera, are you free next week?  ');
select public.t_check(sender_id = :cr and body = 'Hi Meera, are you free next week?',
                      'messages are trimmed and sent as the signed-in member')
  from public.dm_messages where thread_id = :'thread';

select public.t_as(:other);
select public.t_check(count(*) = 0, 'outsiders see no threads or messages')
  from (select 1 from public.dm_threads union all select 1 from public.dm_messages) x;
select public.t_fails(format($q$insert into public.dm_messages (thread_id, body) values (%L, 'sneaky')$q$, :'thread'),
  'row-level security', 'outsiders can''t write into a thread');

select public.t_as(:pro);
select public.t_check(count(*) = 1, 'the professional is notified')
  from public.notifications where user_id = auth.uid() and kind = 'dm' and read_at is null;
update public.dm_messages set read_at = now() where thread_id = :'thread';
select public.t_check(count(*) = 0, 'reading the thread clears the notification')
  from public.notifications where user_id = auth.uid() and kind = 'dm' and read_at is null;
insert into public.content_reports (target_type, target_id, reason)
select 'direct_message', id, 'spam' from public.dm_messages where thread_id = :'thread';
reset role;
select public.t_check(reported_user_id = :cr and content_snapshot like 'Hi Meera%',
                      'direct messages can be reported, with a snapshot')
  from public.content_reports where target_type = 'direct_message';

-- Blocking stops messages and hides the profile.
insert into public.user_blocks (blocker_id, blocked_id) values (:pro, :cr);
set local role authenticated;
select public.t_as(:cr);
select public.t_fails(format($q$insert into public.dm_messages (thread_id, body) values (%L, 'hello?')$q$, :'thread'),
  'can''t message this account', 'blocked members can''t message');
select public.t_check(count(*) = 0, 'a blocked member doesn''t see the profile')
  from public.service_directory where id = :pro;

\echo ALL SERVICES CHECKS PASSED
rollback;
