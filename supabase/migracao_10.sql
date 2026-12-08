-- =====================================================================
-- Pet em Dia · MIGRAÇÃO 10 — Histórico de avisos (sininho 🔔)
-- Cole tudo no SQL Editor do Supabase e clique em Run.
-- Não precisa mexer em nenhuma Edge Function: o próprio banco anota.
-- =====================================================================

create table if not exists public.avisos_historico (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  tipo text not null,            -- achado | cascata | cuidado | promo
  titulo text not null,
  corpo text,
  telefone text,
  pet_id uuid references public.pets(id) on delete cascade,
  parceiro_id uuid references public.parceiros(id) on delete set null,
  lido boolean not null default false,
  criado_em timestamptz not null default now()
);
create index if not exists avisos_historico_idx on public.avisos_historico (user_id, criado_em desc);
alter table public.avisos_historico enable row level security;  -- só pelas funções abaixo

-- 1) Pet achado pelo QR → todos da família
create or replace function public.historico_achado() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_nome text;
begin
  select nome into v_nome from pets where id = new.pet_id;
  insert into avisos_historico (user_id, tipo, titulo, corpo, telefone, pet_id)
  select m.user_id, 'achado', '🐾 Acharam o ' || coalesce(v_nome, 'seu pet') || '!',
         coalesce(new.nome, 'Alguém') || ': "' || coalesce(new.mensagem, '') || '"',
         nullif(new.telefone, ''), new.pet_id
    from membros_pet m where m.pet_id = new.pet_id;
  return new;
end $$;
drop trigger if exists trg_historico_achado on public.achados;
create trigger trg_historico_achado after insert on public.achados
  for each row execute function public.historico_achado();

-- 2) Remédio atrasado (cascata) e "fulano cuidou"
create or replace function public.historico_lembrete() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_pet text; v_quem uuid; v_anterior text; v_hoje date := (now() at time zone 'America/Sao_Paulo')::date;
begin
  select nome into v_pet from pets where id = new.pet_id;

  -- a cascata subiu de nível hoje → anota para quem recebeu o aviso
  if new.cascata_dia = v_hoje and new.cascata_nivel > 0
     and (old.cascata_dia is distinct from new.cascata_dia or new.cascata_nivel > old.cascata_nivel) then
    select user_id into v_quem from membros_pet where pet_id = new.pet_id order by ordem offset new.cascata_nivel limit 1;
    select nome into v_anterior from membros_pet where pet_id = new.pet_id order by ordem offset new.cascata_nivel - 1 limit 1;
    if v_quem is not null then
      insert into avisos_historico (user_id, tipo, titulo, corpo, pet_id)
      values (v_quem, 'cascata', '💊 ' || coalesce(v_pet, 'Pet') || ' ainda sem remédio',
              coalesce(nullif(v_anterior, ''), 'O tutor') || ' não marcou o remédio das ' || coalesce(new.horario, '') || '.',
              new.pet_id);
    end if;
  end if;

  -- alguém apertou "Já cuidei" → anota para o resto da família
  if new.ultima_confirmacao is not null and new.ultima_confirmacao is distinct from old.ultima_confirmacao then
    insert into avisos_historico (user_id, tipo, titulo, corpo, pet_id)
    select m.user_id, 'cuidado',
           '✔ ' || coalesce(nullif(new.ultima_confirmacao_por, ''), 'Alguém') || ' cuidou do ' || coalesce(v_pet, 'pet'),
           coalesce(nullif(new.titulo, ''), new.tipo) || ' · ' ||
             to_char(new.ultima_confirmacao at time zone 'America/Sao_Paulo', 'DD/MM "às" HH24:MI'),
           new.pet_id
      from membros_pet m
     where m.pet_id = new.pet_id and m.user_id is distinct from auth.uid();
  end if;
  return new;
end $$;
drop trigger if exists trg_historico_lembrete on public.lembretes;
create trigger trg_historico_lembrete after update on public.lembretes
  for each row execute function public.historico_lembrete();

