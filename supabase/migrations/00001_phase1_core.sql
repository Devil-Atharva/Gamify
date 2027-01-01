create extension if not exists pgcrypto;

create type public.app_role as enum ('user', 'moderator', 'admin');
create type public.visibility as enum ('private', 'friends', 'public');
create type public.mission_difficulty as enum ('easy', 'medium', 'hard', 'epic');
create type public.mission_status as enum ('active', 'archived');
create type public.occurrence_status as enum ('pending', 'completed', 'skipped', 'expired');
create type public.repeat_frequency as enum ('none', 'daily', 'weekly', 'monthly');
create type public.mission_resource_kind as enum ('image', 'pdf', 'youtube', 'playlist');
create type public.progress_event_type as enum ('mission_completed', 'boss_checkpoint_completed', 'boss_completed', 'achievement_unlocked', 'daily_reward', 'rest_day_used', 'admin_adjustment', 'event_bonus');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text,
  display_name text,
  avatar_path text,
  title text not null default 'Lost Wanderer',
  visibility public.visibility not null default 'private',
  onboarding_completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint profiles_username_length check (username is null or char_length(username) between 3 and 32),
  constraint profiles_username_format check (username is null or username ~ '^[a-z0-9_]+$')
);
create unique index profiles_username_unique on public.profiles (lower(username)) where username is not null;

create table public.profile_settings (
  profile_id uuid primary key references public.profiles(id) on delete cascade,
  timezone text not null default 'UTC',
  locale text not null default 'en',
  sound_enabled boolean not null default true,
  reduced_motion boolean not null default false,
  activity_sharing_enabled boolean not null default false,
  auto_use_rest_day boolean not null default true,
  updated_at timestamptz not null default now(),
  constraint profile_settings_timezone_length check (char_length(timezone) between 1 and 64)
);

create table public.user_roles (
  profile_id uuid not null references public.profiles(id) on delete cascade,
  role public.app_role not null default 'user',
  created_at timestamptz not null default now(),
  primary key (profile_id, role)
);

create table public.player_state (
  profile_id uuid primary key references public.profiles(id) on delete cascade,
  total_xp integer not null default 0 check (total_xp >= 0),
  coins integer not null default 0 check (coins >= 0),
  level integer not null default 1 check (level >= 1),
  rank text not null default 'lost_wanderer',
  current_streak integer not null default 0 check (current_streak >= 0),
  longest_streak integer not null default 0 check (longest_streak >= 0),
  last_streak_date date,
  optimistic_version integer not null default 0,
  updated_at timestamptz not null default now()
);

create table public.level_thresholds (
  level integer primary key check (level between 1 and 100),
  cumulative_xp integer not null unique check (cumulative_xp >= 0)
);

create table public.difficulty_reward_rules (
  difficulty public.mission_difficulty primary key,
  base_xp integer not null check (base_xp > 0),
  base_coins integer not null check (base_coins > 0)
);

create table public.streak_multiplier_tiers (
  minimum_streak integer primary key check (minimum_streak >= 0),
  coin_multiplier numeric(5,2) not null check (coin_multiplier between 1 and 2)
);

create table public.rest_day_entitlements (
  profile_id uuid not null references public.profiles(id) on delete cascade,
  iso_week text not null check (iso_week ~ '^\\d{4}-\\d{2}$'),
  protected_date date not null,
  used_at timestamptz,
  primary key (profile_id, iso_week)
);

create table public.streak_days (
  profile_id uuid not null references public.profiles(id) on delete cascade,
  local_date date not null,
  status text not null check (status in ('completed', 'rested')),
  source_event_id uuid,
  created_at timestamptz not null default now(),
  primary key (profile_id, local_date)
);

create table public.skills (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug ~ '^[a-z0-9-]+$'),
  name text not null unique,
  description text,
  icon text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.missions (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 120),
  description text check (description is null or char_length(description) <= 2000),
  notes text check (notes is null or char_length(notes) <= 4000),
  difficulty public.mission_difficulty not null default 'easy',
  estimated_minutes integer check (estimated_minutes between 1 and 1440),
  reward_override_xp integer check (reward_override_xp between 1 and 100),
  reward_override_coins integer check (reward_override_coins between 1 and 100),
  due_date date,
  status public.mission_status not null default 'active',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index missions_owner_status_idx on public.missions(owner_id, status);

