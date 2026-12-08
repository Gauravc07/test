-- Demo accounts for reviewers (Meta, Apple, Google) and walkthroughs.
-- Creates one brand and one creator with sample campaigns, a hired deal,
-- chat and notifications. Safe to re-run: it skips accounts that exist.
--
-- Run against a database as the postgres role, e.g.
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -v demo_password="'<password>'" -f supabase/demo/demo_accounts.sql
-- The password is passed in, never stored in this file.

begin;

create temporary table demo_params on commit drop as
select :demo_password::text as pw;

do $$
declare
  v_pw       text := (select pw from demo_params);
  v_brand    uuid;
  v_creator  uuid;
  v_camp1    uuid;
  v_camp2    uuid;
  v_collab   uuid;
  v_convo    uuid;
begin
  if exists (select 1 from auth.users
              where email in ('letsmakeshor+brand@gmail.com', 'letsmakeshor+creator@gmail.com')) then
    raise notice 'Demo accounts already exist; nothing to do.';
    return;
  end if;
  if length(coalesce(v_pw, '')) < 8 then
    raise exception 'Pass a demo_password of at least 8 characters.';
  end if;

  v_brand   := gen_random_uuid();
  v_creator := gen_random_uuid();

  -- Logins, already email-confirmed. The sign-up trigger creates profiles.
  insert into auth.users
    (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
     confirmation_token, recovery_token, email_change_token_new, email_change,
     email_change_token_current, reauthentication_token, phone_change, phone_change_token,
     raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  values
    ('00000000-0000-0000-0000-000000000000', v_brand, 'authenticated', 'authenticated',
     'letsmakeshor+brand@gmail.com', extensions.crypt(v_pw, extensions.gen_salt('bf')), now(),
     '', '', '', '', '', '', '', '',
     '{"provider":"email","providers":["email"]}',
     jsonb_build_object('role', 'brand', 'full_name', 'Ananya Rao',
                        'company_name', 'Glow Labs', 'terms_version', '2026-11'),
     now(), now()),
    ('00000000-0000-0000-0000-000000000000', v_creator, 'authenticated', 'authenticated',
     'letsmakeshor+creator@gmail.com', extensions.crypt(v_pw, extensions.gen_salt('bf')), now(),
     '', '', '', '', '', '', '', '',
     '{"provider":"email","providers":["email"]}',
     jsonb_build_object('role', 'creator', 'full_name', 'Riya Sharma',
                        'terms_version', '2026-11'),
     now(), now());

  insert into auth.identities (id, user_id, provider_id, provider, identity_data, created_at, updated_at, last_sign_in_at)
  values
    (gen_random_uuid(), v_brand, v_brand::text, 'email',
     jsonb_build_object('sub', v_brand::text, 'email', 'letsmakeshor+brand@gmail.com', 'email_verified', true),
     now(), now(), now()),
    (gen_random_uuid(), v_creator, v_creator::text, 'email',
     jsonb_build_object('sub', v_creator::text, 'email', 'letsmakeshor+creator@gmail.com', 'email_verified', true),
     now(), now(), now());

  update public.brand_profiles
     set website = 'https://glowlabs.example.com', industry = 'Beauty & skincare',
         description = 'Clean, dermatologist-tested skincare made in India for humid weather.'
   where id = v_brand;

  update public.creator_profiles
     set handle = 'riya.creates', location = 'Pune',
         bio = 'Skincare and everyday beauty for humid Indian summers. Honest reviews, no filters.',
         niches = '{Beauty,Lifestyle}', rate_min = 8000, rate_max = 15000, currency = 'INR'
   where id = v_creator;

  -- Two live campaigns: one fixed fee, one pay-for-sales.
  insert into public.campaigns
    (brand_id, title, description, status, objective, niche, platforms, deliverables, budget,
     visibility, compensation_type, payout_per_creator, accepts_quotes, guidelines,
     application_deadline, creator_slots, min_followers, cities, landing_url)
  values
    (v_brand, 'Monsoon skincare reels',
     'Show how our Barrier Repair Gel fits your monsoon routine.', 'active', 'brand_awareness',
     'Beauty', '{instagram}', '{"reels": 1, "stories": 2}', 60000,
     'open', 'paid_and_product', 12000, true,
     'Tag @glowlabs, use #GlowLabsMonsoon and the #ad disclosure. Natural light please.',
     current_date + 21, 5, 5000, '{Pune,Mumbai}', 'https://glowlabs.example.com/barrier-gel')
  returning id into v_camp1;

  insert into public.campaigns
    (brand_id, title, description, status, objective, niche, platforms, deliverables, budget,
     visibility, compensation_type, payout_per_creator, accepts_quotes, guidelines,
     application_deadline, creator_slots, min_followers, landing_url,
     commission_rate, commission_hold_days)
  values
    (v_brand, 'Vitamin C serum: earn per sale',
     'Share your honest routine with our Vitamin C serum. Earn 12% of every order you drive.',
     'active', 'conversions', 'Beauty', '{instagram}', '{"reels": 1}', 20000,
     'open', 'paid', 2000, false,
     'Use your own discount code in the caption. Mention it is a paid partnership.',
     current_date + 30, 20, 2000, 'https://glowlabs.example.com/vitamin-c', 12, 14)
  returning id into v_camp2;

  -- Riya is hired on the first campaign and working on her draft.
  insert into public.collaborations (campaign_id, creator_id, brand_id, status, pitch, agreed_amount)
  values (v_camp1, v_creator, v_brand, 'applied',
          'I make calm, honest skincare reels for 24K followers in Pune and Mumbai.', 12000)
  returning id into v_collab;
  update public.collaborations set status = 'accepted' where id = v_collab;
  update public.collaborations set status = 'in_progress', discount_code = 'RIYA10' where id = v_collab;

  insert into public.conversations (brand_id, creator_id, campaign_id, last_message_at)
  values (v_brand, v_creator, v_camp1, now())
  returning id into v_convo;
  insert into public.messages (conversation_id, sender_id, body, created_at) values
    (v_convo, v_brand, 'Hi Riya! Welcome aboard. The gel ships to you tomorrow.', now() - interval '2 hours'),
    (v_convo, v_creator, 'Thank you! I will share a draft by Friday.', now() - interval '1 hour');
end $$;

commit;

select email, raw_user_meta_data->>'role' as role
  from auth.users
 where email in ('letsmakeshor+brand@gmail.com', 'letsmakeshor+creator@gmail.com')
 order by 1;
