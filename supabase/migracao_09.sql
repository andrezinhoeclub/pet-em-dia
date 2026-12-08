-- =====================================================================
-- Pet em Dia · MIGRAÇÃO 09 — Horário, emergência 24h e aviso de promoção
-- Cole tudo no SQL Editor do Supabase e clique em Run.
-- =====================================================================

-- 1) Horário por dia e telefone de emergência
-- horarios = {"0": null, "1": ["08:00","19:00"], ... "6": ["08:00","13:00"]}
--            0 = domingo ... 6 = sábado; null = fechado. Vazio = não informado.
alter table public.parceiros add column if not exists horarios jsonb;
alter table public.parceiros add column if not exists emergencia text;

-- 2) Localização aproximada do cliente (bairro) e preferência de aviso
alter table public.perfis add column if not exists lat_aprox numeric(6,2);
alter table public.perfis add column if not exists lng_aprox numeric(6,2);
alter table public.perfis add column if not exists avisos_promo boolean not null default true;
alter table public.perfis add column if not exists ultimo_aviso_promo timestamptz;

-- O app chama ao abrir Parceiros. Guarda só 2 casas (≈ 1 km), nunca o ponto exato.
create or replace function public.salvar_local(p_lat double precision, p_lng double precision)
returns void language sql security definer set search_path = public as $$
  update perfis set lat_aprox = round(p_lat::numeric, 2), lng_aprox = round(p_lng::numeric, 2)
  where id = auth.uid();
$$;
grant execute on function public.salvar_local(double precision, double precision) to authenticated;

-- 3) Área do Parceiro: lê e salva horário e emergência
create or replace function public.parceiro_minha_loja() returns json
language plpgsql stable security definer set search_path = public as $$
declare v uuid := meu_parceiro_id(); r json;
begin
  if v is null then return null; end if;
  select json_build_object('id', p.id, 'tipo', p.tipo, 'nome', p.nome, 'descricao', p.descricao,
         'endereco', p.endereco, 'cidade', p.cidade, 'lat', p.lat, 'lng', p.lng,
         'whatsapp', p.whatsapp, 'horario', p.horario, 'horarios', p.horarios, 'emergencia', p.emergencia,
         'atende_24h', p.atende_24h, 'domiciliar', p.domiciliar, 'ativo', p.ativo, 'ofertas', p.ofertas_todas,
         'equipe', (select coalesce(json_agg(e.email order by e.email), '[]') from parceiro_equipe e where e.parceiro_id = p.id))
    into r from parceiros p where p.id = v;
  return r;
end $$;

create or replace function public.parceiro_salvar_loja(p jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare v uuid := meu_parceiro_id();
begin
  if v is null then raise exception 'Seu e-mail não está ligado a nenhuma loja.'; end if;
  if coalesce(trim(p->>'nome'), '') = '' then raise exception 'Escreva o nome da loja.'; end if;
  update parceiros set
    nome = left(trim(p->>'nome'), 80),
    descricao = left(p->>'descricao', 120),
    endereco = left(p->>'endereco', 160),
    cidade = left(p->>'cidade', 60),
    lat = coalesce((p->>'lat')::double precision, lat),
    lng = coalesce((p->>'lng')::double precision, lng),
    whatsapp = left(regexp_replace(coalesce(p->>'whatsapp', ''), '\D', '', 'g'), 15),
    emergencia = nullif(left(regexp_replace(coalesce(p->>'emergencia', ''), '\D', '', 'g'), 15), ''),
    horario = left(p->>'horario', 80),
    horarios = case when jsonb_typeof(p->'horarios') = 'object' then p->'horarios' else horarios end,
    atende_24h = coalesce((p->>'atende_24h')::boolean, false),
    domiciliar = coalesce((p->>'domiciliar')::boolean, false)
  where id = v;
end $$;

-- 4) Fila de avisos: toda promoção NOVA que entra no ar vira um aviso
create table if not exists public.promo_avisos (
  id bigint generated always as identity primary key,
  parceiro_id uuid not null references public.parceiros(id) on delete cascade,
  oferta_id text not null,
  titulo text,
  criado_em timestamptz not null default now(),
  enviado_em timestamptz,
  unique (parceiro_id, oferta_id)
);
alter table public.promo_avisos enable row level security;  -- sem políticas: só o servidor usa

create or replace function public.enfileirar_promo() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not new.ativo or new.lat is null then return new; end if;
  insert into promo_avisos (parceiro_id, oferta_id, titulo)
  select new.id, o->>'id', o->>'titulo'
    from jsonb_array_elements(new.ofertas) o
   where o->>'id' is not null
     and (tg_op = 'INSERT' or not exists (
           select 1 from jsonb_array_elements(old.ofertas) x where x->>'id' = o->>'id'))
  on conflict do nothing;
  return new;
end $$;
drop trigger if exists trg_enfileirar_promo on public.parceiros;
create trigger trg_enfileirar_promo after insert or update on public.parceiros
  for each row execute function public.enfileirar_promo();

-- Quem recebe: avisos ligados, até 10 km da loja, nenhum aviso nos últimos 7 dias.
-- Usada só pela função "avisar-promocao" (chave de servidor). Marca tudo como enviado.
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
    -- a promoção ainda está no ar?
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
      )
      select alvo.id, alvo.fcm_tokens, 'Promoção nova perto de você! 🐾'::text,
             format('%s (%s km): %s. Toque para pegar o cupom.', a.nome,
                    replace(round(greatest(alvo.km, 0.5)::numeric, 1)::text, '.', ','), a.titulo),
             a.parceiro_id
        from alvo;
  end loop;
end $$;
revoke execute on function public.promo_para_enviar() from public, anon, authenticated;

-- 5) A cada 10 minutos o servidor manda os avisos que estiverem na fila.
do $$ begin
  perform cron.unschedule('pet-promo');
exception when others then null; end $$;
select cron.schedule('pet-promo', '*/10 * * * *',
  $$ select net.http_post(
       url := 'https://zhntqdaffqjxxsugbxpy.supabase.co/functions/v1/avisar-promocao',
       headers := '{"Content-Type":"application/json"}'::jsonb,
       body := '{}'::jsonb
     ); $$);

-- 6) O próprio cliente pode ligar/desligar o aviso de promoção.
grant update (avisos_promo) on public.perfis to authenticated;