create table public.mission_schedules (
  mission_id uuid primary key references public.missions(id) on delete cascade,
  timezone text not null,
  frequency public.repeat_frequency not null default 'none',
  interval integer not null default 1 check (interval between 1 and 12),
  start_date date not null,
  end_date date,
  due_time time,
  monthly_day integer check (monthly_day between 1 and 31),
  created_at timestamptz not null default now(),
  constraint mission_schedules_end_after_start check (end_date is null or end_date >= start_date)
);

create table public.mission_schedule_weekdays (
  mission_id uuid not null references public.mission_schedules(mission_id) on delete cascade,
  iso_weekday integer not null check (iso_weekday between 1 and 7),
  primary key (mission_id, iso_weekday)
);

create table public.mission_occurrences (
  id uuid primary key default gen_random_uuid(),
  mission_id uuid not null references public.missions(id) on delete cascade,
  scheduled_date date not null,
  due_at timestamptz,
  status public.occurrence_status not null default 'pending',
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  unique (mission_id, scheduled_date)
);
create index mission_occurrences_mission_status_date_idx on public.mission_occurrences(mission_id, status, scheduled_date);

create table public.mission_resources (
  id uuid primary key default gen_random_uuid(),
  mission_id uuid not null references public.missions(id) on delete cascade,
  kind public.mission_resource_kind not null,
  storage_path text,
  external_url text,
  display_name text not null check (char_length(display_name) between 1 and 120),
  sort_order integer not null default 0 check (sort_order >= 0),
  created_at timestamptz not null default now(),
  constraint mission_resources_location check ((storage_path is null) <> (external_url is null)),
  constraint mission_resources_https check (external_url is null or external_url ~ '^https://')
);

create table public.mission_skills (
  mission_id uuid not null references public.missions(id) on delete cascade,
  skill_id uuid not null references public.skills(id) on delete restrict,
  weight integer not null default 1 check (weight between 1 and 100),
  primary key (mission_id, skill_id)
);

create table public.skill_progress (
  profile_id uuid not null references public.profiles(id) on delete cascade,
  skill_id uuid not null references public.skills(id) on delete cascade,
  total_xp integer not null default 0 check (total_xp >= 0),
  level integer not null default 1 check (level >= 1),
  updated_at timestamptz not null default now(),
  primary key (profile_id, skill_id)
);

create table public.progress_events (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.profiles(id) on delete cascade,
  event_type public.progress_event_type not null,
  source_id uuid,
  idempotency_key uuid not null,
  xp_delta integer not null default 0,
  coin_delta integer not null default 0,
  xp_multiplier numeric(5,2) not null default 1,
  coin_multiplier numeric(5,2) not null default 1,
  occurred_at timestamptz not null default now(),
  unique (profile_id, idempotency_key)
);

create table public.progress_event_skill_awards (
  progress_event_id uuid not null references public.progress_events(id) on delete cascade,
  skill_id uuid not null references public.skills(id) on delete restrict,
  xp_awarded integer not null check (xp_awarded > 0),
  primary key (progress_event_id, skill_id)
);

create table public.mission_completions (
  id uuid primary key default gen_random_uuid(),
  occurrence_id uuid not null unique references public.mission_occurrences(id) on delete restrict,
  profile_id uuid not null references public.profiles(id) on delete cascade,
  client_idempotency_key uuid not null unique,
  completed_at timestamptz not null default now(),
  completed_local_date date not null,
  xp_awarded integer not null check (xp_awarded >= 0),
  coins_awarded integer not null check (coins_awarded >= 0),
  streak_multiplier numeric(5,2) not null,
  result jsonb not null default '{}'::jsonb
);

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger profiles_set_updated_at before update on public.profiles for each row execute function public.set_updated_at();
create trigger profile_settings_set_updated_at before update on public.profile_settings for each row execute function public.set_updated_at();
create trigger skills_set_updated_at before update on public.skills for each row execute function public.set_updated_at();
create trigger missions_set_updated_at before update on public.missions for each row execute function public.set_updated_at();
create trigger player_state_set_updated_at before update on public.player_state for each row execute function public.set_updated_at();

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.user_roles where profile_id = auth.uid() and role = 'admin'
  );
