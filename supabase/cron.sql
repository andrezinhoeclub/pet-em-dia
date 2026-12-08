-- =====================================================================
-- PET EM DIA — agenda automática (rode DEPOIS de publicar as funções)
-- Supabase → SQL Editor → cole → troque SEU-PROJETO pelo código do
-- seu projeto (ex: abcdefghijkl, aparece no endereço do painel) → Run.
-- =====================================================================

-- A cada 5 minutos: se ninguém apertou "Já cuidei" em 30 min, avisa o
-- próximo da família.
select cron.unschedule('pet-cascata') where exists (select 1 from cron.job where jobname = 'pet-cascata');
select cron.schedule(
  'pet-cascata',
  '*/5 * * * *',
  $$ select net.http_post(
       url := 'https://zhntqdaffqjxxsugbxpy.supabase.co/functions/v1/cascata',
       headers := '{"Content-Type":"application/json"}'::jsonb,
       body := '{}'::jsonb
     ); $$
);
