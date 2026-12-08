-- Pet em Dia · Migração 05 — compras do Plus pela Google Play
create table if not exists public.compras (
  token text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  produto text not null,
  expira timestamptz,
  estado text,
  criado_em timestamptz not null default now()
);
alter table public.compras enable row level security;
-- Sem políticas: só o servidor (função validar-compra) lê e grava.