$$;

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  proposed_username text;
begin
  proposed_username := lower(regexp_replace(split_part(coalesce(new.email, 'player'), '@', 1), '[^a-z0-9_]+', '_', 'g'));
  proposed_username := left(trim(both '_' from proposed_username), 24);
  if char_length(proposed_username) < 3 then proposed_username := 'player'; end if;
  proposed_username := proposed_username || '_' || substr(replace(new.id::text, '-', ''), 1, 6);

  insert into public.profiles (id, username, display_name)
  values (new.id, proposed_username, coalesce(new.raw_user_meta_data ->> 'display_name', split_part(coalesce(new.email, 'Player'), '@', 1)));
  insert into public.profile_settings (profile_id) values (new.id);
  insert into public.player_state (profile_id) values (new.id);
  insert into public.user_roles (profile_id, role) values (new.id, 'user');
  return new;
end;
$$;

create trigger on_auth_user_created after insert on auth.users for each row execute procedure public.handle_new_user();

insert into public.level_thresholds (level, cumulative_xp)
select level, sum(50 + floor(25 * power(level - 1, 1.25))::integer) over (order by level) - (50 + floor(25 * power(level - 1, 1.25))::integer)
from generate_series(1, 100) as level;

insert into public.difficulty_reward_rules (difficulty, base_xp, base_coins) values
  ('easy', 10, 3), ('medium', 25, 8), ('hard', 50, 16), ('epic', 100, 32);
insert into public.streak_multiplier_tiers (minimum_streak, coin_multiplier) values
  (0, 1.00), (3, 1.05), (7, 1.10), (14, 1.15), (30, 1.20);
insert into public.skills (slug, name, description, icon) values
  ('programming', 'Programming', 'Build software and sharpen technical craft.', 'Code2'),
  ('learning', 'Learning', 'Study deliberately and retain what matters.', 'BookOpen'),
  ('fitness', 'Fitness', 'Train strength, mobility, and endurance.', 'Dumbbell'),
  ('reading', 'Reading', 'Read deeply and expand your perspective.', 'Library'),
  ('mindfulness', 'Mindfulness', 'Make room for attention and recovery.', 'Brain'),
  ('creativity', 'Creativity', 'Practice expression, ideas, and making.', 'Sparkles')
on conflict (slug) do nothing;

alter table public.profiles enable row level security;
alter table public.profile_settings enable row level security;
alter table public.user_roles enable row level security;
alter table public.player_state enable row level security;
alter table public.level_thresholds enable row level security;
alter table public.difficulty_reward_rules enable row level security;
alter table public.streak_multiplier_tiers enable row level security;
alter table public.rest_day_entitlements enable row level security;
alter table public.streak_days enable row level security;
alter table public.skills enable row level security;
alter table public.missions enable row level security;
alter table public.mission_schedules enable row level security;
alter table public.mission_schedule_weekdays enable row level security;
alter table public.mission_occurrences enable row level security;
alter table public.mission_resources enable row level security;
alter table public.mission_skills enable row level security;
alter table public.skill_progress enable row level security;
alter table public.progress_events enable row level security;
alter table public.progress_event_skill_awards enable row level security;
alter table public.mission_completions enable row level security;

