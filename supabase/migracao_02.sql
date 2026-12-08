-- =====================================================================
-- PET EM DIA — MIGRAÇÃO 02
-- Editar/guardar/excluir pet, Plus com validade, administrador,
-- veterinários parceiros. Pode rodar mais de uma vez.
-- =====================================================================

-- ---------- PERFIS: e-mail, validade e origem do Plus ----------
alter table public.perfis add column if not exists email text;
alter table public.perfis add column if not exists plano_ate timestamptz;      -- null = sem prazo
alter table public.perfis add column if not exists plano_origem text;          -- cortesia | teste | google_play
alter table public.perfis add column if not exists plano_motivo text;          -- só o admin vê

update public.perfis p set email = u.email from auth.users u where u.id = p.id and p.email is null;

create or replace function public.criar_perfil() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.perfis (id, nome, email)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name', ''), new.email)
  on conflict (id) do update set email = excluded.email;
  return new;
end $$;

-- Plus vale só dentro da validade.
create or replace function public.eh_plus(p_user uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select plano = 'plus' and (plano_ate is null or plano_ate > now())
                   from perfis where id = p_user), false);
$$;

-- ---------- ADMINISTRADORES ----------
create table if not exists public.admins (
  email text primary key
);
alter table public.admins enable row level security;
-- (sem políticas: ninguém lê pela API; só as funções abaixo)

create or replace function public.eh_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from admins where lower(email) = lower(auth.jwt()->>'email'));
$$;
grant execute on function public.eh_admin() to authenticated;

-- ---------- PETS: guardado (faleceu/doado) ----------
alter table public.pets add column if not exists status text not null default 'ativo'
  check (status in ('ativo','faleceu','doado'));
alter table public.pets add column if not exists status_em timestamptz;

-- No grátis só dá para trocar a foto. Editar o resto, guardar e excluir é Plus.
create or replace function public.regra_editar_pet() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if eh_plus(old.dono_id) or eh_admin() then return new; end if;
  if new.nome is distinct from old.nome or new.especie is distinct from old.especie
     or new.raca is distinct from old.raca or new.nascimento is distinct from old.nascimento
     or new.peso_kg is distinct from old.peso_kg or new.sexo is distinct from old.sexo
     or new.castrado is distinct from old.castrado or new.status is distinct from old.status then
    raise exception 'LIMITE_PLANO: No plano grátis dá para trocar só a foto.';
  end if;
  return new;
end $$;
drop trigger if exists antes_editar_pet on public.pets;
create trigger antes_editar_pet before update on public.pets
  for each row execute function public.regra_editar_pet();

drop policy if exists pets_apagar on public.pets;
create policy pets_apagar on public.pets for delete
  using (dono_id = auth.uid() and public.eh_plus(auth.uid()));

-- Limite de 1 pet no grátis conta só os pets ativos.
create or replace function public.limite_pets() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not eh_plus(new.dono_id)
     and (select count(*) from pets where dono_id = new.dono_id and status = 'ativo') >= 1 then
    raise exception 'LIMITE_PLANO: No plano grátis dá para cadastrar 1 pet.';
  end if;
  return new;
end $$;

-- Foto: trocar arquivo existente (dono/família).
drop policy if exists fotos_trocar on storage.objects;
create policy fotos_trocar on storage.objects for update to authenticated
  using (bucket_id = 'pets');

-- ---------- PARCEIROS: petshop ou veterinário ----------
alter table public.parceiros add column if not exists tipo text not null default 'petshop'
  check (tipo in ('petshop','veterinario'));
alter table public.parceiros add column if not exists descricao text;     -- ex: "Clínico geral · Vacinas"
alter table public.parceiros add column if not exists whatsapp text;      -- só números, com 55
alter table public.parceiros add column if not exists atende_24h boolean not null default false;
alter table public.parceiros add column if not exists domiciliar boolean not null default false;
alter table public.parceiros add column if not exists criado_em timestamptz not null default now();

-- ---------- PERMISSÕES DO ADMINISTRADOR ----------
drop policy if exists parceiros_admin on public.parceiros;
create policy parceiros_admin on public.parceiros for all
  using (public.eh_admin()) with check (public.eh_admin());
grant insert, update, delete on public.parceiros to authenticated;

drop policy if exists cupons_admin on public.cupons;
create policy cupons_admin on public.cupons for select using (public.eh_admin());
grant update (usado) on public.cupons to authenticated;
drop policy if exists cupons_admin_usar on public.cupons;
create policy cupons_admin_usar on public.cupons for update using (public.eh_admin());

-- Lista de usuários para o painel (só admin).
create or replace function public.admin_usuarios()
returns table (id uuid, nome text, email text, plano text, plano_ate timestamptz,
               plano_origem text, plano_motivo text, pets bigint, criado_em timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not eh_admin() then raise exception 'Somente administrador.'; end if;
  return query
    select p.id, p.nome, p.email, p.plano, p.plano_ate, p.plano_origem, p.plano_motivo,
           (select count(*) from pets x where x.dono_id = p.id and x.status = 'ativo'),
           p.criado_em
    from perfis p order by p.criado_em desc;
end $$;

-- Dar ou tirar Plus (só admin). p_ate null = sem prazo.
create or replace function public.admin_plano(p_user uuid, p_plano text, p_ate timestamptz,
                                              p_origem text, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not eh_admin() then raise exception 'Somente administrador.'; end if;
  update perfis set plano = p_plano,
                    plano_ate = case when p_plano = 'plus' then p_ate else null end,
                    plano_origem = case when p_plano = 'plus' then p_origem else null end,
                    plano_motivo = p_motivo
  where id = p_user;
end $$;

-- Números do resumo (só admin).
create or replace function public.admin_resumo()
returns json language plpgsql stable security definer set search_path = public as $$
begin
  if not eh_admin() then raise exception 'Somente administrador.'; end if;
  return json_build_object(
    'usuarios', (select count(*) from perfis),
    'plus', (select count(*) from perfis where eh_plus(id)),
    'cortesia', (select count(*) from perfis where eh_plus(id) and plano_origem in ('cortesia','teste')),
    'pets', (select count(*) from pets where status = 'ativo'),
    'pets_partiram', (select count(*) from pets where status <> 'ativo'),
    'parceiros', (select count(*) from parceiros where ativo),
    'cupons', (select count(*) from cupons),
    'cupons_usados', (select count(*) from cupons where usado)
  );
end $$;

-- Pets cadastrados (só admin).
create or replace function public.admin_pets()
returns table (nome text, especie text, raca text, status text, dono text, criado timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not eh_admin() then raise exception 'Somente administrador.'; end if;
  return query
    select x.nome, x.especie, x.raca, x.status, coalesce(p.nome, p.email), x.atualizado_em
    from pets x left join perfis p on p.id = x.dono_id order by x.atualizado_em desc;
end $$;

grant execute on function public.admin_usuarios() to authenticated;
grant execute on function public.admin_plano(uuid, text, timestamptz, text, text) to authenticated;
grant execute on function public.admin_resumo() to authenticated;
grant execute on function public.admin_pets() to authenticated;
grant update (nome, telefone, fcm_tokens, whatsapp_lembretes) on public.perfis to authenticated;

-- Fotos da carteirinha de papel
alter table public.pets add column if not exists carteirinha_fotos text[] not null default '{}';

-- Cidade do parceiro (busca por cidade no app)
alter table public.parceiros add column if not exists cidade text;

-- Links da carteirinha online
alter table public.pets add column if not exists carteirinha_links text[] not null default '{}';
