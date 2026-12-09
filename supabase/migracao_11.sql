-- =====================================================================
-- Pet em Dia · MIGRAÇÃO 11 — Promoção perto de você e histórico só no Plus
-- Cole tudo no SQL Editor do Supabase e clique em Run.
-- =====================================================================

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
    continue when not exists (select 1 from jsonb_array_elements(a.ofertas) o
                               where o->>'titulo' = a.titulo);
    return query
      with alvo as (
        update perfis pf set ultimo_aviso_promo = now()
         where pf.avisos_promo and pf.lat_aprox is not null and eh_plus(pf.id)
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
      ),
      msg as (
        select alvo.id as uid, alvo.fcm_tokens as tk,
               format('%s (%s km): %s. Toque para pegar o cupom.', a.nome,
                      replace(round(greatest(alvo.km, 0.5)::numeric, 1)::text, '.', ','), a.titulo) as txt
          from alvo
      ),
      anota as (
        insert into avisos_historico (user_id, tipo, titulo, corpo, parceiro_id)
        select msg.uid, 'promo', '🏷️ Promoção nova perto de você', msg.txt, a.parceiro_id from msg
      )
      select msg.uid, msg.tk, 'Promoção nova perto de você! 🐾'::text, msg.txt, a.parceiro_id from msg;
  end loop;
end $$;
revoke execute on function public.promo_para_enviar() from public, anon, authenticated;
grant execute on function public.promo_para_enviar() to service_role;


create or replace function public.meus_avisos() returns json
language plpgsql security definer set search_path = public as $$
declare v_plus boolean := eh_plus(auth.uid());
begin
  return json_build_object(
    'plus', v_plus,
    'avisos', case when v_plus then (select coalesce(json_agg(t order by t.criado_em desc), '[]') from (
        select id, tipo, titulo, corpo, telefone, pet_id, parceiro_id, lido, criado_em
          from avisos_historico
         where user_id = auth.uid() and criado_em > now() - interval '30 days'
         order by criado_em desc limit 30) t) else '[]'::json end,
    'escondidos', case when v_plus then 0 else
        (select count(*) from avisos_historico where user_id = auth.uid()
          and criado_em > now() - interval '30 days') end);
end $$;

create or replace function public.avisos_nao_lidos() returns int
language sql stable security definer set search_path = public as $$
  select case when eh_plus(auth.uid()) then
    (select count(*)::int from avisos_historico
      where user_id = auth.uid() and not lido and criado_em > now() - interval '30 days')
  else 0 end;
$$;
