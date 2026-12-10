-- =====================================================================
-- Pet em Dia · MIGRAÇÃO 12 — Pet perdido, emergência, peso, sintomas, estoque
-- Cole tudo no SQL Editor do Supabase e clique em Run.
-- =====================================================================

-- 1) Prontuário de emergência (fica no próprio pet)
alter table public.pets add column if not exists emergencia jsonb not null default '{}';

-- 2) Peso ao longo do tempo
create table if not exists public.pet_pesos (
  id bigint generated always as identity primary key,
  pet_id uuid not null references public.pets(id) on delete cascade,
  kg numeric(5,2) not null check (kg > 0 and kg < 200),
  data date not null default current_date,
  criado_em timestamptz not null default now()
);
create index if not exists pet_pesos_idx on public.pet_pesos (pet_id, data);

-- 3) Diário de sintomas (com fotos)
create table if not exists public.pet_sintomas (
  id bigint generated always as identity primary key,
  pet_id uuid not null references public.pets(id) on delete cascade,
  user_id uuid default auth.uid(),
  texto text not null default '',
  etiquetas text[] not null default '{}',
  fotos text[] not null default '{}',
  criado_em timestamptz not null default now()
);
create index if not exists pet_sintomas_idx on public.pet_sintomas (pet_id, criado_em desc);

-- 4) Estoque de tudo (ração, tapete, petisco...) e custo do mês
create table if not exists public.pet_estoque (
  id bigint generated always as identity primary key,
  pet_id uuid not null references public.pets(id) on delete cascade,
  item text not null,
  emoji text not null default '📦',
  comprado_em date not null default current_date,
  dura_dias int not null check (dura_dias between 1 and 365),
  preco numeric(8,2),
  criado_em timestamptz not null default now()
);

-- 5) Pet perdido
create table if not exists public.pet_perdido (
  id bigint generated always as identity primary key,
  pet_id uuid not null references public.pets(id) on delete cascade,
  lat double precision not null,
  lng double precision not null,
  local_texto text,
  descricao text,
  criado_em timestamptz not null default now(),
  enviado_em timestamptz,
  encontrado_em timestamptz
);

-- Quem é da família do pet pode ver e mexer
do $$
declare t text;
begin
  foreach t in array array['pet_pesos','pet_sintomas','pet_estoque','pet_perdido'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists familia on public.%I', t);
    execute format('create policy familia on public.%I for all using (public.eh_membro(pet_id)) with check (public.eh_membro(pet_id))', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
  end loop;
end $$;

-- "Meu pet sumiu!" (Plus). Grava e o robô avisa quem está a até 3 km.
create or replace function public.avisar_perdido(p_pet uuid, p_lat double precision, p_lng double precision,
                                                 p_local text, p_descricao text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not eh_membro(p_pet) then raise exception 'Pet não encontrado.'; end if;
  if not eh_plus(auth.uid()) then raise exception 'O Modo Pet Perdido é do Plus.'; end if;
  if exists (select 1 from pet_perdido where pet_id = p_pet and encontrado_em is null
             and criado_em > now() - interval '6 hours') then
    raise exception 'Os vizinhos já foram avisados. Dá para avisar de novo daqui a 6 horas.';
  end if;
  insert into pet_perdido (pet_id, lat, lng, local_texto, descricao)
  values (p_pet, p_lat, p_lng, left(p_local, 120), left(p_descricao, 200));
end $$;

create or replace function public.pet_encontrado(p_pet uuid) returns void
language sql security definer set search_path = public as $$
  update pet_perdido set encontrado_em = now()
   where pet_id = p_pet and encontrado_em is null and eh_membro(p_pet);
$$;
grant execute on function public.avisar_perdido(uuid, double precision, double precision, text, text),
  public.pet_encontrado(uuid) to authenticated;

-- 6) Página do QR: agora mostra também a emergência (sem telefone do tutor)
--    e se o pet está sumido.
drop function if exists public.pet_publico(text);
create or replace function public.pet_publico(p_qr text)
returns table (nome text, foto_url text, especie text, raca text, emergencia jsonb,
               sumido boolean, sumiu_em timestamptz, visto_em text)
language sql stable security definer set search_path = public as $$
  select p.nome, p.foto_url, p.especie, p.raca,
         jsonb_strip_nulls(jsonb_build_object(
           'tipo_sangue', p.emergencia->>'tipo_sangue', 'alergias', p.emergencia->>'alergias',
           'nao_pode', p.emergencia->>'nao_pode', 'remedio', p.emergencia->>'remedio',
           'vet_nome', p.emergencia->>'vet_nome', 'vet_fone', p.emergencia->>'vet_fone')),
         pp.id is not null, pp.criado_em, pp.local_texto
    from pets p
    left join lateral (select * from pet_perdido x where x.pet_id = p.id and x.encontrado_em is null
                        and x.criado_em > now() - interval '30 days' order by x.criado_em desc limit 1) pp on true
   where p.qr_id = upper(p_qr);
$$;
grant execute on function public.pet_publico(text) to anon, authenticated;

-- 7) O robô de avisos (avisar-promocao) agora manda também o alerta de pet perdido.
drop function if exists public.promo_para_enviar();
create or replace function public.promo_para_enviar()
returns table (user_id uuid, tokens text[], titulo text, corpo text, parceiro_id text)
language plpgsql security definer set search_path = public as $$
declare a record;
begin
  -- 1º) Pet perdido: avisa TODOS que estão a até 3 km (grátis ou Plus), menos a família.
  for a in
    select pp.id, pp.pet_id, pp.lat, pp.lng, pp.local_texto, pp.descricao, p.nome, p.raca, p.especie, p.qr_id
      from pet_perdido pp join pets p on p.id = pp.pet_id
     where pp.enviado_em is null and pp.encontrado_em is null and pp.criado_em > now() - interval '1 day'
  loop
    update pet_perdido set enviado_em = now() where id = a.id;
    return query
      select pf.id, pf.fcm_tokens,
             ('🆘 ' || case when a.especie = 'gato' then 'Gato' else 'Cachorro' end || ' sumiu perto de você!')::text,
             format('%s (%s) visto por último: %s. %s Toque se viu.', a.nome, a.raca,
                    coalesce(nullif(a.local_texto, ''), 'perto de você'), coalesce(a.descricao || '.', '')),
             ('PERDIDO:' || a.qr_id)::text
        from perfis pf
       where pf.lat_aprox is not null
         and coalesce(array_length(pf.fcm_tokens, 1), 0) > 0
         and not exists (select 1 from membros_pet m where m.pet_id = a.pet_id and m.user_id = pf.id)
         and 6371 * 2 * asin(sqrt(
               power(sin(radians((pf.lat_aprox - a.lat) / 2)), 2) +
               cos(radians(a.lat)) * cos(radians(pf.lat_aprox)) *
               power(sin(radians((pf.lng_aprox - a.lng) / 2)), 2))) <= 3;
  end loop;

  -- 2º) Promoções (só Plus, como antes)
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
         where pf.avisos_promo and pf.lat_aprox is not null and eh_plus(pf.id)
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
      select msg.uid, msg.tk, 'Promoção nova perto de você! 🐾'::text, msg.txt, a.parceiro_id::text from msg;
  end loop;
end $$;
revoke execute on function public.promo_para_enviar() from public, anon, authenticated;
grant execute on function public.promo_para_enviar() to service_role;
