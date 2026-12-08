-- A demo professional for Find services: a listed video editor with
-- packages and portfolio links. Safe to re-run: skips if the account exists.
--
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -v demo_password="'<password>'" -f supabase/demo/demo_professional.sql

begin;

create temporary table demo_params on commit drop as
select :demo_password::text as pw;

do $$
declare
  v_pw   text := (select pw from demo_params);
  v_pro  uuid;
begin
  if exists (select 1 from auth.users where email = 'letsmakeshor+pro@gmail.com') then
    raise notice 'Demo professional already exists; nothing to do.';
    return;
  end if;
  if length(coalesce(v_pw, '')) < 8 then
    raise exception 'Pass a demo_password of at least 8 characters.';
  end if;

  v_pro := gen_random_uuid();
  insert into auth.users
    (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
     confirmation_token, recovery_token, email_change_token_new, email_change,
     email_change_token_current, reauthentication_token, phone_change, phone_change_token,
     raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  values
    ('00000000-0000-0000-0000-000000000000', v_pro, 'authenticated', 'authenticated',
     'letsmakeshor+pro@gmail.com', extensions.crypt(v_pw, extensions.gen_salt('bf')), now(),
     '', '', '', '', '', '', '', '',
     '{"provider":"email","providers":["email"]}',
     jsonb_build_object('role', 'professional', 'full_name', 'Meera Joshi',
                        'terms_version', '2026-11'),
     now(), now());

  insert into auth.identities (id, user_id, provider_id, provider, identity_data, created_at, updated_at, last_sign_in_at)
  values (gen_random_uuid(), v_pro, v_pro::text, 'email',
          jsonb_build_object('sub', v_pro::text, 'email', 'letsmakeshor+pro@gmail.com', 'email_verified', true),
          now(), now(), now());

  -- The sign-up trigger created an empty service profile; fill and list it.
  update public.service_profiles
     set headline = 'Reels editor for beauty, food and lifestyle creators',
         bio = 'I edit short-form video for creators and D2C brands: hooks in the '
               'first second, clean captions, trending audio and colour that '
               'matches your feed. 4 years, 600+ reels delivered, mostly for '
               'creators in Pune and Mumbai. Hindi and English captions.',
         professions = '{video_editor,ugc_creator}',
         experience_years = 4,
         cities = '{Pune,Mumbai}',
         languages = '{Hindi,English,Marathi}',
         rate_from = 1200,
         available = true,
         remote_ok = true,
         portfolio_links = '{https://www.behance.net/,https://drive.google.com/}',
         listed = true
   where id = v_pro;

  insert into public.service_packages
    (provider_id, title, description, deliverables, price, price_unit, delivery_days, position)
  values
    (v_pro, 'Reel edit', 'One reel from your raw clips.',
     '{"1 reel up to 60 seconds","Captions and trending audio","2 rounds of changes"}',
     1500, 'per_video', 2, 0),
    (v_pro, 'Monthly creator pack', 'For creators posting 3 times a week.',
     '{"12 reels a month","Thumbnail covers","Content calendar","Priority 24-hour turnaround"}',
     15000, 'per_month', null, 1),
    (v_pro, 'Brand UGC video', 'You send the product, I shoot and edit.',
     '{"1 UGC video, 30-45 seconds","3 hook variations","Usage rights for 3 months"}',
     4500, 'per_video', 7, 2);
end $$;

commit;

select email, raw_user_meta_data->>'role' as role
  from auth.users where email = 'letsmakeshor+pro@gmail.com';
