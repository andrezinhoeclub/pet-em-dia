-- =====================================================================
-- Pet em Dia · MIGRAÇÃO 07 — Área do Parceiro
-- Cole tudo no SQL Editor do Supabase e clique em Run.
-- Pode rodar mais de uma vez.
-- =====================================================================

-- 1) Novos campos da loja
alter table public.parceiros add column if not exists horario text;
-- Todas as promoções (ligadas, desligadas, vencidas). O app continua lendo
-- "ofertas", que agora é preenchido sozinho só com as que valem hoje.
alter table public.parceiros add column if not exists ofertas_todas jsonb;
update public.parceiros set ofertas_todas = ofertas where ofertas_todas is null;
alter table public.parceiros alter column ofertas_todas set default '[]';

create or replace function public.publicar_ofertas() returns trigger
language plpgsql set search_path = public as $$
begin
  new.ofertas_todas := coalesce(new.ofertas_todas, '[]'::jsonb);
  new.ofertas := coalesce((
    select jsonb_agg(o) from jsonb_array_elements(new.ofertas_todas) o
    where coalesce((o->>'ativo')::boolean, true)
      and (nullif(o->>'validade', '') is null or (o->>'validade')::date >= current_date)
  ), '[]'::jsonb);
  return new;
end $$;
drop trigger if exists trg_publicar_ofertas on public.parceiros;
create trigger trg_publicar_ofertas before insert or update on public.parceiros
  for each row execute function public.publicar_ofertas();

-- Tira do app as promoções vencidas todo dia às 3h (horário de Brasília).
do $$ begin
  perform cron.unschedule('ofertas-vencidas');
exception when others then null; end $$;
select cron.schedule('ofertas-vencidas', '0 6 * * *',
  $$update public.parceiros set ofertas_todas = ofertas_todas$$);

-- 2) Equipe de cada parceiro (e-mails do Google que podem entrar na Área do Parceiro)
create table if not exists public.parceiro_equipe (
  parceiro_id uuid not null references public.parceiros(id) on delete cascade,
  email text not null,
  primary key (parceiro_id, email)
);
alter table public.parceiro_equipe enable row level security;
drop policy if exists equipe_admin on public.parceiro_equipe;
create policy equipe_admin on public.parceiro_equipe for all
  using (public.eh_admin()) with check (public.eh_admin());
grant select, insert, update, delete on public.parceiro_equipe to authenticated;

-- 3) Visitas e cliques (o app grava; o parceiro vê os números)
create table if not exists public.parceiro_eventos (
  id bigint generated always as identity primary key,
  parceiro_id uuid not null references public.parceiros(id) on delete cascade,
  tipo text not null check (tipo in ('visita', 'whatsapp', 'rota')),
  user_id uuid default auth.uid(),
  criado_em timestamptz not null default now()
);
create index if not exists parceiro_eventos_idx on public.parceiro_eventos (parceiro_id, criado_em);
alter table public.parceiro_eventos enable row level security;
drop policy if exists eventos_gravar on public.parceiro_eventos;
create policy eventos_gravar on public.parceiro_eventos for insert to authenticated
  with check (user_id = auth.uid());
grant insert on public.parceiro_eventos to authenticated;

-- Qual loja é minha? (pelo e-mail do Google)
create or replace function public.meu_parceiro_id() returns uuid
language sql stable security definer set search_path = public as $$
  select parceiro_id from parceiro_equipe
  where lower(email) = lower(auth.jwt()->>'email') limit 1;
$$;

