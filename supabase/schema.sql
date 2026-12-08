-- =====================================================================
-- PET EM DIA — banco de dados no Supabase
-- Como usar: Supabase → SQL Editor → New query → cole TUDO → Run.
-- Pode rodar de novo sem medo (usa "if not exists" / "or replace").
-- =====================================================================

create extension if not exists pgcrypto;
create extension if not exists pg_net;
create extension if not exists pg_cron;

-- ---------------------------------------------------------------------
-- PERFIS (1 por usuário). Criado sozinho no primeiro login com Google.
-- ---------------------------------------------------------------------
create table if not exists public.perfis (
  id uuid primary key references auth.users(id) on delete cascade,
  nome text not null default '',
  telefone text,
  plano text not null default 'gratis' check (plano in ('gratis','plus')),
  fcm_tokens text[] not null default '{}',
  whatsapp_lembretes boolean not null default true,
  criado_em timestamptz not null default now()
);

create or replace function public.criar_perfil() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.perfis (id, nome)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name', ''))
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists ao_criar_usuario on auth.users;
create trigger ao_criar_usuario after insert on auth.users
  for each row execute function public.criar_perfil();

-- ---------------------------------------------------------------------
-- PETS e FAMÍLIA
-- ---------------------------------------------------------------------
create table if not exists public.pets (
  id uuid primary key default gen_random_uuid(),
  dono_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  nome text not null,
  especie text not null check (especie in ('cachorro','gato')),
  raca text not null default 'SRD (vira-lata)',
  nascimento date not null,
  peso_kg numeric(5,2) not null default 0,
  sexo text not null default 'macho',
  castrado boolean not null default false,
  foto_url text,
  qr_id text unique not null default upper(substr(replace(gen_random_uuid()::text,'-',''),1,10)),
  atualizado_em timestamptz not null default now()
);

-- Ordem da cascata de avisos: 1 = tutor, 2 = próximo, 3 = avó...
create table if not exists public.membros_pet (
  pet_id uuid not null references public.pets(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  nome text not null default '',
  ordem int not null default 1,
  primary key (pet_id, user_id)
);

create or replace function public.eh_membro(p_pet uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from membros_pet where pet_id = p_pet and user_id = auth.uid());
$$;

create or replace function public.eh_plus(p_user uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select plano = 'plus' from perfis where id = p_user), false);
$$;

-- Limite do plano grátis: 1 pet (conferido NO SERVIDOR, não dá para burlar).
create or replace function public.limite_pets() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not eh_plus(new.dono_id) and (select count(*) from pets where dono_id = new.dono_id) >= 1 then
    raise exception 'LIMITE_PLANO: No plano grátis dá para cadastrar 1 pet.';
  end if;
  return new;
end $$;
drop trigger if exists antes_inserir_pet on public.pets;
create trigger antes_inserir_pet before insert on public.pets
  for each row execute function public.limite_pets();

-- Quem cria o pet vira o membro nº 1 da família.
create or replace function public.dono_vira_membro() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into membros_pet (pet_id, user_id, nome, ordem)
  values (new.id, new.dono_id, coalesce((select nome from perfis where id = new.dono_id), ''), 1)
  on conflict do nothing;
  return new;
end $$;
drop trigger if exists depois_inserir_pet on public.pets;
create trigger depois_inserir_pet after insert on public.pets
  for each row execute function public.dono_vira_membro();

-- ---------------------------------------------------------------------
-- VACINAS, LEMBRETES, RECADOS DE QUEM ACHOU
-- ---------------------------------------------------------------------
create table if not exists public.vacinas (
  id uuid primary key default gen_random_uuid(),
  pet_id uuid not null references public.pets(id) on delete cascade,
  nome text not null,
  dose text not null,
  data_prevista date,
  data_aplicada date,
  opcional boolean not null default false,
  origem text not null default 'calendario'
);

create table if not exists public.lembretes (
  id uuid primary key default gen_random_uuid(),
  pet_id uuid not null references public.pets(id) on delete cascade,
  tipo text not null,
  titulo text not null default '',
  horario text,                -- "08:00" (remédio)
  proxima_data date,           -- vermífugo, antipulgas, banho
  intervalo_dias int,
  pacote_kg numeric(6,2),      -- ração
  gramas_por_dia int,
  inicio_pacote date,
  ultima_confirmacao timestamptz,
  ultima_confirmacao_por text,
  cascata_dia date,            -- controle interno da cascata
  cascata_nivel int not null default 0
);

