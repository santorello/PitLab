-- 2026-11-30 — Gestori (parte C): pianificazione dell'email serale.
-- Prerequisiti: parte B eseguita, Edge Functions manager-digest ed
-- email-unsubscribe pubblicate (verify_jwt = false), secret RESEND_API_KEY.
-- Il segreto per chiamare manager-digest viene generato DENTRO il DB (Vault):
-- non compare qui e non va copiato da nessuna parte.
-- Per dev sostituire l'URL di prod con https://mqieterttnqdtdguaqoe.supabase.co

create extension if not exists pg_net;

select vault.create_secret(gen_random_uuid()::text, 'manager_digest_cron_secret')
where not exists (select 1 from vault.secrets where name = 'manager_digest_cron_secret');

select vault.create_secret('https://klfjvyytubiorqzfisdu.supabase.co', 'project_url')
where not exists (select 1 from vault.secrets where name = 'project_url');

-- La Edge Function confronta l'header con il Vault tramite questa funzione.
create or replace function public.cron_secret_ok(p_secret text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from vault.decrypted_secrets
                 where name = 'manager_digest_cron_secret' and decrypted_secret = p_secret);
$$;
revoke execute on function public.cron_secret_ok(text) from public, anon, authenticated;
grant execute on function public.cron_secret_ok(text) to service_role;

-- Ogni sera alle 18:00 UTC = 19:00 in inverno, 20:00 con l'ora legale.
select cron.unschedule('manager-digest')
where exists (select 1 from cron.job where jobname = 'manager-digest');
select cron.schedule('manager-digest', '0 18 * * *', $cron$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url')
           || '/functions/v1/manager-digest',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets
                        where name = 'manager_digest_cron_secret')),
    body := '{}'::jsonb);
$cron$);