create policy "profiles: own read" on public.profiles for select using (id = auth.uid());
create policy "profiles: own update" on public.profiles for update using (id = auth.uid()) with check (id = auth.uid());
create policy "settings: own read" on public.profile_settings for select using (profile_id = auth.uid());
create policy "settings: own insert" on public.profile_settings for insert with check (profile_id = auth.uid());
create policy "settings: own update" on public.profile_settings for update using (profile_id = auth.uid()) with check (profile_id = auth.uid());
create policy "roles: own read" on public.user_roles for select using (profile_id = auth.uid());
create policy "state: own read" on public.player_state for select using (profile_id = auth.uid());
create policy "levels: signed-in read" on public.level_thresholds for select using (auth.uid() is not null);
create policy "reward rules: signed-in read" on public.difficulty_reward_rules for select using (auth.uid() is not null);
create policy "streak rules: signed-in read" on public.streak_multiplier_tiers for select using (auth.uid() is not null);
create policy "rest days: own read" on public.rest_day_entitlements for select using (profile_id = auth.uid());
create policy "streak days: own read" on public.streak_days for select using (profile_id = auth.uid());
create policy "skills: signed-in read" on public.skills for select using (auth.uid() is not null);
create policy "skills: admin write" on public.skills for all using (public.is_admin()) with check (public.is_admin());
create policy "missions: own read" on public.missions for select using (owner_id = auth.uid());
create policy "missions: own insert" on public.missions for insert with check (owner_id = auth.uid());
create policy "missions: own update" on public.missions for update using (owner_id = auth.uid()) with check (owner_id = auth.uid());
create policy "missions: own delete" on public.missions for delete using (owner_id = auth.uid());
create policy "schedules: owner read" on public.mission_schedules for select using (exists (select 1 from public.missions m where m.id = mission_id and m.owner_id = auth.uid()));
create policy "schedules: owner insert" on public.mission_schedules for insert with check (exists (select 1 from public.missions m where m.id = mission_id and m.owner_id = auth.uid()));
create policy "schedules: owner update" on public.mission_schedules for update using (exists (select 1 from public.missions m where m.id = mission_id and m.owner_id = auth.uid())) with check (exists (select 1 from public.missions m where m.id = mission_id and m.owner_id = auth.uid()));
create policy "schedules: owner delete" on public.mission_schedules for delete using (exists (select 1 from public.missions m where m.id = mission_id and m.owner_id = auth.uid()));
create policy "schedule weekdays: owner write" on public.mission_schedule_weekdays for all using (exists (select 1 from public.missions m where m.id = mission_id and m.owner_id = auth.uid())) with check (exists (select 1 from public.missions m where m.id = mission_id and m.owner_id = auth.uid()));
create policy "occurrences: owner read" on public.mission_occurrences for select using (exists (select 1 from public.missions m where m.id = mission_id and m.owner_id = auth.uid()));
create policy "resources: owner write" on public.mission_resources for all using (exists (select 1 from public.missions m where m.id = mission_id and m.owner_id = auth.uid())) with check (exists (select 1 from public.missions m where m.id = mission_id and m.owner_id = auth.uid()));
create policy "mission skills: owner write" on public.mission_skills for all using (exists (select 1 from public.missions m where m.id = mission_id and m.owner_id = auth.uid())) with check (exists (select 1 from public.missions m where m.id = mission_id and m.owner_id = auth.uid()));
create policy "skill progress: own read" on public.skill_progress for select using (profile_id = auth.uid());
create policy "skill progress: initial insert" on public.skill_progress for insert with check (profile_id = auth.uid() and total_xp = 0 and level = 1);
create policy "events: own read" on public.progress_events for select using (profile_id = auth.uid());
create policy "skill awards: own read" on public.progress_event_skill_awards for select using (exists (select 1 from public.progress_events e where e.id = progress_event_id and e.profile_id = auth.uid()));
create policy "completions: own read" on public.mission_completions for select using (profile_id = auth.uid());

create or replace function public.materialize_mission_occurrences(p_mission_id uuid, p_through_date date)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  schedule_row public.mission_schedules%rowtype;
  current_date_value date;
  final_date date;
  candidate_due_at timestamptz;
  is_scheduled boolean;
