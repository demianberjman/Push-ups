-- Recordatorios: cada 15 minutos se llama a la función `remind`, que decide a quién avisar.
-- El secreto del cron se guarda en el Vault (nombre: cron_secret) y no queda escrito acá.
create extension if not exists pg_cron;
create extension if not exists pg_net;

select cron.unschedule('recordatorios') where exists (select 1 from cron.job where jobname = 'recordatorios');
select cron.schedule('recordatorios', '*/15 * * * *', $$
  select net.http_post(
    url := 'https://nbhnbogdgmbfogvopdjq.supabase.co/functions/v1/remind',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'cron_secret')),
    body := '{}'::jsonb,
    timeout_milliseconds := 30000)
$$);