-- Limite do plano grátis: 1 lembrete por pet.
create or replace function public.limite_lembretes() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_dono uuid;
begin
  select dono_id into v_dono from pets where id = new.pet_id;
  if not eh_plus(v_dono) and (select count(*) from lembretes where pet_id = new.pet_id) >= 1 then
    raise exception 'LIMITE_PLANO: No plano grátis dá para ter 1 lembrete.';
  end if;
  return new;
end $$;
drop trigger if exists antes_inserir_lembrete on public.lembretes;
create trigger antes_inserir_lembrete before insert on public.lembretes
  for each row execute function public.limite_lembretes();

create table if not exists public.achados (
  id uuid primary key default gen_random_uuid(),
  pet_id uuid not null references public.pets(id) on delete cascade,
  nome text, telefone text, mensagem text,
  criado_em timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- CONVITES, PARCEIROS, CUPONS
-- ---------------------------------------------------------------------
create table if not exists public.convites (
  codigo text primary key,
  pet_id uuid not null references public.pets(id) on delete cascade,
  criado_por uuid not null default auth.uid(),
  criado_em timestamptz not null default now()
);

create table if not exists public.parceiros (
  id uuid primary key default gen_random_uuid(),
  nome text not null,
  endereco text,
  lat double precision,
  lng double precision,
  ativo boolean not null default true,
  ofertas jsonb not null default '[]'   -- [{id, titulo, categoria, precoDe, precoPor, descontoPct}]
);

create table if not exists public.cupons (
  codigo text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  parceiro_id uuid not null references public.parceiros(id) on delete cascade,
  oferta_id text not null,
  titulo text,
  desconto_pct int,
  usado boolean not null default false,
  criado_em timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- SEGURANÇA (RLS): cada um só vê os pets em que é da família.
-- ---------------------------------------------------------------------
alter table public.perfis enable row level security;
alter table public.pets enable row level security;
alter table public.membros_pet enable row level security;
alter table public.vacinas enable row level security;
alter table public.lembretes enable row level security;
alter table public.achados enable row level security;
alter table public.convites enable row level security;
alter table public.parceiros enable row level security;
alter table public.cupons enable row level security;

drop policy if exists perfil_proprio on public.perfis;
create policy perfil_proprio on public.perfis for select using (id = auth.uid());
drop policy if exists perfil_editar on public.perfis;
create policy perfil_editar on public.perfis for update using (id = auth.uid());
-- O usuário NÃO pode mudar o próprio plano (só o admin no painel).
revoke update on public.perfis from authenticated;
grant update (nome, telefone, fcm_tokens, whatsapp_lembretes) on public.perfis to authenticated;

drop policy if exists pets_ver on public.pets;
create policy pets_ver on public.pets for select using (public.eh_membro(id));
drop policy if exists pets_criar on public.pets;
create policy pets_criar on public.pets for insert with check (dono_id = auth.uid());
drop policy if exists pets_editar on public.pets;
create policy pets_editar on public.pets for update using (public.eh_membro(id));
drop policy if exists pets_apagar on public.pets;
create policy pets_apagar on public.pets for delete using (dono_id = auth.uid());

drop policy if exists membros_ver on public.membros_pet;
create policy membros_ver on public.membros_pet for select using (public.eh_membro(pet_id));
drop policy if exists membros_ordem on public.membros_pet;
create policy membros_ordem on public.membros_pet for update using (public.eh_membro(pet_id));

drop policy if exists vacinas_tudo on public.vacinas;
create policy vacinas_tudo on public.vacinas for all
  using (public.eh_membro(pet_id)) with check (public.eh_membro(pet_id));

drop policy if exists lembretes_tudo on public.lembretes;
create policy lembretes_tudo on public.lembretes for all
  using (public.eh_membro(pet_id)) with check (public.eh_membro(pet_id));

drop policy if exists achados_ver on public.achados;
create policy achados_ver on public.achados for select using (public.eh_membro(pet_id));

drop policy if exists convites_criar on public.convites;
create policy convites_criar on public.convites for insert
  with check (public.eh_membro(pet_id) and criado_por = auth.uid());

drop policy if exists parceiros_ver on public.parceiros;
create policy parceiros_ver on public.parceiros for select using (auth.role() = 'authenticated');

drop policy if exists cupons_ver on public.cupons;
create policy cupons_ver on public.cupons for select using (user_id = auth.uid());

-- ---------------------------------------------------------------------
-- FUNÇÕES QUE O APP CHAMA
-- ---------------------------------------------------------------------

-- Familiar entra com o código (Plus do dono, código vale 7 dias).
create or replace function public.entrar_na_familia(p_codigo text, p_nome text)
returns uuid language plpgsql security definer set search_path = public as $$
declare c convites%rowtype; v_ordem int;
begin
  select * into c from convites where codigo = upper(trim(p_codigo));
  if not found then raise exception 'Código inválido.'; end if;
  if c.criado_em < now() - interval '7 days' then raise exception 'Código vencido.'; end if;
  if not eh_plus(c.criado_por) then raise exception 'Recurso do Plus.'; end if;
  select coalesce(max(ordem),0) + 1 into v_ordem from membros_pet where pet_id = c.pet_id;
  insert into membros_pet (pet_id, user_id, nome, ordem)
  values (c.pet_id, auth.uid(), left(coalesce(p_nome,''), 40), v_ordem)
  on conflict do nothing;
  return c.pet_id;
end $$;

-- Gera cupom PETEMDIA-1234 (devolve o mesmo se já pegou e não usou).
create or replace function public.pegar_cupom(p_parceiro uuid, p_oferta text)
returns text language plpgsql security definer set search_path = public as $$
declare v_oferta jsonb; v_codigo text; i int := 0;
begin
  if auth.uid() is null then raise exception 'Entre no app primeiro.'; end if;
  select o into v_oferta from parceiros p, jsonb_array_elements(p.ofertas) o
   where p.id = p_parceiro and p.ativo and o->>'id' = p_oferta;
  if v_oferta is null then raise exception 'Oferta não encontrada.'; end if;

  select codigo into v_codigo from cupons
   where user_id = auth.uid() and parceiro_id = p_parceiro and oferta_id = p_oferta and not usado limit 1;
  if v_codigo is not null then return v_codigo; end if;

  loop
    i := i + 1;
    v_codigo := 'PETEMDIA-' || (1000 + floor(random()*9000))::int;
    begin
      insert into cupons (codigo, user_id, parceiro_id, oferta_id, titulo, desconto_pct)
      values (v_codigo, auth.uid(), p_parceiro, p_oferta, v_oferta->>'titulo', (v_oferta->>'descontoPct')::int);
      return v_codigo;
    exception when unique_violation then
      if i > 10 then raise exception 'Tente de novo.'; end if;
    end;
  end loop;
end $$;

-- Página do QR: só nome, foto e espécie. NUNCA telefone.
create or replace function public.pet_publico(p_qr text)
returns table (nome text, foto_url text, especie text)
language sql stable security definer set search_path = public as $$
  select nome, foto_url, especie from pets where qr_id = upper(p_qr);
$$;
grant execute on function public.pet_publico(text) to anon, authenticated;

-- ---------------------------------------------------------------------
-- PERMISSÕES DA API (projetos novos do Supabase não liberam sozinho).
-- A segurança de verdade continua sendo o RLS acima.
-- ---------------------------------------------------------------------
grant usage on schema public to anon, authenticated, service_role;
grant all on all tables in schema public to service_role;
grant select, insert, update, delete on public.pets, public.vacinas, public.lembretes to authenticated;
grant select, update on public.membros_pet to authenticated;
grant select on public.perfis, public.parceiros, public.cupons, public.achados to authenticated;
grant update (nome, telefone, fcm_tokens, whatsapp_lembretes) on public.perfis to authenticated;
grant insert on public.convites to authenticated;
grant execute on function public.entrar_na_familia(text, text) to authenticated;
grant execute on function public.pegar_cupom(uuid, text) to authenticated;
grant execute on function public.pet_publico(text) to anon, authenticated;

-- ---------------------------------------------------------------------
-- FOTOS (Storage): bucket público "pets"
-- ---------------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('pets', 'pets', true) on conflict (id) do nothing;

drop policy if exists fotos_enviar on storage.objects;
create policy fotos_enviar on storage.objects for insert to authenticated
  with check (bucket_id = 'pets');
drop policy if exists fotos_trocar on storage.objects;
create policy fotos_trocar on storage.objects for update to authenticated
  using (bucket_id = 'pets');

-- ---------------------------------------------------------------------
-- TEMPO REAL (o app da família atualiza sozinho)
-- ---------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array['pets','membros_pet','vacinas','lembretes','parceiros'] loop
    begin
      execute format('alter publication supabase_realtime add table public.%I', t);
    exception when duplicate_object then null;
    end;
  end loop;
end $$;