begin
  select s.* into schedule_row
  from public.mission_schedules s
  join public.missions m on m.id = s.mission_id
  where s.mission_id = p_mission_id and m.owner_id = auth.uid() and m.status = 'active';
  if not found then raise exception 'Mission schedule not found'; end if;

  update public.mission_occurrences o
  set status = 'expired'
  where o.mission_id = p_mission_id
    and o.status = 'pending'
    and o.scheduled_date < (now() at time zone schedule_row.timezone)::date
    and schedule_row.frequency <> 'none';

  final_date := least(p_through_date, coalesce(schedule_row.end_date, p_through_date));
  current_date_value := schedule_row.start_date;
  while current_date_value <= final_date loop
    is_scheduled := case schedule_row.frequency
      when 'none' then current_date_value = schedule_row.start_date
      when 'daily' then mod(current_date_value - schedule_row.start_date, schedule_row.interval) = 0
      when 'weekly' then mod((current_date_value - schedule_row.start_date) / 7, schedule_row.interval) = 0
        and (
          exists (select 1 from public.mission_schedule_weekdays w where w.mission_id = p_mission_id and w.iso_weekday = extract(isodow from current_date_value)::integer)
          or (not exists (select 1 from public.mission_schedule_weekdays w where w.mission_id = p_mission_id) and extract(isodow from current_date_value)::integer = extract(isodow from schedule_row.start_date)::integer)
        )
      when 'monthly' then mod((extract(year from current_date_value)::integer - extract(year from schedule_row.start_date)::integer) * 12 + extract(month from current_date_value)::integer - extract(month from schedule_row.start_date)::integer, schedule_row.interval) = 0
        and extract(day from current_date_value)::integer = least(coalesce(schedule_row.monthly_day, extract(day from schedule_row.start_date)::integer), extract(day from (date_trunc('month', current_date_value) + interval '1 month - 1 day'))::integer)
    end;
    if is_scheduled then
      candidate_due_at := case when schedule_row.due_time is null then null else (current_date_value + schedule_row.due_time) at time zone schedule_row.timezone end;
      insert into public.mission_occurrences (mission_id, scheduled_date, due_at)
      values (p_mission_id, current_date_value, candidate_due_at)
      on conflict (mission_id, scheduled_date) do nothing;
    end if;
    current_date_value := current_date_value + 1;
  end loop;
end;
$$;

