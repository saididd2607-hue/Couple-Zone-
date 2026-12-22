-- =============================================================================
-- COUPLE ZONE - complete Supabase schema, Row Level Security and RPC functions
-- Run once in the Supabase SQL editor (or `supabase db push`). Idempotent where
-- practical. Never put the service-role key in the app; the app only uses the
-- anon key and everything below is enforced server-side.
-- =============================================================================

-- ---------------------------------------------------------------------------
-- 0. Helpers
-- ---------------------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end $$;

create or replace function public.safe_uuid(p text)
returns uuid language plpgsql immutable as $$
begin
  return p::uuid;
exception when others then
  return null;
end $$;

-- ---------------------------------------------------------------------------
-- 1. Tables
-- ---------------------------------------------------------------------------

-- profiles --------------------------------------------------------------------
create table if not exists public.profiles (
  id                  uuid primary key references auth.users(id) on delete cascade,
  display_name        text not null default '' check (char_length(display_name) <= 60),
  avatar_path         text,
  birthday            date check (birthday is null or birthday > date '1900-01-01'),
  relationship_status text check (relationship_status is null or relationship_status in
                        ('dating','engaged','married','long_distance','other')),
  anniversary         date check (anniversary is null or anniversary > date '1900-01-01'),
  bio                 text check (bio is null or char_length(bio) <= 280),
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now()
);
drop trigger if exists trg_profiles_updated on public.profiles;
create trigger trg_profiles_updated before update on public.profiles
  for each row execute function public.set_updated_at();

