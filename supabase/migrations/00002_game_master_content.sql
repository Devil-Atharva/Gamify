create type public.boss_status as enum ('draft', 'published', 'archived');
create type public.event_status as enum ('draft', 'active', 'ended');

create table public.boss_battles (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 1 and 120),
  description text,
  difficulty public.mission_difficulty not null default 'epic',
  reward_xp integer not null default 100 check (reward_xp between 1 and 1000),
  reward_coins integer not null default 32 check (reward_coins between 0 and 1000),
  period public.repeat_frequency not null default 'weekly',
  starts_on date,
  ends_on date,
  status public.boss_status not null default 'draft',
  image_url text check (image_url is null or image_url ~ '^https://'),
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.boss_stages (
  id uuid primary key default gen_random_uuid(),
  boss_id uuid not null references public.boss_battles(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 120),
  description text,
  sort_order integer not null default 0 check (sort_order >= 0),
  xp_reward integer not null default 0 check (xp_reward between 0 and 1000),
  created_at timestamptz not null default now(),
  unique (boss_id, sort_order)
);

create table public.boss_resources (
  id uuid primary key default gen_random_uuid(),
  boss_id uuid not null references public.boss_battles(id) on delete cascade,
  kind public.mission_resource_kind not null,
  label text not null check (char_length(label) between 1 and 120),
  external_url text not null check (external_url ~ '^https://'),
  sort_order integer not null default 0 check (sort_order >= 0)
);

create table public.boss_assignments (
  boss_id uuid not null references public.boss_battles(id) on delete cascade,
  profile_id uuid not null references public.profiles(id) on delete cascade,
  active_stage integer not null default 0 check (active_stage >= 0),
  completed_at timestamptz,
  assigned_at timestamptz not null default now(),
  primary key (boss_id, profile_id)
);

create table public.side_quests (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 1 and 120),
  description text,
  xp_reward integer not null default 5 check (xp_reward between 1 and 25),
  coin_reward integer not null default 1 check (coin_reward between 0 and 10),
  difficulty public.mission_difficulty not null default 'easy',
  skill_id uuid references public.skills(id) on delete set null,
  available_from date,
  available_until date,
  status public.boss_status not null default 'draft',
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.side_quest_resources (
  id uuid primary key default gen_random_uuid(),
  side_quest_id uuid not null references public.side_quests(id) on delete cascade,
  kind public.mission_resource_kind not null,
  label text not null check (char_length(label) between 1 and 120),
  external_url text not null check (external_url ~ '^https://'),
  sort_order integer not null default 0 check (sort_order >= 0)
);

create table public.quotes (
  id uuid primary key default gen_random_uuid(),
  body text not null check (char_length(body) between 1 and 500),
  author text,
  active_on date unique,
  is_active boolean not null default true,
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now()
);

create table public.game_events (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 1 and 120),
  description text,
  xp_multiplier numeric(4,2) not null default 1 check (xp_multiplier between 1 and 2),
  coin_multiplier numeric(4,2) not null default 1 check (coin_multiplier between 1 and 2),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  status public.event_status not null default 'draft',
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now(),
  constraint game_events_end_after_start check (ends_at > starts_at)
);

