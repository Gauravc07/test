-- Services marketplace and direct messages.
--
-- * Any member can publish a service profile: professionals (the new
--   account type), creators who also edit or model, agencies.
-- * Profiles list professions, experience, cities, languages, a starting
--   rate, portfolio links and up to 6 service packages.
-- * Creators and brands search the directory, save professionals and
--   message anyone directly (direct messages work between any two members).
-- Every field is validated here, not just in the app.

-------------------------------------------------------------------------------
-- Professions
-------------------------------------------------------------------------------

create function public.service_professions()
returns text[]
language sql
immutable
set search_path = ''
as $$
  select array[
    'talent_manager', 'social_media_manager', 'video_editor', 'photographer',
    'videographer', 'graphic_designer', 'content_writer', 'model',
    'makeup_artist', 'stylist', 'ugc_creator', 'voice_artist', 'anchor_host',
    'event_planner', 'pr_agency', 'ads_specialist', 'web_developer', 'other'
  ]::text[]
$$;

-- True when every item is an https link of at most 500 characters.
create function public.all_https(p_links text[])
returns boolean
language sql
immutable
set search_path = ''
as $$
  select coalesce(bool_and(l ~* '^https://[^\s/]+\.[^\s]+$' and char_length(l) <= 500), true)
    from unnest(p_links) l
$$;

-- True when every item is non-empty and at most p_max characters.
create function public.all_short(p_items text[], p_max integer)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select coalesce(bool_and(char_length(trim(i)) between 1 and p_max), true)
    from unnest(p_items) i
$$;

-------------------------------------------------------------------------------
-- Service profiles
-------------------------------------------------------------------------------

create table public.service_profiles (
  id                uuid primary key references public.profiles (id) on delete cascade,
  headline          text check (char_length(headline) <= 120),
  bio               text check (char_length(bio) <= 2000),
  professions       text[] not null default '{}'
                      check (cardinality(professions) <= 5
                             and professions <@ public.service_professions()),
  experience_years  integer check (experience_years between 0 and 60),
  cities            text[] not null default '{}'
                      check (cardinality(cities) <= 10 and public.all_short(cities, 60)),
  languages         text[] not null default '{}'
                      check (cardinality(languages) <= 10 and public.all_short(languages, 40)),
  rate_from         numeric(12, 2) check (rate_from >= 0),
  available         boolean not null default true,
  remote_ok         boolean not null default true,
  portfolio_links   text[] not null default '{}'
                      check (cardinality(portfolio_links) <= 6 and public.all_https(portfolio_links)),
  -- Shown in the directory only when listed and complete enough.
  listed            boolean not null default false,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  check (not listed or (char_length(trim(coalesce(headline, ''))) >= 10
                        and cardinality(professions) >= 1))
);

create trigger set_updated_at before update on public.service_profiles
  for each row execute function public.set_updated_at();

create trigger reject_blocked_terms before insert or update on public.service_profiles
  for each row execute function public.reject_blocked_terms('headline', 'bio');

create table public.service_packages (
  id             uuid primary key default gen_random_uuid(),
  provider_id    uuid not null references public.service_profiles (id) on delete cascade,
  title          text not null check (char_length(trim(title)) between 3 and 80),
  description    text check (char_length(description) <= 1000),
  deliverables   text[] not null default '{}'
                   check (cardinality(deliverables) <= 10 and public.all_short(deliverables, 120)),
  -- Null means "price on request".
  price          numeric(12, 2) check (price >= 0),
  price_unit     text not null default 'fixed'
                   check (price_unit in ('fixed', 'per_month', 'per_hour', 'per_video', 'per_post', 'per_day')),
  delivery_days  integer check (delivery_days between 1 and 365),
  position       integer not null default 0,
  created_at     timestamptz not null default now()
);

create index service_packages_provider_idx on public.service_packages (provider_id, position);

create trigger reject_blocked_terms before insert or update on public.service_packages
  for each row execute function public.reject_blocked_terms('title', 'description');

create function public.service_packages_limit()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if (select count(*) from public.service_packages where provider_id = new.provider_id) >= 6 then
    raise exception 'You can offer at most 6 packages.' using errcode = '22023';
  end if;
  return new;
end;
$$;

create trigger service_packages_limit before insert on public.service_packages
  for each row execute function public.service_packages_limit();

-- Members save professionals to come back to.
create table public.service_saves (
  user_id      uuid not null references public.profiles (id) on delete cascade,
  provider_id  uuid not null references public.service_profiles (id) on delete cascade,
  created_at   timestamptz not null default now(),
  primary key (user_id, provider_id)
);