-- 4) Funções da Área do Parceiro
create or replace function public.parceiro_minha_loja() returns json
language plpgsql stable security definer set search_path = public as $$
declare v uuid := meu_parceiro_id(); r json;
begin
  if v is null then return null; end if;
  select json_build_object('id', p.id, 'tipo', p.tipo, 'nome', p.nome, 'descricao', p.descricao,
         'endereco', p.endereco, 'cidade', p.cidade, 'lat', p.lat, 'lng', p.lng,
         'whatsapp', p.whatsapp, 'horario', p.horario, 'atende_24h', p.atende_24h,
         'domiciliar', p.domiciliar, 'ativo', p.ativo, 'ofertas', p.ofertas_todas,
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
    horario = left(p->>'horario', 80),
    atende_24h = coalesce((p->>'atende_24h')::boolean, false),
    domiciliar = coalesce((p->>'domiciliar')::boolean, false)
  where id = v;
end $$;

create or replace function public.parceiro_salvar_ofertas(p_ofertas jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare v uuid := meu_parceiro_id(); limpas jsonb;
begin
  if v is null then raise exception 'Seu e-mail não está ligado a nenhuma loja.'; end if;
  if jsonb_typeof(p_ofertas) <> 'array' then raise exception 'Lista inválida.'; end if;
  if jsonb_array_length(p_ofertas) > 10 then raise exception 'No máximo 10 promoções por loja.'; end if;
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', coalesce(nullif(o->>'id', ''), 'o' || substr(md5(random()::text), 1, 6)),
      'titulo', left(trim(o->>'titulo'), 60),
      'categoria', left(o->>'categoria', 30),
      'precoDe', nullif(o->>'precoDe', '')::numeric,
      'precoPor', nullif(o->>'precoPor', '')::numeric,
      'descontoPct', nullif(o->>'descontoPct', '')::int,
      'validade', nullif(o->>'validade', ''),
      'ativo', coalesce((o->>'ativo')::boolean, true))), '[]'::jsonb)
    into limpas
    from jsonb_array_elements(p_ofertas) o
   where coalesce(trim(o->>'titulo'), '') <> '';
  update parceiros set ofertas_todas = limpas where id = v;
end $$;

-- Conferir cupom digitado no balcão
create or replace function public.parceiro_conferir_cupom(p_codigo text) returns json
language plpgsql stable security definer set search_path = public as $$
declare v uuid := meu_parceiro_id(); c record; o jsonb;
begin
  if v is null then raise exception 'Seu e-mail não está ligado a nenhuma loja.'; end if;
  select cu.*, split_part(coalesce(nullif(pf.nome, ''), 'Cliente'), ' ', 1) as cliente
    into c from cupons cu left join perfis pf on pf.id = cu.user_id
   where upper(cu.codigo) = upper(trim(p_codigo)) and cu.parceiro_id = v;
  if not found then return json_build_object('achou', false); end if;
  select x into o from parceiros p, jsonb_array_elements(p.ofertas_todas) x
   where p.id = v and x->>'id' = c.oferta_id;
  return json_build_object('achou', true, 'codigo', c.codigo, 'titulo', c.titulo,
    'precoDe', o->'precoDe', 'precoPor', o->'precoPor', 'descontoPct', c.desconto_pct,
    'cliente', c.cliente, 'criado_em', c.criado_em, 'usado', c.usado, 'usado_em', c.usado_em);
end $$;

alter table public.cupons add column if not exists usado_em timestamptz;

create or replace function public.parceiro_usar_cupom(p_codigo text) returns void
language plpgsql security definer set search_path = public as $$
declare v uuid := meu_parceiro_id();
begin
  if v is null then raise exception 'Seu e-mail não está ligado a nenhuma loja.'; end if;
  update cupons set usado = true, usado_em = now()
   where upper(codigo) = upper(trim(p_codigo)) and parceiro_id = v and not usado;
  if not found then raise exception 'Cupom não encontrado ou já usado.'; end if;
end $$;

-- Números do mês
create or replace function public.parceiro_resultados() returns json
language plpgsql stable security definer set search_path = public as $$
declare v uuid := meu_parceiro_id(); ini timestamptz := date_trunc('month', now() at time zone 'America/Sao_Paulo') at time zone 'America/Sao_Paulo';
begin
  if v is null then raise exception 'Seu e-mail não está ligado a nenhuma loja.'; end if;
  return json_build_object(
    'visitas', (select count(distinct (user_id, criado_em::date)) from parceiro_eventos where parceiro_id = v and tipo = 'visita' and criado_em >= ini),
    'whatsapp', (select count(*) from parceiro_eventos where parceiro_id = v and tipo = 'whatsapp' and criado_em >= ini),
    'rota', (select count(*) from parceiro_eventos where parceiro_id = v and tipo = 'rota' and criado_em >= ini),
    'pegos', (select count(*) from cupons where parceiro_id = v and criado_em >= ini),
    'usados', (select count(*) from cupons where parceiro_id = v and usado and coalesce(usado_em, criado_em) >= ini),
    'ultimos', (select coalesce(json_agg(t), '[]') from (
        select cu.titulo, split_part(coalesce(nullif(pf.nome, ''), 'Cliente'), ' ', 1) as cliente,
               coalesce(cu.usado_em, cu.criado_em) as quando
          from cupons cu left join perfis pf on pf.id = cu.user_id
         where cu.parceiro_id = v and cu.usado
         order by coalesce(cu.usado_em, cu.criado_em) desc limit 10) t));
