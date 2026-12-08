-- Events and application forms: validation. Rolls back.
\set ON_ERROR_STOP on
begin;
create function public.t_check(ok boolean, what text) returns void language plpgsql as $$
begin if ok is not true then raise exception 'FAIL: %', what; end if; raise notice 'ok: %', what; end $$;
grant execute on function public.t_check(boolean, text) to authenticated;
create function public.t_as(p uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true) $$;
grant execute on function public.t_as(uuid) to authenticated;
-- Expects the statement to fail with a message containing p_msg.
create function public.t_fails(p_sql text, p_msg text, what text) returns void language plpgsql as $$
begin
  begin execute p_sql; exception when others then
    if sqlerrm ilike '%' || p_msg || '%' then raise notice 'ok: %', what; return; end if;
    raise exception 'FAIL: % (got: %)', what, sqlerrm;
  end;
  raise exception 'FAIL: % (no error)', what;
end $$;
grant execute on function public.t_fails(text, text, text) to authenticated;

\set brand '''00000000-0000-0000-0000-0000000000ba'''
\set cr    '''00000000-0000-0000-0000-0000000000cb'''
insert into auth.users (id, email, raw_user_meta_data) values
  (:brand, 'bb@test.dev', '{"role":"brand","company_name":"Events Co"}'),
  (:cr,    'cc@test.dev', '{"role":"creator","full_name":"Asha"}');

set local role authenticated;
select public.t_as(:brand);

-- Bad question lists are rejected with readable messages.
select public.t_fails($q$insert into public.campaigns (title, objective, budget, application_questions)
  values ('x', 'reach', 0, '[{"id":"q1","label":"Pick","type":"single_choice","options":["A"]}]')$q$,
  'needs 2 to 10 different choices', 'a choice question needs at least two options');
select public.t_fails($q$insert into public.campaigns (title, objective, budget, application_questions)
  values ('x', 'reach', 0, '[{"id":"q1","label":"Hi","type":"short_text"}]')$q$,
  'label of 3 to 200', 'labels must be meaningful');
select public.t_fails($q$insert into public.campaigns (title, objective, budget, application_questions)
  values ('x', 'reach', 0, '[{"id":"q1","label":"Your city","type":"essay"}]')$q$,
  'unknown answer type', 'unknown types are rejected');
select public.t_fails($q$insert into public.campaigns (title, objective, budget, application_questions)
  values ('x', 'reach', 0, '[{"id":"q1","label":"One","type":"number"},{"id":"q1","label":"Two","type":"number"}]')$q$,
  'share the ID', 'question IDs must be unique');

-- A published offline event needs where and when.
select public.t_fails($q$insert into public.campaigns (brand_id, title, objective, budget, status, format)
  values ('00000000-0000-0000-0000-0000000000ba', 'Launch night', 'reach', 0, 'active', 'offline')$q$,
  'campaigns_offline_details_check', 'a live offline event must have venue, city and time');
insert into public.campaigns (brand_id, title, objective, budget, status, format, event_venue, event_city,
                              event_starts_at, event_ends_at, application_questions)
values (:brand, 'Launch night', 'reach', 0, 'active', 'offline',
        'The Studio', 'Pune', now() + interval '7 days', now() + interval '7 days 3 hours',
        '[{"id":"ig","label":"Your Instagram link","type":"url","required":true},
          {"id":"plus1","label":"Bringing a plus one?","type":"yes_no","required":true},
          {"id":"diet","label":"Food preference","type":"single_choice","options":["Veg","Non-veg","Vegan"]},
          {"id":"topics","label":"What do you create?","type":"multi_choice","options":["Beauty","Food","Travel"]},
          {"id":"followers","label":"Followers","type":"number"},
          {"id":"why","label":"Why should we invite you?","type":"long_text","required":true}]');
select id as ev from public.campaigns where title = 'Launch night' and brand_id = :brand \gset
select public.t_check(format = 'offline', 'a complete offline event is published')
  from public.campaigns where id = :'ev';

-- Creator answers are validated.
select public.t_as(:cr);
select public.t_fails($q$insert into public.collaborations (campaign_id, creator_id, status, pitch, application_answers)
  values ((select id from public.campaigns where title = 'Launch night'), '00000000-0000-0000-0000-0000000000cb', 'applied', 'Hello there brand team!',
          '{"ig":"https://instagram.com/asha","plus1":true}')$q$,
  'Please answer: Why should we invite you?', 'missing required answers are refused');
select public.t_fails($q$insert into public.collaborations (campaign_id, creator_id, status, pitch, application_answers)
  values ((select id from public.campaigns where title = 'Launch night'), '00000000-0000-0000-0000-0000000000cb', 'applied', 'Hello there brand team!',
          '{"ig":"instagram.com/asha","plus1":true,"why":"Big fan"}')$q$,
  'full https:// link', 'links must be https');
select public.t_fails($q$insert into public.collaborations (campaign_id, creator_id, status, pitch, application_answers)
  values ((select id from public.campaigns where title = 'Launch night'), '00000000-0000-0000-0000-0000000000cb', 'applied', 'Hello there brand team!',
          '{"ig":"https://instagram.com/asha","plus1":"yes","why":"Big fan"}')$q$,
  'with yes or no', 'yes/no must be a real yes or no');
select public.t_fails($q$insert into public.collaborations (campaign_id, creator_id, status, pitch, application_answers)
  values ((select id from public.campaigns where title = 'Launch night'), '00000000-0000-0000-0000-0000000000cb', 'applied', 'Hello there brand team!',
          '{"ig":"https://instagram.com/asha","plus1":false,"why":"Big fan","diet":"Keto"}')$q$,
  'Pick one of the choices', 'choices must be one of the options');
select public.t_fails($q$insert into public.collaborations (campaign_id, creator_id, status, pitch, application_answers)
  values ((select id from public.campaigns where title = 'Launch night'), '00000000-0000-0000-0000-0000000000cb', 'applied', 'Hello there brand team!',
          '{"ig":"https://instagram.com/asha","plus1":false,"why":"Big fan","followers":"lots"}')$q$,
  'with a number', 'numbers must be numbers');

insert into public.collaborations (campaign_id, creator_id, status, pitch, application_answers)
values (:'ev', :cr, 'applied', 'Hello there brand team!',
        '{"ig":" https://instagram.com/asha ","plus1":false,"why":"  I host food walks in Pune. ",
          "topics":["Food","Food","Travel"],"followers":24000,"sneaky":"extra field"}');
select public.t_check(application_answers ->> 'ig' = 'https://instagram.com/asha'
                      and application_answers ->> 'why' = 'I host food walks in Pune.'
                      and jsonb_array_length(application_answers -> 'topics') = 2
                      and not application_answers ? 'sneaky',
                      'valid answers are saved trimmed, deduplicated and without unknown fields')
  from public.collaborations where campaign_id = :'ev';

select public.t_fails($q$update public.collaborations set application_answers = '{}'
  where campaign_id = (select id from public.campaigns where title = 'Launch night')$q$,
  'permission denied', 'answers can''t be edited after applying');

\echo ALL FORM CHECKS PASSED
rollback;