revoke all on public.service_profiles, public.service_packages, public.service_saves
  from anon, authenticated;
grant select on public.service_profiles, public.service_packages, public.service_saves to authenticated;
grant insert (id, headline, bio, professions, experience_years, cities, languages, rate_from,
              available, remote_ok, portfolio_links, listed),
      update (headline, bio, professions, experience_years, cities, languages, rate_from,
              available, remote_ok, portfolio_links, listed)
  on public.service_profiles to authenticated;
grant insert (provider_id, title, description, deliverables, price, price_unit, delivery_days, position),
      update (title, description, deliverables, price, price_unit, delivery_days, position),
      delete
  on public.service_packages to authenticated;
grant insert (user_id, provider_id), delete on public.service_saves to authenticated;

alter table public.service_profiles enable row level security;
alter table public.service_packages enable row level security;
alter table public.service_saves enable row level security;

create policy "listed service profiles are public to members; owners see their own"
  on public.service_profiles for select to authenticated
  using ((listed and not public.is_blocked_between(id, (select auth.uid())))
         or id = (select auth.uid()));
create policy "members manage their own service profile"
  on public.service_profiles for insert to authenticated
  with check (id = (select auth.uid()));
create policy "members update their own service profile"
  on public.service_profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy "packages are visible with their profile"
  on public.service_packages for select to authenticated
  using (exists (select 1 from public.service_profiles s where s.id = provider_id));
create policy "providers add their own packages"
  on public.service_packages for insert to authenticated
  with check (provider_id = (select auth.uid()));
create policy "providers edit their own packages"
  on public.service_packages for update to authenticated
  using (provider_id = (select auth.uid())) with check (provider_id = (select auth.uid()));
create policy "providers delete their own packages"
  on public.service_packages for delete to authenticated
  using (provider_id = (select auth.uid()));

create policy "members see their own saves"
  on public.service_saves for select to authenticated using (user_id = (select auth.uid()));
create policy "members save professionals"
  on public.service_saves for insert to authenticated
  with check (user_id = (select auth.uid()) and provider_id <> (select auth.uid()));
create policy "members remove their saves"
  on public.service_saves for delete to authenticated using (user_id = (select auth.uid()));

-- Professionals get an (unlisted) service profile when they sign up.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_meta  jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  v_role  public.user_role :=
    case v_meta ->> 'role' when 'brand' then 'brand'::public.user_role
                           when 'professional' then 'professional'::public.user_role
                           else 'creator'::public.user_role end;
  v_name  text := left(trim(coalesce(v_meta ->> 'full_name', v_meta ->> 'name', '')), 120);
  v_terms text := nullif(left(trim(coalesce(v_meta ->> 'terms_version', '')), 40), '');
  v_company text := left(trim(coalesce(v_meta ->> 'company_name', '')), 160);
begin
  if public.contains_blocked_terms(v_name) then v_name := ''; end if;
  if public.contains_blocked_terms(v_company) then v_company := ''; end if;

  insert into public.profiles (id, role, full_name, avatar_url, terms_version, terms_accepted_at)
  values (new.id, v_role, v_name, v_meta ->> 'avatar_url', v_terms,
          case when v_terms is null then null else now() end);

  if v_role = 'brand' then
    insert into public.brand_profiles (id, company_name)
    values (new.id, left(coalesce(nullif(v_company, ''),
                                  nullif(v_name, ''),
                                  nullif(split_part(new.email, '@', 1), ''),
                                  'My brand'), 160));
  elsif v_role = 'professional' then
    insert into public.service_profiles (id) values (new.id);
  else
    insert into public.creator_profiles (id) values (new.id);
  end if;

  return new;
end;
$$;

-- What members see when searching for services.
create view public.service_directory
with (security_invoker = true) as
select
  s.id,
  p.full_name,
  p.avatar_url,
  p.role,
  coalesce(bp.company_name, p.full_name) as display_name,
  s.headline,
  s.bio,
  s.professions,
  s.experience_years,
  s.cities,
  s.languages,
  s.rate_from,
  s.available,
  s.remote_ok,
  s.portfolio_links,
  -- Verified when they've connected Instagram through Shor.
  coalesce(sa.verified, bp.instagram_verified, false) as instagram_verified,
  coalesce(sa.handle, bp.instagram_handle) as instagram_handle,
  coalesce(sa.followers, bp.instagram_followers) as instagram_followers,
  (select min(k.price) from public.service_packages k where k.provider_id = s.id) as min_package_price,
  (select count(*) from public.service_packages k where k.provider_id = s.id)::integer as package_count,
  rs.average as rating_average,
  coalesce(rs.count, 0) as rating_count,
  s.updated_at
