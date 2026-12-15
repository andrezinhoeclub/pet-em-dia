-- Migração 19: PRESENTE de 7 dias de Plus para quem já instalou o app (e não tem Plus),
-- com aviso no celular de cada um. Roda UMA vez só.

-- 1) Fila de avisos gerais (usa a mesma função avisar-admin para enviar).
create table if not exists public.avisos_gerais (
  id bigserial primary key,
  user_id uuid not null references public.perfis(id) on delete cascade,
  titulo text not null,
  corpo text not null,
  criado_em timestamptz not null default now(),
  enviado_em timestamptz
);
alter table public.avisos_gerais enable row level security;

-- 2) A função de envio passa a mandar também os avisos gerais.
drop function if exists public.admin_para_enviar();
create or replace function public.admin_para_enviar()
returns table (user_id uuid, tokens text[], titulo text, corpo text)
language plpgsql security definer set search_path = public as $$
declare pend record;
begin
  for pend in update avisos_admin set enviado_em = now()
              where enviado_em is null returning avisos_admin.titulo, avisos_admin.corpo loop
    return query
      select p.id, p.fcm_tokens, pend.titulo, pend.corpo
      from perfis p join admins a on lower(a.email) = lower(p.email)
      where coalesce(array_length(p.fcm_tokens, 1), 0) > 0;
  end loop;
  return query
    with g as (
      update avisos_gerais ag set enviado_em = now()
       where ag.id in (select id from avisos_gerais where enviado_em is null order by id limit 300)
      returning ag.user_id, ag.titulo, ag.corpo
    )
    select g.user_id, p.fcm_tokens, g.titulo, g.corpo
      from g join perfis p on p.id = g.user_id
     where coalesce(array_length(p.fcm_tokens, 1), 0) > 0;
end $$;
revoke all on function public.admin_para_enviar() from public, anon, authenticated;
grant execute on function public.admin_para_enviar() to service_role;

-- 3) Quem ganha: usa o app de verdade, não tem Plus ativo, não é admin nem loja parceira.
drop table if exists public.ganhadores_presente;
create table public.ganhadores_presente as
  select p.id from perfis p
   where not plus_proprio(p.id)
     and not exists (select 1 from admins a where lower(a.email) = lower(p.email))
     and not exists (select 1 from parceiro_equipe e where lower(e.email) = lower(p.email))
     and (exists (select 1 from pets x where x.dono_id = p.id)
          or coalesce(array_length(p.fcm_tokens, 1), 0) > 0
          or p.lat_aprox is not null);

update perfis set plano = 'plus', plano_ate = now() + interval '7 days',
       plano_origem = 'teste', plano_motivo = 'Presente: 7 dias de Plus'
 where id in (select id from ganhadores_presente);

insert into avisos_gerais (user_id, titulo, corpo)
select id, '🎁 Um presente pra você e seu pet!',
       'Você ganhou 7 dias de Plus grátis 🐾 Pets ilimitados, alerta de pet perdido, '
       || 'carteirinha em PDF e muito mais. Aproveita, que o rabinho já tá abanando! 🐶🐱'
  from ganhadores_presente;

insert into avisos_historico (user_id, tipo, titulo, corpo)
select id, 'cuidado', '🎁 Você ganhou 7 dias de Plus grátis',
       'Pets ilimitados, alerta de pet perdido, carteirinha em PDF e muito mais. Aproveite! 🐾'
  from ganhadores_presente;

-- 4) O agendamento de 10 em 10 min também olha a fila geral (termina o que faltar).
do $$ begin perform cron.unschedule('avisos-admin'); exception when others then null; end $$;
select cron.schedule('avisos-admin', '*/10 * * * *',
  $c$ select net.http_post(
       url := 'https://zhntqdaffqjxxsugbxpy.supabase.co/functions/v1/avisar-admin',
       headers := '{"Content-Type":"application/json"}'::jsonb, body := '{}'::jsonb)
     where exists (select 1 from public.avisos_admin where enviado_em is null)
        or exists (select 1 from public.avisos_gerais where enviado_em is null); $c$);

-- 5) Manda agora e mostra quantas pessoas ganharam.
drop table public.ganhadores_presente;
select net.http_post(
  url := 'https://zhntqdaffqjxxsugbxpy.supabase.co/functions/v1/avisar-admin',
  headers := '{"Content-Type":"application/json"}'::jsonb, body := '{}'::jsonb);
select count(*) as ganharam_o_presente from perfis where plano_motivo = 'Presente: 7 dias de Plus';