-- 3) Promoção perto de você: mesma função de antes, agora anotando no histórico
create or replace function public.promo_para_enviar()
returns table (user_id uuid, tokens text[], titulo text, corpo text, parceiro_id uuid)
language plpgsql security definer set search_path = public as $$
declare a record;
begin
  for a in
    select pa.id, pa.parceiro_id, pa.titulo, p.nome, p.lat, p.lng, p.ofertas
      from promo_avisos pa join parceiros p on p.id = pa.parceiro_id
     where pa.enviado_em is null and pa.criado_em > now() - interval '2 days' and p.ativo
     order by pa.criado_em
  loop
    update promo_avisos set enviado_em = now() where id = a.id;
    continue when not exists (select 1 from jsonb_array_elements(a.ofertas) o
                               where o->>'titulo' = a.titulo);
    return query
      with alvo as (
        update perfis pf set ultimo_aviso_promo = now()
         where pf.avisos_promo and pf.lat_aprox is not null
           and coalesce(array_length(pf.fcm_tokens, 1), 0) > 0
           and (pf.ultimo_aviso_promo is null or pf.ultimo_aviso_promo < now() - interval '7 days')
           and 6371 * 2 * asin(sqrt(
                 power(sin(radians((pf.lat_aprox - a.lat) / 2)), 2) +
                 cos(radians(a.lat)) * cos(radians(pf.lat_aprox)) *
                 power(sin(radians((pf.lng_aprox - a.lng) / 2)), 2))) <= 10
        returning pf.id, pf.fcm_tokens,
          6371 * 2 * asin(sqrt(
                 power(sin(radians((pf.lat_aprox - a.lat) / 2)), 2) +
                 cos(radians(a.lat)) * cos(radians(pf.lat_aprox)) *
                 power(sin(radians((pf.lng_aprox - a.lng) / 2)), 2))) as km
      ),
      msg as (
        select alvo.id as uid, alvo.fcm_tokens as tk,
               format('%s (%s km): %s. Toque para pegar o cupom.', a.nome,
                      replace(round(greatest(alvo.km, 0.5)::numeric, 1)::text, '.', ','), a.titulo) as txt
          from alvo
      ),
      anota as (
        insert into avisos_historico (user_id, tipo, titulo, corpo, parceiro_id)
        select msg.uid, 'promo', '🏷️ Promoção nova perto de você', msg.txt, a.parceiro_id from msg
      )
      select msg.uid, msg.tk, 'Promoção nova perto de você! 🐾'::text, msg.txt, a.parceiro_id from msg;
  end loop;
end $$;
revoke execute on function public.promo_para_enviar() from public, anon, authenticated;
grant execute on function public.promo_para_enviar() to service_role;

-- 4) O app lê: "Pet achado" para todos (30 dias); o resto só no Plus (últimos 20).
create or replace function public.meus_avisos() returns json
language plpgsql security definer set search_path = public as $$
declare v_plus boolean := eh_plus(auth.uid());
begin
  return json_build_object(
    'plus', v_plus,
    'avisos', (select coalesce(json_agg(t order by t.criado_em desc), '[]') from (
        (select id, tipo, titulo, corpo, telefone, pet_id, parceiro_id, lido, criado_em
           from avisos_historico
          where user_id = auth.uid() and tipo = 'achado' and criado_em > now() - interval '30 days'
          order by criado_em desc limit 20)
        union all
        (select id, tipo, titulo, corpo, telefone, pet_id, parceiro_id, lido, criado_em
           from avisos_historico
          where user_id = auth.uid() and tipo <> 'achado' and v_plus
          order by criado_em desc limit 20)) t),
    'escondidos', case when v_plus then 0 else
        (select count(*) from avisos_historico where user_id = auth.uid() and tipo <> 'achado') end);
end $$;

create or replace function public.avisos_nao_lidos() returns int
language sql stable security definer set search_path = public as $$
  select count(*)::int from avisos_historico
   where user_id = auth.uid() and not lido
     and (tipo = 'achado' or eh_plus(auth.uid()))
     and criado_em > now() - interval '30 days';
$$;

create or replace function public.marcar_avisos_lidos() returns void
language sql security definer set search_path = public as $$
  update avisos_historico set lido = true where user_id = auth.uid() and not lido;
$$;

grant execute on function public.meus_avisos(), public.avisos_nao_lidos(),
  public.marcar_avisos_lidos() to authenticated;

-- 5) Limpeza: guarda no máximo 60 dias (todo dia às 3h10)
do $$ begin
  perform cron.unschedule('avisos-limpeza');
exception when others then null; end $$;
select cron.schedule('avisos-limpeza', '10 6 * * *',
  $$delete from public.avisos_historico where criado_em < now() - interval '60 days'$$);