from public.service_profiles s
join public.profiles p on p.id = s.id
left join public.brand_profiles bp on bp.id = s.id
left join public.social_accounts sa on sa.creator_id = s.id and sa.platform = 'instagram'
left join lateral public.rating_summary(s.id) rs on true
where s.listed;

grant select on public.service_directory to authenticated;

-------------------------------------------------------------------------------
-- Direct messages between any two members
-------------------------------------------------------------------------------

create table public.dm_threads (
  id               uuid primary key default gen_random_uuid(),
  -- Stored in a fixed order so each pair has one thread.
  user_a           uuid not null references public.profiles (id) on delete cascade,
  user_b           uuid not null references public.profiles (id) on delete cascade,
  created_at       timestamptz not null default now(),
  last_message_at  timestamptz,
  check (user_a < user_b),
  unique (user_a, user_b)
);

create index dm_threads_b_idx on public.dm_threads (user_b, last_message_at desc);

create table public.dm_messages (
  id          uuid primary key default gen_random_uuid(),
  thread_id   uuid not null references public.dm_threads (id) on delete cascade,
  sender_id   uuid references public.profiles (id) on delete set null,
  body        text not null check (char_length(trim(body)) between 1 and 4000),
  created_at  timestamptz not null default now(),
  read_at     timestamptz
);

create index dm_messages_thread_idx on public.dm_messages (thread_id, created_at);

revoke all on public.dm_threads, public.dm_messages from anon, authenticated;
grant select on public.dm_threads, public.dm_messages to authenticated;
grant insert (thread_id, body) on public.dm_messages to authenticated;
grant update (read_at) on public.dm_messages to authenticated;

alter table public.dm_threads enable row level security;
alter table public.dm_messages enable row level security;

create policy "members see their own threads"
  on public.dm_threads for select to authenticated
  using ((select auth.uid()) in (user_a, user_b));
create policy "members read messages in their threads"
  on public.dm_messages for select to authenticated
  using (exists (select 1 from public.dm_threads t
                  where t.id = thread_id and (select auth.uid()) in (t.user_a, t.user_b)));
create policy "members write in their threads"
  on public.dm_messages for insert to authenticated
  with check (exists (select 1 from public.dm_threads t
                       where t.id = thread_id and (select auth.uid()) in (t.user_a, t.user_b)));
create policy "recipients mark messages read"
  on public.dm_messages for update to authenticated
  using (sender_id <> (select auth.uid())
         and exists (select 1 from public.dm_threads t
                      where t.id = thread_id and (select auth.uid()) in (t.user_a, t.user_b)))
  with check (true);

