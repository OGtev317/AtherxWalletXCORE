create table if not exists public.profiles (
  id text primary key,
  display_name text not null,
  handle text not null,
  role text not null default '',
  bio text not null default '',
  skills text not null default '',
  hourly_rate text not null default '',
  location text not null default '',
  website text not null default '',
  x_handle text not null default '',
  payout_wallet text not null default '',
  is_available boolean not null default true,
  completed_jobs integer not null default 0,
  rating double precision not null default 0,
  follower_count integer not null default 0,
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

create policy "Public profiles are readable"
on public.profiles
for select
using (true);

create policy "Anon profile upsert for app prototype"
on public.profiles
for insert
with check (true);

create policy "Anon profile update for app prototype"
on public.profiles
for update
using (true)
with check (true);
