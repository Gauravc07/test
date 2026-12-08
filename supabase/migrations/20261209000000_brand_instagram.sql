-- Brands can connect their Instagram account too. They get the same
-- private Insights dashboard, and their verified handle and follower count
-- show to creators on campaigns.
--
-- The Instagram tables keep their column name creator_id, but it now holds
-- the account owner: a creator or a brand (any profile).

alter table public.instagram_accounts
  drop constraint instagram_accounts_creator_id_fkey,
  add constraint instagram_accounts_creator_id_fkey
    foreign key (creator_id) references public.profiles (id) on delete cascade;

alter table public.instagram_oauth_states
  drop constraint instagram_oauth_states_creator_id_fkey,
  add constraint instagram_oauth_states_creator_id_fkey
    foreign key (creator_id) references public.profiles (id) on delete cascade;

comment on column public.instagram_accounts.creator_id is
  'Owner of the connection: a creator or a brand profile.';

-- Public numbers creators see about a brand. Only the sync writes these:
-- brand_profiles has column-level grants, and these columns aren't in them.
alter table public.brand_profiles
  add column instagram_handle    text,
  add column instagram_followers integer,
  add column instagram_verified  boolean not null default false;

-- Disconnecting (or Meta's deletion callback) clears a brand's public
-- Instagram details along with the creator stats it already cleared.
create or replace function public.instagram_account_removed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.creator_stats where creator_id = old.creator_id;
  update public.brand_profiles
     set instagram_handle = null, instagram_followers = null, instagram_verified = false
   where id = old.creator_id;
  return old;
end;
$$;
