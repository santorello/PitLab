-- 2026-11-30 — Notifiche ai gestori (parte A: soli valori enum).
-- Va eseguito PRIMA (e da solo) di 2026-11-30-gestori-B.sql: un valore enum
-- appena aggiunto non e' usabile nella stessa transazione.
alter type public.notification_kind add value if not exists 'arrival_announced';
alter type public.notification_kind add value if not exists 'event_rsvp';
