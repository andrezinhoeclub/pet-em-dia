-- =====================================================================
-- Pet em Dia · MIGRAÇÃO 06 — Limpeza de contas paradas (só admin)
-- Cole tudo no SQL Editor do Supabase e clique em Run.
-- =====================================================================

-- Último uso de cada conta: último login OU última vez que o app
-- renovou a sessão (isso acontece sempre que a pessoa abre o app).
create or replace function public.ultimo_uso(p_user uuid) returns timestamptz
language sql stable security definer set search_path = public, auth as $$
  select greatest(
    (select u.last_sign_in_at from auth.users u where u.id = p_user),
    (select max(coalesce(s.refreshed_at, s.updated_at, s.created_at)) from auth.sessions s where s.user_id = p_user),
    (select u.created_at from auth.users u where u.id = p_user)
  );
$$;
revoke execute on function public.ultimo_uso(uuid) from public, anon, authenticated;

-- Lista quem está parado há mais de X meses.
-- NUNCA entram na lista:
--   • administradores
--   • quem tem Plus valendo (pago, cortesia ou teste)
--   • quem é dono de pet que tem outro familiar usando o app
--     (para não apagar o pet da família dele)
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
      and not (coalesce(p.plano, 'gratis') = 'plus' and (p.plano_ate is null or p.plano_ate > now()))
      and not exists (
        select 1 from pets x
        join membros_pet m on m.pet_id = x.id and m.user_id <> u.id
        where x.dono_id = u.id
          and public.ultimo_uso(m.user_id) >= now() - make_interval(months => p_meses))
    order by 4;
end $$;
grant execute on function public.admin_inativos(int) to authenticated;
