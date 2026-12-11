-- Migração 14: aviso no celular do admin quando alguém pede para ser parceiro.

create table if not exists public.avisos_admin (
  id bigserial primary key,
  titulo text not null,
  corpo text not null,
  criado_em timestamptz not null default now(),
  enviado_em timestamptz
);
alter table public.avisos_admin enable row level security;  -- ninguém lê pelo app

-- Quando chega um "Quero ser parceiro", entra na fila e chama o envio na hora
create or replace function public.enfileirar_aviso_admin()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.origem = 'parceiro' then
    insert into avisos_admin (titulo, corpo)
    values ('🏪 Novo parceiro querendo entrar',
            coalesce(new.nome, 'Uma loja') || coalesce(' · ' || new.cidade, '') ||
            coalesce(' · ' || new.telefone, '') || '. Veja em Indicações no admin.');
    begin
      perform net.http_post(
        url := 'https://zhntqdaffqjxxsugbxpy.supabase.co/functions/v1/avisar-admin',
        headers := '{"Content-Type":"application/json"}'::jsonb, body := '{}'::jsonb);
    exception when others then null; end;
  end if;
  return new;
end $$;
drop trigger if exists aviso_admin_parceiro on public.indicacoes;
create trigger aviso_admin_parceiro after insert on public.indicacoes
  for each row execute function public.enfileirar_aviso_admin();

-- A função de envio pega os avisos pendentes e os celulares dos admins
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
end $$;
revoke all on function public.admin_para_enviar() from public, anon, authenticated;
grant execute on function public.admin_para_enviar() to service_role;

-- Segurança: se o envio na hora falhar, tenta de novo a cada 10 minutos
do $$ begin perform cron.unschedule('avisos-admin'); exception when others then null; end $$;
select cron.schedule('avisos-admin', '*/10 * * * *',
  $$ select net.http_post(
       url := 'https://zhntqdaffqjxxsugbxpy.supabase.co/functions/v1/avisar-admin',
       headers := '{"Content-Type":"application/json"}'::jsonb, body := '{}'::jsonb)
     where exists (select 1 from public.avisos_admin where enviado_em is null); $$);