-- app_admins (who may administer content) ------------------------------------
create table if not exists public.app_admins (
  user_id    uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

-- couples ---------------------------------------------------------------------
create table if not exists public.couples (
  id              uuid primary key default gen_random_uuid(),
  name            text not null default '' check (char_length(name) <= 60),
  status          text not null default 'active' check (status in ('active','disconnected')),
  anniversary     date,
  created_by      uuid not null references public.profiles(id) on delete cascade,
  created_at      timestamptz not null default now(),
  disconnected_at timestamptz
);

-- couple_members --------------------------------------------------------------
create table if not exists public.couple_members (
  couple_id uuid not null references public.couples(id) on delete cascade,
  user_id   uuid not null references public.profiles(id) on delete cascade,
  role      text not null default 'partner' check (role in ('owner','partner')),
  status    text not null default 'active' check (status in ('active','left')),
  joined_at timestamptz not null default now(),
  left_at   timestamptz,
  primary key (couple_id, user_id)
);
-- A user can be in at most ONE active couple.
create unique index if not exists uq_one_active_couple_per_user
  on public.couple_members (user_id) where status = 'active';
create index if not exists idx_couple_members_couple on public.couple_members (couple_id) where status = 'active';

-- couple_invites --------------------------------------------------------------
create table if not exists public.couple_invites (
  id           uuid primary key default gen_random_uuid(),
  couple_id    uuid not null references public.couples(id) on delete cascade,
  code         text not null unique check (code ~ '^[A-HJ-NP-Z2-9]{8}$'),
  invited_by   uuid not null references public.profiles(id) on delete cascade,
  status       text not null default 'pending'
                 check (status in ('pending','accepted','rejected','revoked','expired')),
  expires_at   timestamptz not null default (now() + interval '7 days'),
  responded_by uuid references public.profiles(id) on delete set null,
  responded_at timestamptz,
  created_at   timestamptz not null default now()
);
create unique index if not exists uq_one_pending_invite_per_couple
  on public.couple_invites (couple_id) where status = 'pending';

-- invite_attempts (brute-force protection for invite codes) -------------------
create table if not exists public.invite_attempts (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
create index if not exists idx_invite_attempts_user on public.invite_attempts (user_id, created_at desc);

-- categories ------------------------------------------------------------------
create table if not exists public.categories (
  id         uuid primary key default gen_random_uuid(),
  slug       text not null unique check (slug ~ '^[a-z0-9_]+$'),
  name_en    text not null,
  name_sw    text not null,
  icon       text not null default 'favorite',
  color      text not null default '#8E3B5A' check (color ~ '^#[0-9A-Fa-f]{6}$'),
  image_path text,
  sort_order int  not null default 0,
  is_active  boolean not null default true
);

-- activities ------------------------------------------------------------------
create table if not exists public.activities (
  id               uuid primary key default gen_random_uuid(),
  slug             text unique,
  category_id      uuid not null references public.categories(id) on delete restrict,
  title_en         text not null check (char_length(title_en) between 1 and 160),
  title_sw         text not null check (char_length(title_sw) between 1 and 160),
  description_en   text not null,
  description_sw   text not null,
  instructions_en  text not null default '',
  instructions_sw  text not null default '',
  duration_minutes int  not null default 15 check (duration_minutes between 1 and 1440),
  difficulty       smallint check (difficulty is null or difficulty between 1 and 3),
  image_path       text,
  is_active        boolean not null default true,
  created_by       uuid references auth.users(id) on delete set null,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);
create index if not exists idx_activities_category on public.activities (category_id) where is_active;
create index if not exists idx_activities_search on public.activities
  using gin (to_tsvector('simple', title_en || ' ' || title_sw || ' ' || description_en || ' ' || description_sw));
drop trigger if exists trg_activities_updated on public.activities;
create trigger trg_activities_updated before update on public.activities
  for each row execute function public.set_updated_at();

-- games (content bank for couple games) --------------------------------------
create table if not exists public.games (
  id         uuid primary key default gen_random_uuid(),
  slug       text unique,
  game_type  text not null check (game_type in
               ('would_you_rather','truth','dare','who_knows','guess_my_answer','romantic_question')),
  text_en    text not null,
  text_sw    text not null,
  options    jsonb check (options is null or jsonb_typeof(options) = 'array'),
  is_active  boolean not null default true,
  created_at timestamptz not null default now()
);
create index if not exists idx_games_type on public.games (game_type) where is_active;

-- completed_activities --------------------------------------------------------
create table if not exists public.completed_activities (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references public.profiles(id) on delete cascade,
  couple_id    uuid references public.couples(id) on delete set null,
  activity_id  uuid not null references public.activities(id) on delete cascade,
  completed_at timestamptz not null default now(),
  note         text check (note is null or char_length(note) <= 500),
  rating       smallint check (rating is null or rating between 1 and 5)
);
create index if not exists idx_completed_user on public.completed_activities (user_id, completed_at desc);
create index if not exists idx_completed_couple on public.completed_activities (couple_id, completed_at desc);
create index if not exists idx_completed_activity on public.completed_activities (activity_id);

-- favorites -------------------------------------------------------------------
create table if not exists public.favorites (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  activity_id uuid references public.activities(id) on delete cascade,
  game_id     uuid references public.games(id) on delete cascade,
  created_at  timestamptz not null default now(),
  check ((activity_id is not null)::int + (game_id is not null)::int = 1)
);
create unique index if not exists uq_fav_activity on public.favorites (user_id, activity_id) where activity_id is not null;
create unique index if not exists uq_fav_game on public.favorites (user_id, game_id) where game_id is not null;

-- memories --------------------------------------------------------------------
create table if not exists public.memories (
  id          uuid primary key default gen_random_uuid(),
  couple_id   uuid not null references public.couples(id) on delete cascade,
  created_by  uuid not null references public.profiles(id) on delete cascade,
  title       text not null check (char_length(title) between 1 and 120),
  caption     text check (caption is null or char_length(caption) <= 2000),
  memory_date date not null default current_date,
  media_path  text,
  is_favorite boolean not null default false,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index if not exists idx_memories_couple_date on public.memories (couple_id, memory_date desc);
drop trigger if exists trg_memories_updated on public.memories;
create trigger trg_memories_updated before update on public.memories
  for each row execute function public.set_updated_at();

-- game_sessions / game_answers (two-partner games) ---------------------------
create table if not exists public.game_sessions (
  id            uuid primary key default gen_random_uuid(),
  couple_id     uuid not null references public.couples(id) on delete cascade,
  game_type     text not null check (game_type in
                  ('would_you_rather','truth_or_dare','who_knows','guess_my_answer',
                   'romantic_questions','memory_challenge')),
  created_by    uuid not null references public.profiles(id) on delete cascade,
  status        text not null default 'active' check (status in ('active','finished','abandoned')),
  rounds        jsonb not null default '[]'::jsonb check (jsonb_typeof(rounds) = 'array'),
  current_round int  not null default 0 check (current_round >= 0),
  meta          jsonb not null default '{}'::jsonb,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create index if not exists idx_game_sessions_couple on public.game_sessions (couple_id, created_at desc);
drop trigger if exists trg_game_sessions_updated on public.game_sessions;
create trigger trg_game_sessions_updated before update on public.game_sessions
  for each row execute function public.set_updated_at();

create table if not exists public.game_answers (
  id          uuid primary key default gen_random_uuid(),
  session_id  uuid not null references public.game_sessions(id) on delete cascade,
  round_index int  not null check (round_index >= 0),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  kind        text not null check (kind in ('answer','guess','pick','verdict','done')),
  value       text not null default '' check (char_length(value) <= 1000),
  created_at  timestamptz not null default now(),
  unique (session_id, round_index, user_id, kind)
);
create index if not exists idx_game_answers_session on public.game_answers (session_id, round_index);

-- notifications ---------------------------------------------------------------
create table if not exists public.notifications (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references public.profiles(id) on delete cascade,
  type       text not null check (type in
               ('partner_activity','partner_memory','partner_joined','invite_rejected',
                'invite_accepted','partner_disconnected','game_invite','system')),
  title      text,
  body       text,
  data       jsonb not null default '{}'::jsonb,
  is_read    boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists idx_notifications_user on public.notifications (user_id, created_at desc);
create index if not exists idx_notifications_unread on public.notifications (user_id) where not is_read;

-- user_settings ---------------------------------------------------------------
create table if not exists public.user_settings (
  user_id          uuid primary key references public.profiles(id) on delete cascade,
  language         text not null default 'en' check (language in ('en','sw')),
  theme            text not null default 'system' check (theme in ('system','light','dark')),
  notify_daily     boolean not null default true,
  daily_time       time not null default '20:00',
  notify_partner   boolean not null default true,
  notify_invites   boolean not null default true,
  updated_at       timestamptz not null default now()
);
drop trigger if exists trg_user_settings_updated on public.user_settings;
create trigger trg_user_settings_updated before update on public.user_settings
  for each row execute function public.set_updated_at();

-- reports (user-reported content) --------------------------------------------
create table if not exists public.reports (
  id          uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  activity_id uuid references public.activities(id) on delete cascade,
  game_id     uuid references public.games(id) on delete cascade,
  reason      text not null check (reason in ('inappropriate','wrong_translation','inaccurate','other')),
  details     text check (details is null or char_length(details) <= 1000),
  status      text not null default 'open' check (status in ('open','resolved','dismissed')),
  resolved_by uuid references public.profiles(id) on delete set null,
  resolved_at timestamptz,
  created_at  timestamptz not null default now(),
  check ((activity_id is not null)::int + (game_id is not null)::int = 1)
);
create index if not exists idx_reports_status on public.reports (status, created_at desc);

-- ---------------------------------------------------------------------------
-- 2. Security-definer helper functions (used by policies; bypass RLS safely)
-- ---------------------------------------------------------------------------
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.app_admins where user_id = auth.uid());
$$;

create or replace function public.current_couple_id()
returns uuid language sql stable security definer set search_path = public as $$
  select cm.couple_id from public.couple_members cm
  join public.couples c on c.id = cm.couple_id and c.status = 'active'
  where cm.user_id = auth.uid() and cm.status = 'active'
  limit 1;
$$;

create or replace function public.is_couple_member(p_couple uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.couple_members cm
    join public.couples c on c.id = cm.couple_id and c.status = 'active'
    where cm.couple_id = p_couple and cm.user_id = auth.uid() and cm.status = 'active');
$$;

create or replace function public.shares_couple_with(p_user uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select p_user = auth.uid() or exists (
    select 1 from public.couple_members a
    join public.couple_members b on b.couple_id = a.couple_id and b.status = 'active'
    join public.couples c on c.id = a.couple_id and c.status = 'active'
    where a.user_id = auth.uid() and a.status = 'active' and b.user_id = p_user);
$$;

create or replace function public.is_session_member(p_session uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.game_sessions s
                 where s.id = p_session and public.is_couple_member(s.couple_id));
$$;

create or replace function public.has_answered_round(p_session uuid, p_round int)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.game_answers a
                 where a.session_id = p_session and a.round_index = p_round
                   and a.user_id = auth.uid() and a.kind in ('answer','guess'));
$$;

-- ---------------------------------------------------------------------------
-- 3. Triggers: new user bootstrap, member limit, notifications
-- ---------------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_name text;
begin
  v_name := left(coalesce(nullif(new.raw_user_meta_data->>'display_name',''),
                          nullif(new.raw_user_meta_data->>'full_name',''),
                          nullif(new.raw_user_meta_data->>'name',''),
                          split_part(coalesce(new.email,''),'@',1)), 60);
  insert into public.profiles (id, display_name) values (new.id, coalesce(v_name,''))
    on conflict (id) do nothing;
  insert into public.user_settings (user_id) values (new.id) on conflict (user_id) do nothing;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.enforce_max_two_members()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'active' and (
       select count(*) from public.couple_members
       where couple_id = new.couple_id and status = 'active' and user_id <> new.user_id) >= 2 then
    raise exception 'A couple space can only have two members' using errcode = 'P0001';
  end if;
  return new;
end $$;
drop trigger if exists trg_max_two_members on public.couple_members;
create trigger trg_max_two_members before insert or update of status on public.couple_members
  for each row execute function public.enforce_max_two_members();

create or replace function public.partner_of(p_user uuid, p_couple uuid)
returns uuid language sql stable security definer set search_path = public as $$
  select user_id from public.couple_members
  where couple_id = p_couple and status = 'active' and user_id <> p_user limit 1;
$$;

create or replace function public.display_name_of(p_user uuid)
returns text language sql stable security definer set search_path = public as $$
  select coalesce(nullif(display_name,''), 'Your partner') from public.profiles where id = p_user;
$$;

create or replace function public.notify_partner_activity()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_partner uuid; v_title_en text; v_title_sw text;
begin
  if new.couple_id is null then return new; end if;
  v_partner := public.partner_of(new.user_id, new.couple_id);
  if v_partner is null then return new; end if;
  select title_en, title_sw into v_title_en, v_title_sw from public.activities where id = new.activity_id;
  insert into public.notifications (user_id, type, data)
  values (v_partner, 'partner_activity', jsonb_build_object(
    'actor', public.display_name_of(new.user_id), 'activity_id', new.activity_id,
    'title_en', v_title_en, 'title_sw', v_title_sw));
  return new;
end $$;
drop trigger if exists trg_notify_activity on public.completed_activities;
create trigger trg_notify_activity after insert on public.completed_activities
  for each row execute function public.notify_partner_activity();

create or replace function public.notify_partner_memory()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_partner uuid;
begin
  v_partner := public.partner_of(new.created_by, new.couple_id);
  if v_partner is null then return new; end if;
  insert into public.notifications (user_id, type, data)
  values (v_partner, 'partner_memory', jsonb_build_object(
    'actor', public.display_name_of(new.created_by), 'memory_id', new.id, 'title', new.title));
  return new;
end $$;
drop trigger if exists trg_notify_memory on public.memories;
create trigger trg_notify_memory after insert on public.memories
  for each row execute function public.notify_partner_memory();

create or replace function public.notify_game_session()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_partner uuid;
begin
  v_partner := public.partner_of(new.created_by, new.couple_id);
  if v_partner is null or new.game_type = 'memory_challenge' then return new; end if;
  insert into public.notifications (user_id, type, data)
  values (v_partner, 'game_invite', jsonb_build_object(
    'actor', public.display_name_of(new.created_by), 'session_id', new.id, 'game_type', new.game_type));
  return new;
end $$;
drop trigger if exists trg_notify_game on public.game_sessions;
create trigger trg_notify_game after insert on public.game_sessions
  for each row execute function public.notify_game_session();

-- ---------------------------------------------------------------------------
-- 4. Row Level Security
-- ---------------------------------------------------------------------------
alter table public.profiles             enable row level security;
alter table public.app_admins           enable row level security;
alter table public.couples              enable row level security;
alter table public.couple_members       enable row level security;
alter table public.couple_invites       enable row level security;
alter table public.invite_attempts      enable row level security;
alter table public.categories           enable row level security;
alter table public.activities           enable row level security;
alter table public.games                enable row level security;
alter table public.completed_activities enable row level security;
alter table public.favorites            enable row level security;
alter table public.memories             enable row level security;
alter table public.game_sessions        enable row level security;
alter table public.game_answers         enable row level security;
alter table public.notifications        enable row level security;
alter table public.user_settings        enable row level security;
alter table public.reports              enable row level security;

-- Drop old policies so the script can be re-run.
do $$
declare r record;
begin
  for r in select schemaname, tablename, policyname from pg_policies where schemaname = 'public' loop
    execute format('drop policy if exists %I on %I.%I', r.policyname, r.schemaname, r.tablename);
  end loop;
end $$;

-- profiles: see yourself and your current partner; edit only yourself.
create policy profiles_select on public.profiles for select to authenticated
  using (public.shares_couple_with(id) or public.is_admin());
create policy profiles_insert on public.profiles for insert to authenticated
  with check (id = auth.uid());
create policy profiles_update on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

-- app_admins: you may only learn whether YOU are an admin. No client writes.
create policy admins_select_self on public.app_admins for select to authenticated
  using (user_id = auth.uid());

-- couples: members read/update their active couple. Creation goes through RPC only.
create policy couples_select on public.couples for select to authenticated
  using (public.is_couple_member(id) or public.is_admin());
create policy couples_update on public.couples for update to authenticated
  using (public.is_couple_member(id)) with check (public.is_couple_member(id));

-- couple_members: read members of your couple (and your own history). No client writes.
create policy members_select on public.couple_members for select to authenticated
  using (user_id = auth.uid() or public.is_couple_member(couple_id));

-- couple_invites: members of the couple can see their invites. All changes via RPC.
create policy invites_select on public.couple_invites for select to authenticated
  using (public.is_couple_member(couple_id));

-- invite_attempts: no client access at all (RPC only).

-- categories / activities / games: any signed-in user reads active rows; admins manage.
create policy categories_select on public.categories for select to authenticated
  using (is_active or public.is_admin());
create policy categories_admin on public.categories for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

create policy activities_select on public.activities for select to authenticated
  using (is_active or public.is_admin());
create policy activities_admin on public.activities for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

create policy games_select on public.games for select to authenticated
  using (is_active or public.is_admin());
create policy games_admin on public.games for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- completed_activities
create policy completed_select on public.completed_activities for select to authenticated
  using (user_id = auth.uid() or (couple_id is not null and public.is_couple_member(couple_id)));
create policy completed_insert on public.completed_activities for insert to authenticated
  with check (user_id = auth.uid() and (couple_id is null or public.is_couple_member(couple_id)));
create policy completed_update on public.completed_activities for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy completed_delete on public.completed_activities for delete to authenticated
  using (user_id = auth.uid());

-- favorites: strictly personal
create policy favorites_all on public.favorites for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- memories: only active members of the couple (creators keep access to their own after a disconnect)
create policy memories_select on public.memories for select to authenticated
  using (public.is_couple_member(couple_id) or created_by = auth.uid());
create policy memories_insert on public.memories for insert to authenticated
  with check (created_by = auth.uid() and public.is_couple_member(couple_id));
create policy memories_update on public.memories for update to authenticated
  using (public.is_couple_member(couple_id)) with check (public.is_couple_member(couple_id));
create policy memories_delete on public.memories for delete to authenticated
  using (created_by = auth.uid());

-- game_sessions / game_answers
create policy sessions_select on public.game_sessions for select to authenticated
  using (public.is_couple_member(couple_id));
create policy sessions_insert on public.game_sessions for insert to authenticated
  with check (created_by = auth.uid() and public.is_couple_member(couple_id));
create policy sessions_update on public.game_sessions for update to authenticated
  using (public.is_couple_member(couple_id)) with check (public.is_couple_member(couple_id));

-- A partner's answer stays hidden until you have submitted yours for the same round
-- (so neither partner can peek). Turn-based picks/verdicts are public to the couple.
create policy answers_select on public.game_answers for select to authenticated
  using (public.is_session_member(session_id) and (
           user_id = auth.uid()
           or kind in ('pick','done','verdict')
           or public.has_answered_round(session_id, round_index)));
create policy answers_insert on public.game_answers for insert to authenticated
  with check (user_id = auth.uid() and public.is_session_member(session_id));

-- notifications: read/update/delete own; inserts only by server-side triggers.
create policy notifications_select on public.notifications for select to authenticated
  using (user_id = auth.uid());
create policy notifications_update on public.notifications for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy notifications_delete on public.notifications for delete to authenticated
  using (user_id = auth.uid());

-- user_settings
create policy settings_all on public.user_settings for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- reports
create policy reports_insert on public.reports for insert to authenticated
  with check (reporter_id = auth.uid() and status = 'open');
create policy reports_select on public.reports for select to authenticated
  using (reporter_id = auth.uid() or public.is_admin());
create policy reports_admin_update on public.reports for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
create policy reports_admin_delete on public.reports for delete to authenticated
  using (public.is_admin());

-- ---------------------------------------------------------------------------
-- 5. Table privileges (RLS is the real gate; this removes anon entirely)
-- ---------------------------------------------------------------------------
revoke all on all tables in schema public from anon;
revoke all on all tables in schema public from authenticated;
grant select, insert, update on public.profiles to authenticated;
grant select on public.app_admins to authenticated;
grant select, update on public.couples to authenticated;
grant select on public.couple_members, public.couple_invites to authenticated;
grant select, insert, update, delete on public.categories, public.activities, public.games to authenticated;
grant select, insert, update, delete on public.completed_activities to authenticated;
grant select, insert, delete on public.favorites to authenticated;
grant select, insert, update, delete on public.memories to authenticated;
grant select, insert, update on public.game_sessions to authenticated;
grant select, insert on public.game_answers to authenticated;
grant select, update, delete on public.notifications to authenticated;
grant select, insert, update on public.user_settings to authenticated;
grant select, insert, update, delete on public.reports to authenticated;
-- Column-level hardening: members may rename the couple / set anniversary only.
revoke update on public.couples from authenticated;
grant update (name, anniversary) on public.couples to authenticated;
revoke update on public.profiles from authenticated;
grant update (display_name, avatar_path, birthday, relationship_status, anniversary, bio) on public.profiles to authenticated;
revoke update on public.memories from authenticated;
grant update (title, caption, memory_date, media_path, is_favorite) on public.memories to authenticated;
revoke update on public.game_sessions from authenticated;
grant update (status, current_round, meta) on public.game_sessions to authenticated;
revoke update on public.reports from authenticated;
grant update (status, resolved_by, resolved_at) on public.reports to authenticated;
revoke update on public.notifications from authenticated;
grant update (is_read) on public.notifications to authenticated;

-- ---------------------------------------------------------------------------
-- 6. RPC functions (the only way to create couples / invites / join)
-- ---------------------------------------------------------------------------
create or replace function public.create_couple(p_name text default '')
returns public.couples language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_couple public.couples;
begin
  if v_uid is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  if public.current_couple_id() is not null then
    raise exception 'You already belong to a couple space' using errcode = 'P0001';
  end if;
  insert into public.profiles (id) values (v_uid) on conflict (id) do nothing;
  insert into public.couples (name, created_by) values (left(coalesce(p_name,''), 60), v_uid)
    returning * into v_couple;
  insert into public.couple_members (couple_id, user_id, role) values (v_couple.id, v_uid, 'owner');
  return v_couple;
end $$;

create or replace function public.create_invite()
returns public.couple_invites language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid(); v_couple uuid; v_invite public.couple_invites;
  v_alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; v_code text; i int;
begin
  if v_uid is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  v_couple := public.current_couple_id();
  if v_couple is null then raise exception 'Create a couple space first' using errcode = 'P0001'; end if;
  perform 1 from public.couples where id = v_couple for update;
  if (select count(*) from public.couple_members where couple_id = v_couple and status = 'active') >= 2 then
    raise exception 'Your couple space is already complete' using errcode = 'P0001';
  end if;
  update public.couple_invites set status = 'revoked', responded_at = now()
    where couple_id = v_couple and status = 'pending';
  loop
    v_code := '';
    for i in 1..8 loop
      v_code := v_code || substr(v_alphabet, 1 + floor(random() * length(v_alphabet))::int, 1);
    end loop;
    exit when not exists (select 1 from public.couple_invites where code = v_code);
  end loop;
  insert into public.couple_invites (couple_id, code, invited_by)
    values (v_couple, v_code, v_uid) returning * into v_invite;
  return v_invite;
end $$;

create or replace function public.revoke_invite()
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.couple_invites set status = 'revoked', responded_at = now()
   where couple_id = public.current_couple_id() and status = 'pending';
end $$;

-- Internal: validates throttle + code and returns the invite row (locked).
create or replace function public._lookup_invite(p_code text, p_lock boolean)
returns public.couple_invites language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_code text := upper(btrim(coalesce(p_code,''))); v_invite public.couple_invites;
begin
  if v_uid is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  delete from public.invite_attempts where created_at < now() - interval '1 day';
  if (select count(*) from public.invite_attempts where user_id = v_uid and created_at > now() - interval '1 hour') >= 15 then
    raise exception 'Too many attempts. Try again later.' using errcode = 'P0001';
  end if;
  insert into public.invite_attempts (user_id) values (v_uid);
  if p_lock then
    select * into v_invite from public.couple_invites where code = v_code for update;
  else
    select * into v_invite from public.couple_invites where code = v_code;
  end if;
  if not found or v_invite.status <> 'pending' then
    raise exception 'Invalid or expired invitation code' using errcode = 'P0001';
  end if;
  if v_invite.expires_at < now() then
    update public.couple_invites set status = 'expired' where id = v_invite.id;
    raise exception 'Invalid or expired invitation code' using errcode = 'P0001';
  end if;
  if v_invite.invited_by = v_uid then
    raise exception 'You cannot accept your own invitation' using errcode = 'P0001';
  end if;
  return v_invite;
end $$;

create or replace function public.preview_invite(p_code text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_invite public.couple_invites;
begin
  v_invite := public._lookup_invite(p_code, false);
  return jsonb_build_object(
    'inviter_name', public.display_name_of(v_invite.invited_by),
    'couple_name', (select name from public.couples where id = v_invite.couple_id),
    'expires_at', v_invite.expires_at);
end $$;

create or replace function public.respond_invite(p_code text, p_accept boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_invite public.couple_invites;
begin
  v_invite := public._lookup_invite(p_code, true);
  if p_accept then
    if public.current_couple_id() is not null then
      raise exception 'Leave your current couple space before joining another' using errcode = 'P0001';
    end if;
    perform 1 from public.couples where id = v_invite.couple_id and status = 'active' for update;
    if not found then raise exception 'Invalid or expired invitation code' using errcode = 'P0001'; end if;
    insert into public.couple_members (couple_id, user_id, role) values (v_invite.couple_id, v_uid, 'partner');
    update public.couple_invites set status = 'accepted', responded_by = v_uid, responded_at = now()
      where id = v_invite.id;
    insert into public.notifications (user_id, type, data)
      values (v_invite.invited_by, 'partner_joined', jsonb_build_object('actor', public.display_name_of(v_uid)));
    return jsonb_build_object('status', 'accepted', 'couple_id', v_invite.couple_id);
  else
    update public.couple_invites set status = 'rejected', responded_by = v_uid, responded_at = now()
      where id = v_invite.id;
    insert into public.notifications (user_id, type, data)
      values (v_invite.invited_by, 'invite_rejected', jsonb_build_object('actor', public.display_name_of(v_uid)));
    return jsonb_build_object('status', 'rejected');
  end if;
end $$;

create or replace function public.leave_couple()
returns void language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_couple uuid; v_partner uuid;
begin
  if v_uid is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  v_couple := public.current_couple_id();
  if v_couple is null then return; end if;
  v_partner := public.partner_of(v_uid, v_couple);
  update public.couple_invites set status = 'revoked', responded_at = now()
    where couple_id = v_couple and status = 'pending';
  update public.couple_members set status = 'left', left_at = now()
    where couple_id = v_couple and status = 'active';
  update public.couples set status = 'disconnected', disconnected_at = now() where id = v_couple;
  if v_partner is not null then
    insert into public.notifications (user_id, type, data)
      values (v_partner, 'partner_disconnected', jsonb_build_object('actor', public.display_name_of(v_uid)));
  end if;
end $$;

create or replace function public.my_progress(p_tz_offset_minutes int default 0)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid(); v_couple uuid; v_today date;
  v_current int := 0; v_longest int := 0; v_by_cat jsonb;
begin
  if v_uid is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  v_couple := public.current_couple_id();
  v_today := ((now() at time zone 'UTC') + make_interval(mins => p_tz_offset_minutes))::date;

  with days as (
    select distinct ((completed_at at time zone 'UTC') + make_interval(mins => p_tz_offset_minutes))::date as d
    from public.completed_activities
    where user_id = v_uid or (v_couple is not null and couple_id = v_couple)
  ), runs as (
    select count(*) as len, max(d) as last_day
    from (select d, d - (row_number() over (order by d))::int as g from days) t
    group by g
  )
  select coalesce(max(len), 0),
         coalesce(max(len) filter (where last_day >= v_today - 1), 0)
    into v_longest, v_current from runs;

  select coalesce(jsonb_object_agg(slug, n), '{}'::jsonb) into v_by_cat from (
    select c.slug, count(*) as n
    from public.completed_activities ca
    join public.activities a on a.id = ca.activity_id
    join public.categories c on c.id = a.category_id
    where ca.user_id = v_uid group by c.slug) x;

  return jsonb_build_object(
    'total_completed', (select count(*) from public.completed_activities where user_id = v_uid),
    'unique_completed', (select count(distinct activity_id) from public.completed_activities where user_id = v_uid),
    'completed_7d', (select count(*) from public.completed_activities
                      where user_id = v_uid and completed_at > now() - interval '7 days'),
    'couple_completed', case when v_couple is null then 0 else
                      (select count(*) from public.completed_activities where couple_id = v_couple) end,
    'current_streak', v_current,
    'longest_streak', v_longest,
    'favorites', (select count(*) from public.favorites where user_id = v_uid),
    'memories', case when v_couple is null then 0 else
                      (select count(*) from public.memories where couple_id = v_couple) end,
    'by_category', v_by_cat);
end $$;

create or replace function public.admin_stats()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Not authorized' using errcode = '42501'; end if;
  return jsonb_build_object(
    'users', (select count(*) from public.profiles),
    'new_users_7d', (select count(*) from public.profiles where created_at > now() - interval '7 days'),
    'active_couples', (select count(*) from public.couples where status = 'active'),
    'activities', (select count(*) from public.activities where is_active),
    'completions', (select count(*) from public.completed_activities),
    'completions_7d', (select count(*) from public.completed_activities where completed_at > now() - interval '7 days'),
    'memories', (select count(*) from public.memories),
    'game_sessions', (select count(*) from public.game_sessions),
    'open_reports', (select count(*) from public.reports where status = 'open'),
    'top_activities', coalesce((select jsonb_agg(jsonb_build_object('title', t, 'n', n)) from (
        select a.title_en as t, count(*) as n from public.completed_activities ca
        join public.activities a on a.id = ca.activity_id group by a.title_en
        order by n desc limit 5) z), '[]'::jsonb));
end $$;

-- Required by Google Play: in-app account deletion. Disconnects the couple first.
create or replace function public.delete_my_account()
returns void language plpgsql security definer set search_path = public, auth as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Not authenticated' using errcode = '28000'; end if;
  perform public.leave_couple();
  delete from auth.users where id = v_uid;   -- cascades to profiles and all personal rows
end $$;

revoke all on function public.create_couple(text), public.create_invite(), public.revoke_invite(),
  public.preview_invite(text), public.respond_invite(text, boolean), public.leave_couple(),
  public.my_progress(int), public.admin_stats(), public.delete_my_account(),
  public._lookup_invite(text, boolean) from public, anon;
grant execute on function public.create_couple(text), public.create_invite(), public.revoke_invite(),
  public.preview_invite(text), public.respond_invite(text, boolean), public.leave_couple(),
  public.my_progress(int), public.admin_stats(), public.delete_my_account() to authenticated;
revoke all on function public.is_admin(), public.current_couple_id(), public.is_couple_member(uuid),
  public.shares_couple_with(uuid), public.is_session_member(uuid), public.has_answered_round(uuid, int),
  public.partner_of(uuid, uuid), public.display_name_of(uuid) from public, anon;
grant execute on function public.is_admin(), public.current_couple_id(), public.is_couple_member(uuid),
  public.shares_couple_with(uuid), public.is_session_member(uuid), public.has_answered_round(uuid, int)
  to authenticated;

-- ---------------------------------------------------------------------------
-- 7. Storage buckets + policies
--    memories      private  path: {couple_id}/{file}
--    avatars       private  path: {user_id}/{file}
--    illustrations public   path: any (only admins can write)
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('memories',      'memories',      false, 10485760, array['image/jpeg','image/png','image/webp']),
  ('avatars',       'avatars',       false, 3145728,  array['image/jpeg','image/png','image/webp']),
  ('illustrations', 'illustrations', true,  5242880,  array['image/jpeg','image/png','image/webp','image/svg+xml'])
on conflict (id) do update set public = excluded.public,
  file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists cz_memories_select on storage.objects;
drop policy if exists cz_memories_insert on storage.objects;
drop policy if exists cz_memories_update on storage.objects;
drop policy if exists cz_memories_delete on storage.objects;
drop policy if exists cz_avatars_select on storage.objects;
drop policy if exists cz_avatars_write on storage.objects;
drop policy if exists cz_illustrations_select on storage.objects;
drop policy if exists cz_illustrations_admin on storage.objects;

create policy cz_memories_select on storage.objects for select to authenticated
  using (bucket_id = 'memories' and (
           public.is_couple_member(public.safe_uuid((storage.foldername(name))[1])) or owner = auth.uid()));
create policy cz_memories_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'memories' and
              public.is_couple_member(public.safe_uuid((storage.foldername(name))[1])));
create policy cz_memories_update on storage.objects for update to authenticated
  using (bucket_id = 'memories' and owner = auth.uid());
create policy cz_memories_delete on storage.objects for delete to authenticated
  using (bucket_id = 'memories' and owner = auth.uid());

create policy cz_avatars_select on storage.objects for select to authenticated
  using (bucket_id = 'avatars' and
         public.shares_couple_with(public.safe_uuid((storage.foldername(name))[1])));
create policy cz_avatars_write on storage.objects for all to authenticated
  using (bucket_id = 'avatars' and public.safe_uuid((storage.foldername(name))[1]) = auth.uid())
  with check (bucket_id = 'avatars' and public.safe_uuid((storage.foldername(name))[1]) = auth.uid());

create policy cz_illustrations_select on storage.objects for select to authenticated, anon
  using (bucket_id = 'illustrations');
create policy cz_illustrations_admin on storage.objects for all to authenticated
  using (bucket_id = 'illustrations' and public.is_admin())
  with check (bucket_id = 'illustrations' and public.is_admin());

-- ---------------------------------------------------------------------------
-- 8. Realtime
-- ---------------------------------------------------------------------------
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    begin alter publication supabase_realtime add table public.notifications; exception when duplicate_object then null; end;
    begin alter publication supabase_realtime add table public.game_sessions;  exception when duplicate_object then null; end;
    begin alter publication supabase_realtime add table public.game_answers;   exception when duplicate_object then null; end;
    begin alter publication supabase_realtime add table public.couple_members; exception when duplicate_object then null; end;
    begin alter publication supabase_realtime add table public.memories;       exception when duplicate_object then null; end;
  end if;
end $$;
