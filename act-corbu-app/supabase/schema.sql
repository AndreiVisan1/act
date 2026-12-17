-- Act Corbu: baza de date pentru site
-- Rulează tot fișierul o singură dată în Supabase: SQL Editor → New query → Run.

-- ───────────────────────── Tabele ─────────────────────────

create table if not exists public.profiles (
  id            uuid primary key references auth.users(id) on delete cascade,
  username      text not null unique check (username ~ '^[a-z0-9._-]{3,30}$'),
  full_name     text not null default '',
  skills        text[] not null default '{}',
  skills_other  text not null default '',
  contribution  text not null default '',
  availability  text[] not null default '{}',
  role          text not null default 'member' check (role in ('member','admin')),
  over16        boolean not null default false,
  consent_at    timestamptz,
  created_at    timestamptz not null default now()
);

create table if not exists public.invite_codes (
  code       text primary key,
  max_uses   int  not null default 50,
  uses       int  not null default 0,
  active     boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.events (
  id               uuid primary key default gen_random_uuid(),
  title            text not null check (length(title) between 3 and 120),
  audience         text not null,
  min_participants int  not null default 1 check (min_participants >= 1),
  max_participants int  check (max_participants is null or max_participants >= min_participants),
  duration         text not null default '',
  location         text not null default '',
  description      text not null default '',
  materials        text not null default '',
  status           text not null default 'proposed' check (status in ('proposed','approved','rejected')),
  admin_note       text not null default '',
  created_by       uuid references public.profiles(id) on delete set null default auth.uid(),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);

create table if not exists public.calendar_slots (
  day        date primary key,
  audience   text,
  user_id    uuid references public.profiles(id) on delete set null,
  event_id   uuid references public.events(id) on delete set null,
  note       text not null default '',
  updated_by uuid default auth.uid(),
  updated_at timestamptz not null default now()
);

-- ───────────────────────── Funcții ajutătoare ─────────────────────────

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin');
$$;

-- La înregistrare: verifică codul de invitație și numele de utilizator, apoi creează profilul.
-- Dacă ceva nu e în regulă, contul nu se creează deloc.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  v_code text := upper(trim(coalesce(m->>'invite','')));
  v_user text := lower(trim(coalesce(m->>'username','')));
begin
  if coalesce((m->>'over16')::boolean, false) is not true then
    raise exception 'AGE_REQUIRED';
  end if;
  update public.invite_codes
     set uses = uses + 1
   where upper(code) = v_code and active and uses < max_uses;
  if not found then
    raise exception 'INVITE_INVALID';
  end if;
  if exists (select 1 from public.profiles where username = v_user) then
    raise exception 'USERNAME_TAKEN';
  end if;
  insert into public.profiles (id, username, full_name, skills, skills_other, contribution, availability, over16, consent_at)
  values (
    new.id, v_user,
    coalesce(m->>'full_name',''),
    coalesce(array(select jsonb_array_elements_text(m->'skills')), '{}'),
    coalesce(m->>'skills_other',''),
    coalesce(m->>'contribution',''),
    coalesce(array(select jsonb_array_elements_text(m->'availability')), '{}'),
    true, now()
  );
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- Nimeni nu își poate da singur drept de administrator (din SQL Editor, echipa poate).
create or replace function public.protect_profile() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.role is distinct from old.role and auth.uid() is not null and not public.is_admin() then
    raise exception 'Doar echipa poate schimba rolurile';
  end if;
  new.id := old.id; new.username := old.username; new.created_at := old.created_at;
  return new;
end $$;
drop trigger if exists protect_profile on public.profiles;
create trigger protect_profile before update on public.profiles
  for each row execute function public.protect_profile();

-- Evenimentele modificate de membri redevin propuneri; data modificării se actualizează singură.
create or replace function public.touch_event() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.updated_at := now();
  if auth.uid() is not null and not public.is_admin() then
    new.status := 'proposed';
    new.admin_note := old.admin_note;
    new.created_by := old.created_by;
  end if;
  return new;
end $$;
drop trigger if exists touch_event on public.events;
create trigger touch_event before update on public.events
  for each row execute function public.touch_event();

create or replace function public.touch_slot() returns trigger
language plpgsql set search_path = public as $$
begin
  new.updated_at := now(); new.updated_by := auth.uid();
  return new;
end $$;
drop trigger if exists touch_slot on public.calendar_slots;
create trigger touch_slot before insert or update on public.calendar_slots
  for each row execute function public.touch_slot();

-- Verificări înainte de înregistrare, ca formularul să spună exact ce nu e în regulă.
create or replace function public.username_available(u text) returns boolean
language sql stable security definer set search_path = public as $$
  select not exists (select 1 from public.profiles where username = lower(trim(u)));
$$;
create or replace function public.invite_valid(c text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.invite_codes where upper(code) = upper(trim(c)) and active and uses < max_uses);
$$;
grant execute on function public.username_available(text) to anon, authenticated;
grant execute on function public.invite_valid(text) to anon, authenticated;

-- Fiecare își poate șterge singur contul și datele.
create or replace function public.delete_my_account() returns void
language plpgsql security definer set search_path = public, auth as $$
begin
  delete from auth.users where id = auth.uid();
end $$;
revoke all on function public.delete_my_account() from public;
grant execute on function public.delete_my_account() to authenticated;

-- Acces prin API pentru utilizatorii autentificați (filtrat apoi de regulile de mai jos).
grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on public.profiles, public.invite_codes, public.events, public.calendar_slots to authenticated;

-- Funcțiile interne nu se pot apela din afară.
revoke execute on function public.delete_my_account() from anon, public;
revoke execute on function public.handle_new_user(), public.protect_profile(), public.touch_event() from anon, authenticated, public;
revoke execute on function public.is_admin() from anon, public;
grant execute on function public.is_admin() to authenticated;

-- ───────────────────────── Reguli de acces (RLS) ─────────────────────────

alter table public.profiles       enable row level security;
alter table public.invite_codes   enable row level security;
alter table public.events         enable row level security;
alter table public.calendar_slots enable row level security;

-- Profiluri: membrii se văd între ei (aptitudini, contribuție); fiecare își editează profilul.
drop policy if exists p_sel on public.profiles;
create policy p_sel on public.profiles for select to authenticated using (true);
drop policy if exists p_upd on public.profiles;
create policy p_upd on public.profiles for update to authenticated
  using (id = auth.uid() or public.is_admin()) with check (id = auth.uid() or public.is_admin());

-- Coduri de invitație: doar echipa.
drop policy if exists i_all on public.invite_codes;
create policy i_all on public.invite_codes for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Evenimente: toți văd cele aprobate; fiecare își vede propunerile; echipa vede tot.
drop policy if exists e_sel on public.events;
create policy e_sel on public.events for select to authenticated
  using (status = 'approved' or created_by = auth.uid() or public.is_admin());
drop policy if exists e_ins on public.events;
create policy e_ins on public.events for insert to authenticated
  with check (created_by = auth.uid() and (status = 'proposed' or public.is_admin()));
drop policy if exists e_upd on public.events;
create policy e_upd on public.events for update to authenticated
  using (public.is_admin() or (created_by = auth.uid() and status <> 'approved'))
  with check (public.is_admin() or created_by = auth.uid());
drop policy if exists e_del on public.events;
create policy e_del on public.events for delete to authenticated
  using (public.is_admin() or (created_by = auth.uid() and status <> 'approved'));

-- Calendar: toți văd; o zi liberă o poate lua oricine; ziua ta o modifici tu; echipa modifică orice.
-- Se pot atribui doar evenimente aprobate.
drop policy if exists s_sel on public.calendar_slots;
create policy s_sel on public.calendar_slots for select to authenticated using (true);
drop policy if exists s_ins on public.calendar_slots;
create policy s_ins on public.calendar_slots for insert to authenticated
  with check (
    (public.is_admin() or user_id = auth.uid())
    and (event_id is null or exists (select 1 from public.events e where e.id = event_id and e.status = 'approved'))
  );
drop policy if exists s_upd on public.calendar_slots;
create policy s_upd on public.calendar_slots for update to authenticated
  using (public.is_admin() or user_id = auth.uid() or user_id is null)
  with check (
    (public.is_admin() or user_id = auth.uid())
    and (event_id is null or exists (select 1 from public.events e where e.id = event_id and e.status = 'approved'))
  );
drop policy if exists s_del on public.calendar_slots;
create policy s_del on public.calendar_slots for delete to authenticated
  using (public.is_admin() or user_id = auth.uid());

-- ───────────────────────── Primul cod de invitație ─────────────────────────
-- Schimbă codul înainte să-l dai mai departe.
insert into public.invite_codes (code, max_uses) values ('CORBU2027', 100)
on conflict (code) do nothing;