-- Opens (or finds) the thread with another member. Returns its ID.
create function public.open_dm(p_other uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me  uuid := auth.uid();
  v_a   uuid;
  v_b   uuid;
  v_id  uuid;
begin
  if v_me is null then
    raise exception 'Please log in first.' using errcode = '42501';
  end if;
  if p_other is null or p_other = v_me then
    raise exception 'You can''t message yourself.' using errcode = '22023';
  end if;
  if not exists (select 1 from public.profiles where id = p_other) then
    raise exception 'That account no longer exists.' using errcode = '22023';
  end if;
  if public.is_blocked_between(v_me, p_other) then
    raise exception 'You can''t message this account.' using errcode = '42501';
  end if;
  v_a := least(v_me, p_other);
  v_b := greatest(v_me, p_other);
  insert into public.dm_threads (user_a, user_b) values (v_a, v_b)
  on conflict (user_a, user_b) do nothing;
  select id into v_id from public.dm_threads where user_a = v_a and user_b = v_b;
  return v_id;
end;
$$;

-- Sender is always the signed-in member; blocked pairs and banned words
-- are refused; the thread's last activity and the recipient's
-- notification are kept up to date.
create function public.dm_messages_before_insert()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_thread public.dm_threads;
  v_other  uuid;
begin
  if auth.uid() is not null then
    new.sender_id := auth.uid();
  end if;
  new.body := trim(new.body);
  new.read_at := null;
  new.created_at := now();
  select * into v_thread from public.dm_threads where id = new.thread_id;
  v_other := case when new.sender_id = v_thread.user_a then v_thread.user_b else v_thread.user_a end;
  if public.is_blocked_between(new.sender_id, v_other) then
    raise exception 'You can''t message this account.' using errcode = '42501';
  end if;
  if public.contains_blocked_terms(new.body) then
    raise exception 'Your message contains words that aren''t allowed on Shor.' using errcode = '22023';
  end if;
  return new;
end;
$$;

create trigger dm_messages_before_insert before insert on public.dm_messages
  for each row execute function public.dm_messages_before_insert();

alter table public.notifications
  add column dm_thread_id uuid references public.dm_threads (id) on delete cascade;

create function public.dm_messages_after_insert()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_thread    public.dm_threads;
  v_recipient uuid;
  v_title     text;
begin
  select * into v_thread from public.dm_threads where id = new.thread_id;
  update public.dm_threads set last_message_at = new.created_at where id = new.thread_id;
  v_recipient := case when new.sender_id = v_thread.user_a then v_thread.user_b else v_thread.user_a end;
  v_title := 'New message from ' || public.display_name(new.sender_id);
  update public.notifications
     set body = left(new.body, 200), created_at = now(), title = v_title
   where user_id = v_recipient and dm_thread_id = new.thread_id
     and kind = 'dm' and read_at is null;
  if not found and v_recipient is not null
     and not public.is_blocked_between(v_recipient, new.sender_id) then
    insert into public.notifications (user_id, actor_id, kind, title, body, dm_thread_id)
    values (v_recipient, new.sender_id, 'dm', left(v_title, 300), left(new.body, 200), new.thread_id);
  end if;
  return null;
end;
$$;

create trigger dm_messages_after_insert after insert on public.dm_messages
  for each row execute function public.dm_messages_after_insert();

-- Reading a thread clears its message notification.
create function public.dm_messages_read()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.notifications set read_at = now()
   where dm_thread_id = new.thread_id and kind = 'dm' and read_at is null
     and user_id = (select auth.uid());
  return null;
end;
$$;

create trigger dm_messages_read after update of read_at on public.dm_messages
  for each row when (new.read_at is not null and old.read_at is null)
  execute function public.dm_messages_read();

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.dm_messages;
  end if;
end $$;

-------------------------------------------------------------------------------
-- Reporting direct messages (App Store guideline 1.2)
-------------------------------------------------------------------------------

create or replace function public.content_reports_before_insert()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid      uuid := auth.uid();
  v_snapshot text;
  v_user     uuid;
begin
  if v_uid is not null then
    new.reporter_id := v_uid;
  end if;
  new.status := 'open';
  new.reviewed_at := null;
  new.resolution_note := null;

  case new.target_type::text
    when 'message' then
      select m.body, m.sender_id into v_snapshot, v_user
        from public.messages m
        join public.conversations c on c.id = m.conversation_id
       where m.id = new.target_id and new.reporter_id in (c.brand_id, c.creator_id);
    when 'direct_message' then
      select m.body, m.sender_id into v_snapshot, v_user
        from public.dm_messages m
        join public.dm_threads t on t.id = m.thread_id
       where m.id = new.target_id and new.reporter_id in (t.user_a, t.user_b);
    when 'campaign' then
      select concat_ws(E'\n\n', c.title, c.description, c.guidelines, c.product_details), c.brand_id
        into v_snapshot, v_user
        from public.campaigns c
       where c.id = new.target_id;
    when 'collaboration' then
      select co.pitch,
             case when new.reporter_id = co.brand_id then co.creator_id else co.brand_id end
        into v_snapshot, v_user
        from public.collaborations co
       where co.id = new.target_id and new.reporter_id in (co.brand_id, co.creator_id);
    when 'user' then
      select concat_ws(E'\n\n', p.full_name, cp.handle, cp.bio, bp.company_name, bp.description,
                       sp.headline, sp.bio), p.id
        into v_snapshot, v_user
        from public.profiles p
        left join public.creator_profiles cp on cp.id = p.id
        left join public.brand_profiles bp on bp.id = p.id
        left join public.service_profiles sp on sp.id = p.id
       where p.id = new.target_id;
    when 'review' then
      select concat_ws(E'\n\n', r.rating || ' stars', r.comment), r.reviewer_id
        into v_snapshot, v_user
        from public.reviews r
       where r.id = new.target_id
         and public.review_published(r);
    else
      null;
  end case;

  if v_user is null then
    raise exception 'That content is no longer available.' using errcode = '22023';
  end if;
  if v_user = new.reporter_id then
    raise exception 'You can’t report yourself.' using errcode = '22023';
  end if;
  new.reported_user_id := v_user;
  new.content_snapshot := left(v_snapshot, 4000);
  return new;
end;
$$;

revoke execute on function public.dm_messages_before_insert(), public.dm_messages_after_insert(),
                           public.dm_messages_read(), public.service_packages_limit()
  from public, anon, authenticated;
grant execute on function public.open_dm(uuid) to authenticated;