create or replace function public.complete_mission_occurrence(p_occurrence_id uuid, p_idempotency_key uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  occurrence_row record;
  state_row public.player_state%rowtype;
  settings_row public.profile_settings%rowtype;
  rule_row public.difficulty_reward_rules%rowtype;
  existing_result jsonb;
  local_day date;
  previous_day date;
  new_streak integer;
  multiplier numeric(5,2);
  xp_award integer;
  coin_award integer;
  new_total_xp integer;
  new_level integer;
  new_rank text;
  event_id uuid;
  completion_result jsonb;
  weight_total integer;
  skill_award integer;
  skill_row record;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;

  select result into existing_result
  from public.mission_completions
  where client_idempotency_key = p_idempotency_key and profile_id = auth.uid();
  if found then return existing_result || jsonb_build_object('replayed', true); end if;

  select o.id, o.status, o.scheduled_date, m.id as mission_id, m.owner_id, m.difficulty, m.reward_override_xp, m.reward_override_coins
  into occurrence_row
  from public.mission_occurrences o
  join public.missions m on m.id = o.mission_id
  where o.id = p_occurrence_id
  for update of o, m;
  if not found or occurrence_row.owner_id <> auth.uid() then raise exception 'Mission occurrence not found'; end if;

  select result into existing_result from public.mission_completions where occurrence_id = p_occurrence_id;
  if found then return existing_result || jsonb_build_object('replayed', true); end if;
  if occurrence_row.status <> 'pending' then raise exception 'Mission occurrence is not pending'; end if;

  select * into settings_row from public.profile_settings where profile_id = auth.uid();
  select * into state_row from public.player_state where profile_id = auth.uid() for update;
  select * into rule_row from public.difficulty_reward_rules where difficulty = occurrence_row.difficulty;
  if not found then raise exception 'Reward rule is unavailable'; end if;

  local_day := (now() at time zone settings_row.timezone)::date;
  if state_row.last_streak_date = local_day then
    new_streak := state_row.current_streak;
  elsif state_row.last_streak_date = local_day - 1 then
    new_streak := state_row.current_streak + 1;
  else
    previous_day := local_day - 1;
    if state_row.last_streak_date = local_day - 2 and settings_row.auto_use_rest_day then
      insert into public.rest_day_entitlements (profile_id, iso_week, protected_date, used_at)
      values (auth.uid(), to_char(previous_day, 'IYYY-IW'), previous_day, now())
      on conflict (profile_id, iso_week) do nothing;
      if found then
        insert into public.streak_days (profile_id, local_date, status) values (auth.uid(), previous_day, 'rested') on conflict do nothing;
        new_streak := state_row.current_streak + 1;
      else
        new_streak := 1;
      end if;
    else
      new_streak := 1;
    end if;
  end if;

  select coin_multiplier into multiplier from public.streak_multiplier_tiers where minimum_streak <= new_streak order by minimum_streak desc limit 1;
  xp_award := coalesce(occurrence_row.reward_override_xp, rule_row.base_xp);
  coin_award := round(coalesce(occurrence_row.reward_override_coins, rule_row.base_coins) * multiplier)::integer;
  new_total_xp := state_row.total_xp + xp_award;
  select level into new_level from public.level_thresholds where cumulative_xp <= new_total_xp order by level desc limit 1;
  new_level := coalesce(new_level, 1);
  new_rank := case
    when new_level >= 100 then 'ascended' when new_level >= 75 then 'mythic' when new_level >= 55 then 'legend'
    when new_level >= 40 then 'grandmaster' when new_level >= 30 then 'master' when new_level >= 21 then 'elite'
    when new_level >= 15 then 'warrior' when new_level >= 10 then 'explorer' when new_level >= 6 then 'apprentice'
    when new_level >= 3 then 'novice' else 'lost_wanderer'
  end;

  insert into public.progress_events (profile_id, event_type, source_id, idempotency_key, xp_delta, coin_delta, coin_multiplier)
  values (auth.uid(), 'mission_completed', p_occurrence_id, p_idempotency_key, xp_award, coin_award, multiplier)
  returning id into event_id;

  select coalesce(sum(weight), 0) into weight_total from public.mission_skills where mission_id = occurrence_row.mission_id;
  for skill_row in select skill_id, weight from public.mission_skills where mission_id = occurrence_row.mission_id loop
    skill_award := greatest(1, round(xp_award::numeric * skill_row.weight / weight_total)::integer);
    insert into public.progress_event_skill_awards (progress_event_id, skill_id, xp_awarded)
    values (event_id, skill_row.skill_id, skill_award);
    insert into public.skill_progress (profile_id, skill_id, total_xp, level)
    values (
      auth.uid(),
      skill_row.skill_id,
      skill_award,
      coalesce((select max(level) from public.level_thresholds where cumulative_xp <= skill_award), 1)
    )
    on conflict (profile_id, skill_id) do update
    set total_xp = public.skill_progress.total_xp + excluded.total_xp,
        level = coalesce((select max(level) from public.level_thresholds where cumulative_xp <= public.skill_progress.total_xp + excluded.total_xp), 1),
        updated_at = now();
  end loop;

  update public.mission_occurrences set status = 'completed', completed_at = now() where id = p_occurrence_id;
  insert into public.streak_days (profile_id, local_date, status, source_event_id) values (auth.uid(), local_day, 'completed', event_id) on conflict do nothing;
  update public.player_state
  set total_xp = new_total_xp, coins = coins + coin_award, level = new_level, rank = new_rank,
      current_streak = new_streak, longest_streak = greatest(longest_streak, new_streak), last_streak_date = local_day,
      optimistic_version = optimistic_version + 1
  where profile_id = auth.uid();

  completion_result := jsonb_build_object('xpAwarded', xp_award, 'coinsAwarded', coin_award, 'level', new_level, 'rank', new_rank, 'currentStreak', new_streak, 'replayed', false);
  insert into public.mission_completions (occurrence_id, profile_id, client_idempotency_key, completed_local_date, xp_awarded, coins_awarded, streak_multiplier, result)
  values (p_occurrence_id, auth.uid(), p_idempotency_key, local_day, xp_award, coin_award, multiplier, completion_result);
  perform public.materialize_mission_occurrences(occurrence_row.mission_id, local_day + 14);
  return completion_result;
end;
$$;

revoke all on function public.complete_mission_occurrence(uuid, uuid) from public;
grant execute on function public.complete_mission_occurrence(uuid, uuid) to authenticated;
revoke all on function public.materialize_mission_occurrences(uuid, date) from public;
grant execute on function public.materialize_mission_occurrences(uuid, date) to authenticated;
