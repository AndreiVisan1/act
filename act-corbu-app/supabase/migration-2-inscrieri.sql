-- Act Corbu, actualizarea 2: înscrieri fără cont, ora atelierului, prezență.
-- Se rulează o singură dată, după schema.sql.

alter table public.calendar_slots add column if not exists start_time text
  check (start_time is null or start_time ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$');

create table if not exists public.registrations (
  id          uuid primary key default gen_random_uuid(),
  day         date not null,
  event_id    uuid references public.events(id) on delete set null,
  name        text not null check (length(trim(name)) between 2 and 80),
  phone       text not null default '' check (phone ~ '^[0-9]{0,15}$'),
  people      int  not null default 1 check (people between 1 and 10),
  attended    boolean,
  walk_in     boolean not null default false,
  consent_at  timestamptz,
  created_at  timestamptz not null default now(),
  created_by  uuid default auth.uid()
);
create index if not exists registrations_day on public.registrations(day);

-- Cine poate vedea și modifica înscrierile unei zile: cine a luat ziua și echipa.
create or replace function public.can_manage_day(d date) returns boolean
language sql stable security definer set search_path = public as $$
  select public.is_admin() or exists (select 1 from public.calendar_slots where day = d and user_id = auth.uid());
$$;
revoke execute on function public.can_manage_day(date) from anon, public;
grant execute on function public.can_manage_day(date) to authenticated;

alter table public.registrations enable row level security;
grant select, insert, update, delete on public.registrations to authenticated;
drop policy if exists r_all on public.registrations;
create policy r_all on public.registrations for all to authenticated
  using (public.can_manage_day(day)) with check (public.can_manage_day(day));

-- Programul public: atelierele cu eveniment aprobat din următoarele săptămâni, fără date personale.
create or replace function public.public_program(p_from date default current_date, p_to date default current_date + 70)
returns table (day date, start_time text, audience text, event_id uuid, title text, description text,
               location text, duration text, materials text, min_participants int, max_participants int, registered int)
language sql stable security definer set search_path = public as $$
  select s.day, s.start_time, coalesce(s.audience, e.audience), e.id, e.title, e.description,
         e.location, e.duration, e.materials, e.min_participants, e.max_participants,
         coalesce((select sum(r.people) from public.registrations r where r.day = s.day and not r.walk_in), 0)::int
  from public.calendar_slots s join public.events e on e.id = s.event_id
  where e.status = 'approved' and s.day between p_from and least(p_to, p_from + 400)
  order by s.day;
$$;
grant execute on function public.public_program(date, date) to anon, authenticated;

-- Înscrierea fără cont. Același telefon la aceeași zi actualizează înscrierea, nu o dublează.
create or replace function public.register_for(p_day date, p_name text, p_phone text, p_people int, p_consent boolean)
returns int
language plpgsql security definer set search_path = public as $$
declare
  v_phone text := regexp_replace(coalesce(p_phone,''), '[^0-9]', '', 'g');
  v_name  text := trim(coalesce(p_name,''));
  v_ev    public.events;
  v_total int;
  v_old   int := 0;
begin
  if p_consent is not true then raise exception 'CONSENT_REQUIRED'; end if;
  if length(v_name) < 2 or length(v_name) > 80 then raise exception 'NAME_INVALID'; end if;
  if length(v_phone) < 9 or length(v_phone) > 15 then raise exception 'PHONE_INVALID'; end if;
  if p_people is null or p_people < 1 or p_people > 10 then raise exception 'PEOPLE_INVALID'; end if;
  if p_day < current_date then raise exception 'DAY_PAST'; end if;
  select e.* into v_ev from public.calendar_slots s join public.events e on e.id = s.event_id
   where s.day = p_day and e.status = 'approved';
  if not found then raise exception 'DAY_UNAVAILABLE'; end if;
  select coalesce(sum(people),0) into v_total from public.registrations where day = p_day and not walk_in;
  select coalesce(sum(people),0) into v_old from public.registrations where day = p_day and phone = v_phone and not walk_in;
  if (select count(*) from public.registrations where day = p_day) >= 150 then raise exception 'FULL'; end if;
  if v_ev.max_participants is not null and v_total - v_old + p_people > v_ev.max_participants then raise exception 'FULL'; end if;
  if v_old > 0 then
    update public.registrations set name = v_name, people = p_people, consent_at = now()
     where day = p_day and phone = v_phone and not walk_in;
  else
    insert into public.registrations (day, event_id, name, phone, people, consent_at, created_by)
    values (p_day, v_ev.id, v_name, v_phone, p_people, now(), null);
  end if;
  return v_total - v_old + p_people;
end $$;
grant execute on function public.register_for(date, text, text, int, boolean) to anon, authenticated;

-- Numărul de înscriși pe fiecare zi, pentru calendarul membrilor (fără nume).
create or replace function public.day_counts()
returns table (day date, registered int, attended int)
language sql stable security definer set search_path = public as $$
  select day,
         coalesce(sum(people) filter (where not walk_in), 0)::int,
         coalesce(sum(people) filter (where attended), 0)::int
  from public.registrations group by day;
$$;
revoke execute on function public.day_counts() from anon, public;
grant execute on function public.day_counts() to authenticated;
