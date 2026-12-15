-- Migração 18:
-- 1) Família congelada quando o Plus do dono vence (volta sozinha quando ele renovar).
-- 2) Quem cria conta ganha 7 dias de Plus grátis (sem cartão).
-- 3) O app recebe a origem e a validade do plano (para avisar do fim do teste).

-- 1) Só o dono vê o pet se o Plus dele não estiver ativo; a família fica "pausada".
create or replace function public.eh_membro(p_pet uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from membros_pet m join pets p on p.id = m.pet_id
     where m.pet_id = p_pet and m.user_id = auth.uid()
       and (p.dono_id = auth.uid() or eh_plus(p.dono_id))
  );
$$;

-- Lista para o app mostrar "Família pausada" para quem foi convidado.
create or replace function public.familias_pausadas()
returns table (pet text, dono text)
language sql stable security definer set search_path = public as $$
  select p.nome, coalesce(nullif(d.nome, ''), split_part(d.email, '@', 1))
    from membros_pet m
    join pets p on p.id = m.pet_id
    join perfis d on d.id = p.dono_id
   where m.user_id = auth.uid() and p.dono_id <> auth.uid() and not eh_plus(p.dono_id);
$$;
grant execute on function public.familias_pausadas() to authenticated;

-- 2) Conta nova já nasce com 7 dias de Plus (origem "teste": não divide com a família).
create or replace function public.criar_perfil() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.perfis (id, nome, email, plano, plano_ate, plano_origem, plano_motivo)
  values (new.id,
          coalesce(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name', ''),
          new.email, 'plus', now() + interval '7 days', 'teste', 'Teste grátis de 7 dias')
  on conflict (id) do update set email = excluded.email;
  return new;
end $$;

-- 3) Situação do plano, agora com origem e validade.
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
                    and primeiro_familiar(d.id) = auth.uid() limit 1),
    'origem', (select plano_origem from perfis where id = auth.uid()),
    'ate', (select plano_ate from perfis where id = auth.uid())
  );
$$;
grant execute on function public.meu_plano() to authenticated;
