-- =================================================================
-- Pet em Dia · Migração 03
-- 1) Plus pago vale também para o 1º familiar que entrou
-- 2) Indicações de veterinário/petshop feitas pelos clientes
-- Cole tudo no SQL Editor do Supabase e clique em Run.
-- =================================================================

-- ---------- 1) DIVIDIR O PLUS ----------
-- Quem paga o Plus divide com o 1º familiar que entrou na família dele.
-- Os outros familiares seguem o plano normal.
alter table public.membros_pet add column if not exists entrou_em timestamptz not null default now();

-- Plus da própria conta (pago ou liberado no painel).
create or replace function public.plus_proprio(p_user uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select plano = 'plus' and (plano_ate is null or plano_ate > now())
                   from perfis where id = p_user), false);
$$;

-- Só Plus pago divide (cortesia e teste não dividem).
create or replace function public.pode_dividir(p_user uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select plus_proprio(p_user)
     and coalesce((select plano_origem from perfis where id = p_user), '') not in ('cortesia', 'teste');
$$;

-- O 1º familiar que entrou num pet do dono.
create or replace function public.primeiro_familiar(p_dono uuid) returns uuid
language sql stable security definer set search_path = public as $$
  select m.user_id from membros_pet m join pets p on p.id = m.pet_id
  where p.dono_id = p_dono and m.user_id <> p_dono
  order by m.entrou_em, m.ordem limit 1;
$$;

-- Plus de verdade: o próprio OU o presente de quem paga.
create or replace function public.eh_plus(p_user uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select plus_proprio(p_user)
      or exists (select 1 from membros_pet m join pets p on p.id = m.pet_id
                 where m.user_id = p_user and p.dono_id <> p_user
                   and pode_dividir(p.dono_id) and primeiro_familiar(p.dono_id) = p_user);
$$;

-- Situação do meu plano (o app usa isto).
create or replace function public.meu_plano() returns json
language sql stable security definer set search_path = public as $$
  select json_build_object(
    'plus', eh_plus(auth.uid()),
    'proprio', plus_proprio(auth.uid()),
    'pode_dividir', pode_dividir(auth.uid()),
    'dividido_com', (select coalesce(nullif(f.nome, ''), f.email) from perfis f
                     where pode_dividir(auth.uid()) and f.id = primeiro_familiar(auth.uid())),
    'ganhou_de', (select coalesce(nullif(d.nome, ''), d.email) from perfis d
                  where d.id <> auth.uid() and pode_dividir(d.id)
                    and primeiro_familiar(d.id) = auth.uid() limit 1)
  );
$$;
grant execute on function public.meu_plano() to authenticated;

-- ---------- 2) INDICAÇÕES ----------
create table if not exists public.indicacoes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references public.perfis(id) on delete cascade,
  tipo text not null check (tipo in ('petshop', 'veterinario')),
  nome text not null,
  cidade text,
  telefone text,
  contato text,
  motivo text,
  situacao text not null default 'nova',   -- nova, contatado, parceiro, recusou
  criado_em timestamptz not null default now()
);
alter table public.indicacoes enable row level security;

drop policy if exists indicacoes_criar on public.indicacoes;
create policy indicacoes_criar on public.indicacoes for insert to authenticated
  with check (user_id = auth.uid());

drop policy if exists indicacoes_minhas on public.indicacoes;
create policy indicacoes_minhas on public.indicacoes for select to authenticated
  using (user_id = auth.uid() or public.eh_admin());

drop policy if exists indicacoes_admin on public.indicacoes;
create policy indicacoes_admin on public.indicacoes for update to authenticated
  using (public.eh_admin());

drop policy if exists indicacoes_admin_apagar on public.indicacoes;
create policy indicacoes_admin_apagar on public.indicacoes for delete to authenticated
  using (public.eh_admin());

grant select, insert, update, delete on public.indicacoes to authenticated;

-- Painel: lista de indicações com o nome de quem indicou.
create or replace function public.admin_indicacoes()
returns table (id uuid, tipo text, nome text, cidade text, telefone text, contato text,
               motivo text, situacao text, criado_em timestamptz, quem text, quem_email text)
language plpgsql stable security definer set search_path = public as $$
begin
  if not eh_admin() then raise exception 'Somente administrador.'; end if;
  return query
    select i.id, i.tipo, i.nome, i.cidade, i.telefone, i.contato, i.motivo, i.situacao,
           i.criado_em, p.nome, p.email
    from indicacoes i left join perfis p on p.id = i.user_id
    order by i.criado_em desc;
end $$;
grant execute on function public.admin_indicacoes() to authenticated;
