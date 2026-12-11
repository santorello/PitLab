-- 2026-11-30 — Foto delle piste in vetrina (home + feed).
-- 1) home_trending_tracks / home_featured_track: + image_url (copertina) e
--    gallery_path (prima foto della galleria, ripiego se manca la copertina).
-- 2) activity_feed: nuovo evento 'track_photos' — le foto caricate nello stesso
--    giorno (ora di Roma) per una pista diventano UN evento, con al massimo 4
--    percorsi nel payload (miniature) e il totale in photo_count.
-- Solo CREATE OR REPLACE VIEW con colonne aggiunte in coda: grant invariati.
-- Idempotente. Applicato su dev il 2026-11-30; su prod da SQL Editor.

create or replace view public.home_trending_tracks with (security_invoker = true) as
 WITH events_30d AS (
         SELECT e_1.track_id,
            (count(*))::integer AS events_30d
           FROM events e_1
          WHERE ((e_1.visibility = 'public'::event_visibility) AND (e_1.start_at >= timezone('utc'::text, now())) AND (e_1.start_at < (timezone('utc'::text, now()) + '30 days'::interval)))
          GROUP BY e_1.track_id
        ), updates_14d AS (
         SELECT h.track_id,
            (count(*))::integer AS updates_14d
           FROM track_status_history h
          WHERE (h.updated_at >= (timezone('utc'::text, now()) - '14 days'::interval))
          GROUP BY h.track_id
        )
 SELECT t.id,
    t.slug,
    t.name,
    t.city,
    t.short_description,
    COALESCE((s.status)::text, 'unknown'::text) AS status,
    COALESCE(arrivals.arrivals_today, 0) AS arrivals_today,
    COALESCE(e.events_30d, 0) AS events_30d,
    (get_track_follower_count(t.id))::integer AS followers_count,
    COALESCE(u.updates_14d, 0) AS updates_14d,
    ((((
        CASE COALESCE((s.status)::text, 'unknown'::text)
            WHEN 'open'::text THEN 30
            WHEN 'wet'::text THEN 10
            ELSE 0
        END + (COALESCE(arrivals.arrivals_today, 0) * 5)) + (COALESCE(e.events_30d, 0) * 4)) + (get_track_follower_count(t.id))::integer) + (COALESCE(u.updates_14d, 0) * 2)) AS trend_score,
    NULLIF(btrim(t.image_url), ''::text) AS image_url,
    (SELECT m.storage_path FROM track_media m
      WHERE m.track_id = t.id AND m.media_type = 'gallery'
      ORDER BY m.sort_order, m.created_at LIMIT 1) AS gallery_path
   FROM ((((tracks t
     LEFT JOIN track_status_current s ON ((s.track_id = t.id)))
     LEFT JOIN events_30d e ON ((e.track_id = t.id)))
     LEFT JOIN updates_14d u ON ((u.track_id = t.id)))
     LEFT JOIN LATERAL ( SELECT ((summary.coming_count + summary.maybe_count))::integer AS arrivals_today
           FROM get_public_track_arrival_summary(t.id, (timezone('Europe/Rome'::text, now()))::date) summary(coming_count, maybe_count, cancelled_count)) arrivals ON (true))
  WHERE ((t.is_public = true) AND (t.approval_status = 'approved'::approval_status));

create or replace view public.home_featured_track with (security_invoker = true) as
 SELECT id, slug, name, city, short_description, status, arrivals_today,
    events_30d, followers_count, updates_14d, trend_score,
    image_url, gallery_path
   FROM home_trending_tracks
  ORDER BY trend_score DESC, name
 LIMIT 1;

