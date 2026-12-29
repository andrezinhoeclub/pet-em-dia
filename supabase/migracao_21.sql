-- Migração 21 (versão 1.0.8): mais detalhes do pet, meus veterinários e aba Saúde.

-- 1) Novos campos do pet (todos opcionais)
alter table public.pets add column if not exists idade_aproximada boolean not null default false;
alter table public.pets add column if not exists porte text;           -- mini | pequeno | medio | grande | gigante
alter table public.pets add column if not exists microchip text;       -- tem | nao | nao_sei
alter table public.pets add column if not exists microchip_num text;
alter table public.pets add column if not exists saude text not null default 'saudavel'; -- saudavel | tratamento

-- 2) Meus veterinários (cada pessoa tem a sua lista)
create table if not exists public.veterinarios (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  nome text not null,
  crmv text,
  clinica text,
  telefone text,
  favorito boolean not null default false,
  criado_em timestamptz not null default now()
);
alter table public.veterinarios enable row level security;
drop policy if exists "vets: dono" on public.veterinarios;
create policy "vets: dono" on public.veterinarios
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- 3) Saúde do pet: consultas, exames, receitas e documentos (a família vê)
create table if not exists public.registros_saude (
  id uuid primary key default gen_random_uuid(),
  pet_id uuid not null references public.pets(id) on delete cascade,
  criado_por uuid not null default auth.uid(),
  tipo text not null check (tipo in ('consulta', 'exame', 'receita', 'documento')),
  titulo text not null,
  data date not null default current_date,
  vet_nome text,
  vet_crmv text,
  notas text,
  arquivos text[] not null default '{}',
  criado_em timestamptz not null default now()
);
create index if not exists registros_saude_pet on public.registros_saude (pet_id, data desc);
alter table public.registros_saude enable row level security;
drop policy if exists "saude: familia le" on public.registros_saude;
create policy "saude: familia le" on public.registros_saude
  for select using (public.eh_membro(pet_id));
drop policy if exists "saude: plus grava" on public.registros_saude;
create policy "saude: plus grava" on public.registros_saude
  for insert with check (public.eh_membro(pet_id) and public.eh_plus(auth.uid()));
drop policy if exists "saude: plus edita" on public.registros_saude;
create policy "saude: plus edita" on public.registros_saude
  for update using (public.eh_membro(pet_id) and public.eh_plus(auth.uid()));
drop policy if exists "saude: plus apaga" on public.registros_saude;
create policy "saude: plus apaga" on public.registros_saude
  for delete using (public.eh_membro(pet_id) and public.eh_plus(auth.uid()));

-- 4) Atualização em tempo real no app
do $$ begin
  begin alter publication supabase_realtime add table public.registros_saude; exception when others then null; end;
  begin alter publication supabase_realtime add table public.veterinarios; exception when others then null; end;
end $$;
