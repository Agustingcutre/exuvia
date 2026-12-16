-- EXUVIA — initial Supabase schema (PREPARED, NOT DEPLOYED).
-- The app is local-first and does not need this to run. This migration defines
-- the shape of optional future sync. Every table is protected by Row Level
-- Security: a user can only ever read or write their own rows.
--
-- Never stored here: Screen Time data from Apple (EXUVIA cannot read it),
-- app names, FamilyActivitySelection tokens, or free-text reflections unless
-- the user explicitly enables reflection sync (column defaults to null).

create extension if not exists "pgcrypto";

-- Profiles -----------------------------------------------------------------
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  time_zone text not null default 'UTC',
  language text not null default 'en' check (language in ('en', 'es')),
  evolution_seed bigint not null,
  daily_self_minutes int not null default 30 check (daily_self_minutes between 5 and 600),
  declared_screen_minutes int check (declared_screen_minutes between 0 and 1440),
  target_screen_minutes int check (target_screen_minutes between 0 and 1440),
  analytics_consent boolean not null default false
);

-- Sessions -------------------------------------------------------------------
create table public.offline_sessions (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  mode text not null check (mode in ('focus','body','social','nature','create','sleep','custom')),
  planned_seconds int not null check (planned_seconds between 300 and 43200),
  started_at timestamptz not null,
  ended_at timestamptz,
  status text not null check (status in ('active','completed','endedEarly','interrupted','cancelled')),
  restriction text not null check (restriction in ('enforced','voluntary','noSelection')),
  reflection text,                         -- only if the user opts in to reflection sync
  updated_at timestamptz not null default now()
);

create table public.activity_sessions (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  activity_id text not null,
  activity_version int not null,
  category text not null,
  started_at timestamptz not null,
  ended_at timestamptz,
  status text not null,
  active_seconds int not null check (active_seconds >= 0),
  offline_session_id uuid references public.offline_sessions (id) on delete set null,
  perceived_effort int check (perceived_effort between 1 and 10),
  updated_at timestamptz not null default now()
);

-- Time Bank source records (idempotent: id = source record id) -------------
create table public.time_intervals (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  start_at timestamptz not null,
  end_at timestamptz not null check (end_at > start_at),
  origin text not null,                    -- offline | activity | ritual
  source text not null check (source in ('measured','declared','estimated')),
  category text,
  with_offline boolean not null default false
);

-- Rituals --------------------------------------------------------------------
create table public.rituals (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  title text not null check (char_length(title) between 1 and 80),
  dimension text not null check (dimension in ('disconnect','body','mind','life')),
  schedule jsonb not null,
  target_minutes int not null check (target_minutes between 1 and 600),
  linked_categories text[] not null default '{}',
  linked_offline_modes text[] not null default '{}',
  paused boolean not null default false,
  created_at timestamptz not null,
  archived_at timestamptz
);

create table public.ritual_completions (
  id text primary key,                     -- "ritualId|day|sourceKey" (idempotent)
  user_id uuid not null references auth.users (id) on delete cascade,
  ritual_id uuid not null references public.rituals (id) on delete cascade,
  day date not null,
  minutes int not null check (minutes >= 0),
  partial boolean not null default false,
  source text not null
);

-- Programs & Evolution ------------------------------------------------------
create table public.program_enrollments (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  program_id text not null,
  status text not null check (status in ('active','paused','completed','left')),
  started_at timestamptz not null,
  completed_days int[] not null default '{}',
  updated_at timestamptz not null default now()
);

create table public.evolution_events (
  id text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  at timestamptz not null,
  dimension text not null,
  points double precision not null check (points >= 0),
  source_id text not null
);

-- TRIBE (architecture only; no UI yet) --------------------------------------
create table public.tribes (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 60),
  created_by uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

create table public.tribe_members (
  tribe_id uuid not null references public.tribes (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  role text not null default 'member' check (role in ('owner','member')),
  joined_at timestamptz not null default now(),
  primary key (tribe_id, user_id)
);

-- Indexes ---------------------------------------------------------------------
create index on public.offline_sessions (user_id, started_at desc);
create index on public.activity_sessions (user_id, started_at desc);
create index on public.time_intervals (user_id, start_at);
create index on public.ritual_completions (user_id, day);
create index on public.evolution_events (user_id, at);

-- Row Level Security -----------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.offline_sessions enable row level security;
alter table public.activity_sessions enable row level security;
alter table public.time_intervals enable row level security;
alter table public.rituals enable row level security;
alter table public.ritual_completions enable row level security;
alter table public.program_enrollments enable row level security;
alter table public.evolution_events enable row level security;
alter table public.tribes enable row level security;
alter table public.tribe_members enable row level security;

create policy "own profile" on public.profiles
  for all using (id = auth.uid()) with check (id = auth.uid());

do $$
declare t text;
begin
  foreach t in array array['offline_sessions','activity_sessions','time_intervals','rituals',
                           'ritual_completions','program_enrollments','evolution_events']
  loop
    execute format('create policy "own rows" on public.%I for all using (user_id = auth.uid()) with check (user_id = auth.uid())', t);
  end loop;
end $$;

-- Tribes. A policy on tribe_members that queries tribe_members would recurse,
-- so membership is checked through a security-definer function.
create function public.is_tribe_member(target uuid) returns boolean
  language sql stable security definer set search_path = public as $$
    select exists (select 1 from public.tribe_members where tribe_id = target and user_id = auth.uid());
  $$;
revoke all on function public.is_tribe_member(uuid) from public;
grant execute on function public.is_tribe_member(uuid) to authenticated;

create policy "members read tribe" on public.tribes for select using (public.is_tribe_member(id));
create policy "creator inserts tribe" on public.tribes for insert with check (created_by = auth.uid());
create policy "owner updates tribe" on public.tribes for update using (created_by = auth.uid()) with check (created_by = auth.uid());
create policy "owner deletes tribe" on public.tribes for delete using (created_by = auth.uid());

create policy "members read members" on public.tribe_members for select using (public.is_tribe_member(tribe_id));
create policy "self leaves" on public.tribe_members for delete using (user_id = auth.uid());
-- Joining happens through a future security-definer invite function, never by direct insert.