create or replace view public.activity_feed with (security_invoker = true) as
 SELECT 'track'::text AS actor_type,
    t.id AS actor_id,
    t.name AS actor_name,
    t.slug AS actor_slug,
    t.city AS actor_city,
    'track_status'::text AS event_type,
        CASE h.status
            WHEN 'open'::track_status_kind THEN '🟢 Pista aperta'::text
            WHEN 'wet'::track_status_kind THEN '🔵 Pista bagnata'::text
            WHEN 'closed'::track_status_kind THEN '🔴 Pista chiusa'::text
            WHEN 'limited'::track_status_kind THEN '🟡 Pista limitata'::text
            WHEN 'coming'::track_status_kind THEN '🚗 Piloti in arrivo'::text
            WHEN 'info'::track_status_kind THEN 'ℹ️ Aggiornamento scheda'::text
            ELSE '⚪ Stato aggiornato'::text
        END AS title,
    COALESCE(h.message, t.name) AS subtitle,
    jsonb_build_object('status', h.status, 'message', h.message, 'slug', t.slug, 'image_url', NULLIF((to_jsonb(t.*) ->> 'image_url'::text), ''::text)) AS payload,
    h.updated_at AS created_at
   FROM (track_status_history h
     JOIN tracks t ON ((t.id = h.track_id)))
  WHERE ((t.is_public = true) AND (t.approval_status = 'approved'::approval_status))
UNION ALL
 SELECT 'track'::text AS actor_type,
    t.id AS actor_id,
    t.name AS actor_name,
    t.slug AS actor_slug,
    t.city AS actor_city,
    'track_event'::text AS event_type,
    ('🏁 '::text || e.title) AS title,
    to_char((e.start_at AT TIME ZONE 'Europe/Rome'::text), 'DD Mon YYYY HH24:MI'::text) AS subtitle,
    jsonb_build_object('event_id', e.id, 'start_at', e.start_at, 'end_at', e.end_at, 'description', e.description, 'slug', t.slug, 'image_url', NULLIF((to_jsonb(t.*) ->> 'image_url'::text), ''::text)) AS payload,
    e.created_at
   FROM (events e
     JOIN tracks t ON ((t.id = e.track_id)))
  WHERE ((t.is_public = true) AND (t.approval_status = 'approved'::approval_status) AND ((e.visibility = 'public'::event_visibility) OR (e.visibility IS NULL)))
UNION ALL
 SELECT 'track'::text AS actor_type,
    t.id AS actor_id,
    t.name AS actor_name,
    t.slug AS actor_slug,
    t.city AS actor_city,
    'track_photos'::text AS event_type,
    '📷 Nuove foto della pista'::text AS title,
    t.name AS subtitle,
    jsonb_build_object('slug', t.slug, 'photo_count', count(*),
      'image_paths', to_jsonb((array_agg(m.storage_path ORDER BY m.sort_order, m.created_at))[1:4])) AS payload,
    max(m.created_at) AS created_at
   FROM (track_media m
     JOIN tracks t ON ((t.id = m.track_id)))
  WHERE ((m.media_type = 'gallery') AND (t.is_public = true) AND (t.approval_status = 'approved'::approval_status))
  GROUP BY t.id, ((m.created_at AT TIME ZONE 'Europe/Rome'::text))::date
UNION ALL
 SELECT 'community'::text AS actor_type,
    ce.id AS actor_id,
    COALESCE(ce.creator_label, 'Community'::text) AS actor_name,
    NULL::text AS actor_slug,
    ce.location AS actor_city,
    'community_event'::text AS event_type,
    ('🎉 '::text || ce.title) AS title,
    ((COALESCE(ce.location, ''::text) || ' · '::text) || to_char((ce.starts_at AT TIME ZONE 'Europe/Rome'::text), 'DD Mon YYYY'::text)) AS subtitle,
    jsonb_build_object('event_id', ce.id, 'starts_at', ce.starts_at, 'location', ce.location, 'note', ce.note, 'badge', ce.badge, 'image_urls', ce.image_urls) AS payload,
    ce.created_at
   FROM community_events ce
UNION ALL
 SELECT 'spot'::text AS actor_type,
    s.id AS actor_id,
    s.title AS actor_name,
    s.slug AS actor_slug,
    s.city AS actor_city,
    'new_spot'::text AS event_type,
    ('📍 Nuovo spot: '::text || s.title) AS title,
    ((s.city || ' · '::text) || s.category) AS subtitle,
    jsonb_build_object('slug', s.slug, 'category', s.category, 'best_for', s.best_for, 'surface', s.surface, 'image_urls', s.image_urls) AS payload,
    s.created_at
   FROM public_spots s
  ORDER BY 10 DESC;