create table public.admin_audit_log (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid not null references public.profiles(id),
  action text not null,
  target_profile_id uuid references public.profiles(id),
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create trigger boss_battles_set_updated_at before update on public.boss_battles for each row execute function public.set_updated_at();
create trigger side_quests_set_updated_at before update on public.side_quests for each row execute function public.set_updated_at();

alter table public.boss_battles enable row level security;
alter table public.boss_stages enable row level security;
alter table public.boss_resources enable row level security;
alter table public.boss_assignments enable row level security;
alter table public.side_quests enable row level security;
alter table public.side_quest_resources enable row level security;
alter table public.quotes enable row level security;
alter table public.game_events enable row level security;
alter table public.admin_audit_log enable row level security;

create policy "profiles: admin read" on public.profiles for select using (public.is_admin());
create policy "state: admin read" on public.player_state for select using (public.is_admin());
create policy "missions: admin manage" on public.missions for all using (public.is_admin()) with check (public.is_admin());
create policy "schedules: admin manage" on public.mission_schedules for all using (public.is_admin()) with check (public.is_admin());
create policy "schedule weekdays: admin manage" on public.mission_schedule_weekdays for all using (public.is_admin()) with check (public.is_admin());
create policy "resources: admin manage" on public.mission_resources for all using (public.is_admin()) with check (public.is_admin());
create policy "mission skills: admin manage" on public.mission_skills for all using (public.is_admin()) with check (public.is_admin());
create policy "bosses: player read published" on public.boss_battles for select using (status = 'published' or public.is_admin());
create policy "bosses: admin manage" on public.boss_battles for all using (public.is_admin()) with check (public.is_admin());
create policy "boss stages: player read" on public.boss_stages for select using (exists (select 1 from public.boss_battles b where b.id = boss_id and (b.status = 'published' or public.is_admin())));
create policy "boss stages: admin manage" on public.boss_stages for all using (public.is_admin()) with check (public.is_admin());
create policy "boss resources: player read" on public.boss_resources for select using (exists (select 1 from public.boss_battles b where b.id = boss_id and (b.status = 'published' or public.is_admin())));
create policy "boss resources: admin manage" on public.boss_resources for all using (public.is_admin()) with check (public.is_admin());
create policy "boss assignments: own read" on public.boss_assignments for select using (profile_id = auth.uid() or public.is_admin());
create policy "boss assignments: admin manage" on public.boss_assignments for all using (public.is_admin()) with check (public.is_admin());
create policy "side quests: player read published" on public.side_quests for select using (status = 'published' or public.is_admin());
create policy "side quests: admin manage" on public.side_quests for all using (public.is_admin()) with check (public.is_admin());
create policy "side quest resources: player read" on public.side_quest_resources for select using (exists (select 1 from public.side_quests q where q.id = side_quest_id and (q.status = 'published' or public.is_admin())));
create policy "side quest resources: admin manage" on public.side_quest_resources for all using (public.is_admin()) with check (public.is_admin());
create policy "quotes: player read active" on public.quotes for select using (is_active or public.is_admin());
create policy "quotes: admin manage" on public.quotes for all using (public.is_admin()) with check (public.is_admin());
create policy "events: player read active" on public.game_events for select using (status = 'active' or public.is_admin());
create policy "events: admin manage" on public.game_events for all using (public.is_admin()) with check (public.is_admin());
create policy "audit: admin read" on public.admin_audit_log for select using (public.is_admin());

-- Replace the initial owner-write policies: players can read and complete assigned content,
-- while all mission authoring remains inside the administrator boundary.
drop policy if exists "missions: own insert" on public.missions;
drop policy if exists "missions: own update" on public.missions;
drop policy if exists "missions: own delete" on public.missions;
drop policy if exists "schedules: owner insert" on public.mission_schedules;
drop policy if exists "schedules: owner update" on public.mission_schedules;
drop policy if exists "schedules: owner delete" on public.mission_schedules;
drop policy if exists "resources: owner write" on public.mission_resources;
drop policy if exists "mission skills: owner write" on public.mission_skills;

create or replace function public.get_leaderboard()
returns table (profile_id uuid, username text, display_name text, avatar_path text, level integer, total_xp integer)
language sql
stable
security definer
set search_path = public
as $$
  select p.id, p.username, p.display_name, p.avatar_path, s.level, s.total_xp
  from public.player_state s
  join public.profiles p on p.id = s.profile_id
  where p.onboarding_completed_at is not null
  order by s.total_xp desc, p.created_at asc
  limit 100;
$$;

create or replace function public.admin_adjust_player(p_profile_id uuid, p_xp_delta integer default 0, p_coin_delta integer default 0, p_reset boolean default false)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then raise exception 'Administrator access is required'; end if;
  if p_reset then
    update public.player_state set total_xp = 0, coins = 0, level = 1, rank = 'lost_wanderer', current_streak = 0, longest_streak = 0, last_streak_date = null where profile_id = p_profile_id;
  else
    update public.player_state set total_xp = greatest(0, total_xp + p_xp_delta), coins = greatest(0, coins + p_coin_delta), optimistic_version = optimistic_version + 1 where profile_id = p_profile_id;
  end if;
  insert into public.admin_audit_log (actor_id, action, target_profile_id, metadata)
  values (auth.uid(), case when p_reset then 'reset_player_progress' else 'adjust_player_rewards' end, p_profile_id, jsonb_build_object('xpDelta', p_xp_delta, 'coinDelta', p_coin_delta));
end;
$$;

revoke all on function public.get_leaderboard() from public;
grant execute on function public.get_leaderboard() to authenticated;
revoke all on function public.admin_adjust_player(uuid, integer, integer, boolean) from public;
grant execute on function public.admin_adjust_player(uuid, integer, integer, boolean) to authenticated;
