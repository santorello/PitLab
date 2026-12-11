-- 2026-11-30 — Gestori: chi arriva, iscrizioni eventi, notifiche, email serale.
-- Prerequisito: 2026-11-30-gestori-A-enums.sql gia' eseguito.
-- Idempotente. Applicato su dev il 2026-11-30; su prod da SQL Editor.
--
-- 1) Notifica in-app ai gestori su "Sto arrivando": UNA per pista per giorno,
--    aggiornata a ogni nuovo arrivo ("3 piloti in arrivo · 1 forse").
-- 2) get_managed_track_arrivals: nomi di chi arriva oggi, solo per gestori/admin.
-- 3) Iscrizioni agli eventi pista (event_rsvps): riepilogo pubblico (conteggi),
--    elenco per i gestori, notifica raggruppata per evento.
-- 4) email_preferences + manager_digest_rows: base del riepilogo email serale.

-- ── 1) Notifica arrivi ────────────────────────────────────────────────────────
create or replace function public.trg_notify_managers_arrival()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_name text; v_slug text; v_recipients uuid[];
  v_coming int; v_maybe int; v_body text; v_notif uuid;
  v_date text := new.arrival_date::text;
begin
  if tg_op = 'UPDATE' and new.status is not distinct from old.status then
    return new;
  end if;

  select array_agg(m.user_id) into v_recipients
  from public.track_managers m
  where m.track_id = new.track_id and m.user_id is distinct from new.user_id;
  if v_recipients is null then return new; end if;

  select name, slug into v_name, v_slug from public.tracks where id = new.track_id;
  select count(*) filter (where status = 'coming'), count(*) filter (where status = 'maybe')
    into v_coming, v_maybe
  from public.arrivals where track_id = new.track_id and arrival_date = new.arrival_date;

  v_body := case
    when v_coming + v_maybe = 0 then 'Nessun arrivo confermato per oggi'
    else concat_ws(' · ',
      case when v_coming = 1 then '1 pilota in arrivo oggi'
           when v_coming > 1 then v_coming || ' piloti in arrivo oggi' end,
      case when v_maybe > 0 then v_maybe || ' forse' end)
  end;

  select id into v_notif from public.notifications
  where kind = 'arrival_announced' and entity_id = new.track_id and payload->>'date' = v_date
  order by created_at desc limit 1;

  if v_notif is null then
    if new.status = 'cancelled' then return new; end if;
    perform public.create_notification(
      'arrival_announced', 'track', new.track_id, coalesce(v_name, 'Pista'), v_body,
      jsonb_build_object('slug', v_slug, 'date', v_date, 'coming', v_coming, 'maybe', v_maybe),
      new.user_id, v_recipients);
  else
    update public.notifications
      set body = v_body, created_at = now(),
          payload = payload || jsonb_build_object('coming', v_coming, 'maybe', v_maybe)
      where id = v_notif;
    insert into public.notification_recipients (notification_id, user_id)
      select v_notif, unnest(v_recipients) on conflict do nothing;
    -- Un nuovo arrivo torna "da leggere"; un annullamento aggiorna il numero in silenzio.
    if new.status <> 'cancelled' then
      update public.notification_recipients set read_at = null where notification_id = v_notif;
    end if;
  end if;
  return new;
end $$;
revoke execute on function public.trg_notify_managers_arrival() from public, anon, authenticated;

drop trigger if exists trg_notify_managers_arrival on public.arrivals;
create trigger trg_notify_managers_arrival
  after insert or update of status on public.arrivals
  for each row execute function public.trg_notify_managers_arrival();

-- ── 2) Chi arriva oggi (solo gestori/admin) ───────────────────────────────────
create or replace function public.get_managed_track_arrivals(p_track_id uuid)
returns table (display_name text, public_slug text, status text, updated_at timestamptz)
language sql stable security definer set search_path = public as $$
  select coalesce(nullif(btrim(p.display_name), ''), 'Pilota'),
         case when p.is_public then p.public_slug end,
         a.status::text, a.updated_at
  from public.arrivals a
  join public.profiles p on p.id = a.user_id
  where a.track_id = p_track_id
    and a.arrival_date = (now() at time zone 'Europe/Rome')::date
    and a.status in ('coming', 'maybe')
    and (public.is_track_manager(p_track_id) or public.is_admin())
  order by a.status, a.updated_at;
$$;
revoke execute on function public.get_managed_track_arrivals(uuid) from public, anon;
grant execute on function public.get_managed_track_arrivals(uuid) to authenticated;

