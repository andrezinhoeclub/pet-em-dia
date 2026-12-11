-- Migração 13: admin separa Clientes, Parceiros e Admin,
-- só mostra quem realmente entrou, e e-mail não liberado não cria conta pelo site.

-- 1) Lista de pessoas do admin, já com o tipo de cada uma
drop function if exists public.admin_usuarios();
create or replace function public.admin_usuarios()
returns table (id uuid, nome text, email text, plano text, plano_ate timestamptz,
               plano_origem text, plano_motivo text, pets bigint, criado_em timestamptz,
               tipo text, loja text, ultimo_acesso timestamptz)
language plpgsql stable security definer set search_path = public, auth as $$
begin
  if not eh_admin() then raise exception 'Somente administrador.'; end if;
  return query
    with base as (
      select p.*, u.last_sign_in_at,
             (select count(*) from pets x where x.dono_id = p.id and x.status = 'ativo') as n_pets,
             exists(select 1 from admins a where lower(a.email) = lower(p.email)) as eh_adm,
             (select string_agg(pc.nome, ', ') from parceiro_equipe e
                join parceiros pc on pc.id = e.parceiro_id
               where lower(e.email) = lower(p.email)) as lojas,
             exists(select 1 from indicacoes i where i.user_id = p.id and i.origem = 'parceiro') as pediu,
             -- usou o app de verdade: tem pet, celular com aviso ligado ou localização
             (exists(select 1 from pets x where x.dono_id = p.id)
               or coalesce(array_length(p.fcm_tokens, 1), 0) > 0
               or p.lat_aprox is not null) as usou_app
      from perfis p join auth.users u on u.id = p.id
      where u.last_sign_in_at is not null          -- nunca clicou no link = não aparece
    )
    select b.id, b.nome, b.email, b.plano, b.plano_ate, b.plano_origem, b.plano_motivo,
           b.n_pets, b.criado_em,
           case when b.eh_adm then 'admin'
                when b.lojas is not null then 'parceiro'
                when b.pediu and not b.usou_app then 'candidato'
                else 'cliente' end,
           b.lojas, b.last_sign_in_at
    from base b
    where b.eh_adm or b.lojas is not null or b.pediu or b.usou_app   -- quem só abriu o site fica de fora
    order by b.criado_em desc;
end $$;
grant execute on function public.admin_usuarios() to authenticated;

-- 2) Resumo: "Usuários" conta só clientes que usam o app
create or replace function public.admin_resumo()
returns json language plpgsql stable security definer set search_path = public, auth as $$
begin
  if not eh_admin() then raise exception 'Somente administrador.'; end if;
  return json_build_object(
    'usuarios', (select count(*) from perfis p join auth.users u on u.id = p.id
                  where u.last_sign_in_at is not null
                    and not exists(select 1 from admins a where lower(a.email) = lower(p.email))
                    and not exists(select 1 from parceiro_equipe e where lower(e.email) = lower(p.email))
                    and (exists(select 1 from pets x where x.dono_id = p.id)
                         or coalesce(array_length(p.fcm_tokens, 1), 0) > 0
                         or p.lat_aprox is not null)),
    'plus', (select count(*) from perfis where eh_plus(id)),
    'cortesia', (select count(*) from perfis where eh_plus(id) and plano_origem in ('cortesia','teste')),
    'pets', (select count(*) from pets where status = 'ativo'),
    'pets_partiram', (select count(*) from pets where status <> 'ativo'),
    'parceiros', (select count(*) from parceiros where ativo),
    'cupons', (select count(*) from cupons),
    'cupons_usados', (select count(*) from cupons where usado)
  );
end $$;

-- 3) O site só manda link de "primeiro acesso" para e-mail liberado (admin ou equipe de parceiro)
create or replace function public.email_liberado(p_email text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists(select 1 from admins where lower(email) = lower(trim(p_email)))
      or exists(select 1 from parceiro_equipe where lower(email) = lower(trim(p_email)));
$$;
grant execute on function public.email_liberado(text) to anon, authenticated;