end $$;

-- 5) Quero ser parceiro (pela Área do Parceiro, com o Google da loja)
alter table public.indicacoes add column if not exists origem text not null default 'cliente';
alter table public.indicacoes add column if not exists email text;

create or replace function public.quero_ser_parceiro(p_tipo text, p_nome text, p_cidade text,
                                                     p_telefone text, p_contato text, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Entre com o Google primeiro.'; end if;
  if coalesce(trim(p_nome), '') = '' then raise exception 'Escreva o nome da loja.'; end if;
  if exists (select 1 from indicacoes where user_id = auth.uid() and origem = 'parceiro'
             and criado_em > now() - interval '1 day') then
    raise exception 'Já recebemos seu pedido. Vamos chamar você no WhatsApp.';
  end if;
  insert into indicacoes (user_id, tipo, nome, cidade, telefone, contato, motivo, origem, email)
  values (auth.uid(), case when p_tipo = 'veterinario' then 'veterinario' else 'petshop' end,
          left(trim(p_nome), 80), left(p_cidade, 60), left(p_telefone, 20), left(p_contato, 80),
          left(p_motivo, 300), 'parceiro', auth.jwt()->>'email');
end $$;

grant execute on function public.parceiro_minha_loja(), public.parceiro_salvar_loja(jsonb),
  public.parceiro_salvar_ofertas(jsonb), public.parceiro_conferir_cupom(text),
  public.parceiro_usar_cupom(text), public.parceiro_resultados(),
  public.quero_ser_parceiro(text, text, text, text, text, text) to authenticated;

-- 6) Admin: lista de indicações agora mostra de onde veio e o e-mail
drop function if exists public.admin_indicacoes();
create or replace function public.admin_indicacoes()
returns table (id uuid, tipo text, nome text, cidade text, telefone text, contato text, motivo text,
               situacao text, criado_em timestamptz, quem text, quem_email text, origem text, email text)
language plpgsql stable security definer set search_path = public, auth as $$
begin
  if not eh_admin() then raise exception 'Somente administrador.'; end if;
  return query
    select i.id, i.tipo, i.nome, i.cidade, i.telefone, i.contato, i.motivo, i.situacao, i.criado_em,
           p.nome, u.email::text, i.origem, i.email
    from indicacoes i
    left join perfis p on p.id = i.user_id
    left join auth.users u on u.id = i.user_id
    order by i.criado_em desc;
end $$;
grant execute on function public.admin_indicacoes() to authenticated;

-- 7) Contas da equipe de parceiros nunca entram em "Contas paradas"
create or replace function public.admin_inativos(p_meses int)
returns table (id uuid, nome text, email text, ultimo_uso timestamptz, pets bigint)
language plpgsql stable security definer set search_path = public, auth as $$
begin
  if not eh_admin() then raise exception 'Somente administrador.'; end if;
  if p_meses is null or p_meses < 3 then raise exception 'Mínimo de 3 meses.'; end if;
  return query
    select u.id, p.nome, u.email::text, public.ultimo_uso(u.id),
           (select count(*) from pets x where x.dono_id = u.id)
    from auth.users u
    left join perfis p on p.id = u.id
    where public.ultimo_uso(u.id) < now() - make_interval(months => p_meses)
      and not exists (select 1 from admins a where lower(a.email) = lower(u.email))
      and not exists (select 1 from parceiro_equipe e where lower(e.email) = lower(u.email))
      and not (coalesce(p.plano, 'gratis') = 'plus' and (p.plano_ate is null or p.plano_ate > now()))
      and not exists (
        select 1 from pets x
        join membros_pet m on m.pet_id = x.id and m.user_id <> u.id
        where x.dono_id = u.id
          and public.ultimo_uso(m.user_id) >= now() - make_interval(months => p_meses))
    order by 4;
end $$;
grant execute on function public.admin_inativos(int) to authenticated;