-- ── 3) Iscrizioni agli eventi ─────────────────────────────────────────────────
-- Conteggi pubblici (come per gli arrivi: nessun nome).
create or replace function public.get_event_rsvp_summary(p_event_id uuid)
returns table (going int, maybe int)
language sql stable security definer set search_path = public as $$
  select (count(*) filter (where r.status = 'going'))::int,
         (count(*) filter (where r.status = 'maybe'))::int
  from public.events e
  left join public.event_rsvps r on r.event_id = e.id
  where e.id = p_event_id and e.visibility = 'public';
$$;
revoke execute on function public.get_event_rsvp_summary(uuid) from public;
grant execute on function public.get_event_rsvp_summary(uuid) to anon, authenticated;

-- Elenco iscritti degli eventi non ancora finiti di una pista (solo gestori/admin).
create or replace function public.get_managed_track_event_rsvps(p_track_id uuid)
returns table (event_id uuid, event_title text, start_at timestamptz,
               display_name text, public_slug text, status text, updated_at timestamptz)
language sql stable security definer set search_path = public as $$
  select e.id, e.title, e.start_at,
         coalesce(nullif(btrim(p.display_name), ''), 'Pilota'),
         case when p.is_public then p.public_slug end,
         r.status::text, r.updated_at
  from public.events e
  join public.event_rsvps r on r.event_id = e.id and r.status in ('going', 'maybe')
  join public.profiles p on p.id = r.user_id
  where e.track_id = p_track_id
    and coalesce(e.end_at, e.start_at) >= now()
    and (public.is_track_manager(p_track_id) or public.is_admin())
  order by e.start_at, r.status, r.updated_at;
$$;
revoke execute on function public.get_managed_track_event_rsvps(uuid) from public, anon;
grant execute on function public.get_managed_track_event_rsvps(uuid) to authenticated;

-- Notifica raggruppata per evento ai gestori della pista (e a chi l'ha creato).
create or replace function public.trg_notify_managers_rsvp()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_event record; v_slug text; v_recipients uuid[];
  v_going int; v_maybe int; v_body text; v_notif uuid;
begin
  if tg_op = 'UPDATE' and new.status is not distinct from old.status then
    return new;
  end if;

  select id, title, track_id, created_by into v_event from public.events where id = new.event_id;
  if v_event.id is null then return new; end if;
  select slug into v_slug from public.tracks where id = v_event.track_id;

  select array_agg(distinct u) into v_recipients from (
    select m.user_id u from public.track_managers m where m.track_id = v_event.track_id
    union select v_event.created_by
  ) x where u is not null and u is distinct from new.user_id;
  if v_recipients is null then return new; end if;

  select count(*) filter (where status = 'going'), count(*) filter (where status = 'maybe')
    into v_going, v_maybe
  from public.event_rsvps where event_id = new.event_id;

  v_body := case
    when v_going + v_maybe = 0 then 'Nessun iscritto al momento'
    else concat_ws(' · ',
      case when v_going = 1 then '1 iscritto' when v_going > 1 then v_going || ' iscritti' end,
      case when v_maybe > 0 then v_maybe || ' forse' end)
  end;

  select id into v_notif from public.notifications
  where kind = 'event_rsvp' and payload->>'event_id' = new.event_id::text
  order by created_at desc limit 1;

  if v_notif is null then
    if new.status = 'cancelled' then return new; end if;
    perform public.create_notification(
      'event_rsvp', 'track', v_event.track_id, coalesce(v_event.title, 'Evento'), v_body,
      jsonb_build_object('event_id', new.event_id, 'slug', v_slug, 'going', v_going, 'maybe', v_maybe),
      new.user_id, v_recipients);
  else
    update public.notifications
      set body = v_body, created_at = now(),
          payload = payload || jsonb_build_object('going', v_going, 'maybe', v_maybe)
      where id = v_notif;
    insert into public.notification_recipients (notification_id, user_id)
      select v_notif, unnest(v_recipients) on conflict do nothing;
    if new.status <> 'cancelled' then
      update public.notification_recipients set read_at = null where notification_id = v_notif;
    end if;
  end if;
  return new;
end $$;
revoke execute on function public.trg_notify_managers_rsvp() from public, anon, authenticated;

drop trigger if exists trg_notify_managers_rsvp on public.event_rsvps;
create trigger trg_notify_managers_rsvp
  after insert or update of status on public.event_rsvps
  for each row execute function public.trg_notify_managers_rsvp();

-- ── 4) Email serale ai gestori ────────────────────────────────────────────────
create table if not exists public.email_preferences (
  user_id uuid primary key references auth.users (id) on delete cascade,
  digest_enabled boolean not null default true,
  unsubscribe_token uuid not null unique default gen_random_uuid(),
  updated_at timestamptz not null default now()
);
alter table public.email_preferences enable row level security;
drop policy if exists "users manage own email preferences" on public.email_preferences;
create policy "users manage own email preferences" on public.email_preferences
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
revoke all on public.email_preferences from public, anon, authenticated;
-- Il client legge/crea la propria riga e cambia solo l'interruttore: il token
-- di disiscrizione non e' modificabile dall'app.
grant select, insert on public.email_preferences to authenticated;
grant update (digest_enabled, updated_at) on public.email_preferences to authenticated;

-- Righe pronte per l'email: un gestore (con email attiva) per pista con novita':
-- arrivi di oggi oppure iscrizioni cambiate da p_since a eventi non finiti.
-- Solo service_role (la chiama la Edge Function manager-digest).
create or replace function public.manager_digest_rows(p_since timestamptz)
returns table (user_id uuid, email text, display_name text, unsubscribe_token uuid,
               track_name text, track_slug text, arrivals jsonb, events jsonb)
language plpgsql volatile security definer set search_path = public as $$
#variable_conflict use_column
begin
  insert into public.email_preferences (user_id)
    select distinct m.user_id from public.track_managers m
    on conflict do nothing;

  return query
  with today as (select (now() at time zone 'Europe/Rome')::date d),
  arr as (
    select a.track_id,
           jsonb_agg(jsonb_build_object(
             'name', coalesce(nullif(btrim(p.display_name), ''), 'Pilota'),
             'status', a.status) order by a.status, a.updated_at) list
    from public.arrivals a join public.profiles p on p.id = a.user_id, today
    where a.arrival_date = today.d and a.status in ('coming', 'maybe')
    group by a.track_id
  ),
  ev as (
    select e.track_id,
           jsonb_agg(jsonb_build_object(
             'title', e.title, 'start_at', e.start_at,
             'going', (select count(*) from public.event_rsvps r where r.event_id = e.id and r.status = 'going'),
             'maybe', (select count(*) from public.event_rsvps r where r.event_id = e.id and r.status = 'maybe'),
             'new_names', (select coalesce(jsonb_agg(coalesce(nullif(btrim(p.display_name), ''), 'Pilota')), '[]'::jsonb)
                           from public.event_rsvps r join public.profiles p on p.id = r.user_id
                           where r.event_id = e.id and r.status = 'going' and r.updated_at >= p_since)
           ) order by e.start_at) list
    from public.events e
    where coalesce(e.end_at, e.start_at) >= now()
      and exists (select 1 from public.event_rsvps r where r.event_id = e.id and r.updated_at >= p_since)
    group by e.track_id
  )
  select m.user_id, u.email::text,
         coalesce(nullif(btrim(p.display_name), ''), 'gestore'),
         ep.unsubscribe_token, t.name, t.slug,
         coalesce(arr.list, '[]'::jsonb), coalesce(ev.list, '[]'::jsonb)
  from public.track_managers m
  join public.tracks t on t.id = m.track_id
  join auth.users u on u.id = m.user_id
  join public.email_preferences ep on ep.user_id = m.user_id and ep.digest_enabled
  left join public.profiles p on p.id = m.user_id
  left join arr on arr.track_id = m.track_id
  left join ev on ev.track_id = m.track_id
  where u.email is not null and (arr.list is not null or ev.list is not null)
  order by m.user_id, t.name;
end $$;
revoke execute on function public.manager_digest_rows(timestamptz) from public, anon, authenticated;
grant execute on function public.manager_digest_rows(timestamptz) to service_role;

-- Disiscrizione dal link nell'email (la chiama la Edge Function email-unsubscribe).
create or replace function public.email_unsubscribe(p_token uuid)
returns boolean language sql volatile security definer set search_path = public as $$
  with u as (
    update public.email_preferences set digest_enabled = false, updated_at = now()
    where unsubscribe_token = p_token returning 1)
  select exists (select 1 from u);
$$;
revoke execute on function public.email_unsubscribe(uuid) from public, anon, authenticated;
grant execute on function public.email_unsubscribe(uuid) to service_role;
