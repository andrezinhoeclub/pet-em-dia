-- Migração 15: textos com "o/a" certo conforme o sexo do pet (Thor x Mel).

-- 1) Histórico do sininho: "Acharam o Thor" / "Acharam a Mel"
create or replace function public.historico_achado() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_nome text; v_sexo text;
begin
  select nome, sexo into v_nome, v_sexo from pets where id = new.pet_id;
  insert into avisos_historico (user_id, tipo, titulo, corpo, telefone, pet_id)
  select m.user_id, 'achado',
         '🐾 Acharam ' || case when v_nome is null then 'seu pet'
                              when v_sexo = 'femea' then 'a ' || v_nome else 'o ' || v_nome end || '!',
         coalesce(new.nome, 'Alguém') || ': "' || coalesce(new.mensagem, '') || '"',
         nullif(new.telefone, ''), new.pet_id
    from membros_pet m where m.pet_id = new.pet_id;
  return new;
end $$;

-- 2) Página da plaquinha passa a saber o sexo ("Oi, eu sou a Mel")
drop function if exists public.pet_publico(text);
create or replace function public.pet_publico(p_qr text)
returns table (nome text, sexo text, foto_url text, especie text, raca text, emergencia jsonb,
               sumido boolean, sumiu_em timestamptz, visto_em text)
language sql stable security definer set search_path = public as $$
  select p.nome, p.sexo, p.foto_url, p.especie, p.raca,
         jsonb_strip_nulls(jsonb_build_object(
           'tipo_sangue', p.emergencia->>'tipo_sangue', 'alergias', p.emergencia->>'alergias',
           'nao_pode', p.emergencia->>'nao_pode', 'remedio', p.emergencia->>'remedio',
           'vet_nome', p.emergencia->>'vet_nome', 'vet_fone', p.emergencia->>'vet_fone')),
         pp.id is not null, pp.criado_em, pp.local_texto
    from pets p
    left join lateral (select * from pet_perdido x where x.pet_id = p.id and x.encontrado_em is null
                        and x.criado_em > now() - interval '30 days' order by x.criado_em desc limit 1) pp on true
   where p.qr_id = upper(p_qr);
$$;
grant execute on function public.pet_publico(text) to anon, authenticated;

-- 3) Alerta de pet perdido: "Cadela sumiu…", "vista por último"
drop function if exists public.promo_para_enviar();
create or replace function public.promo_para_enviar()
returns table (user_id uuid, tokens text[], titulo text, corpo text, parceiro_id text)
language plpgsql security definer set search_path = public as $$
declare a record;
begin
  -- 1º) Pet perdido: avisa TODOS que estão a até 3 km (grátis ou Plus), menos a família.
  for a in
    select pp.id, pp.pet_id, pp.lat, pp.lng, pp.local_texto, pp.descricao, p.nome, p.raca, p.especie, p.qr_id, p.sexo
      from pet_perdido pp join pets p on p.id = pp.pet_id
     where pp.enviado_em is null and pp.encontrado_em is null and pp.criado_em > now() - interval '1 day'
  loop
    update pet_perdido set enviado_em = now() where id = a.id;
    return query
      select pf.id, pf.fcm_tokens,
             ('🆘 ' || case when a.especie = 'gato' then (case when a.sexo = 'femea' then 'Gata' else 'Gato' end)
                           else (case when a.sexo = 'femea' then 'Cadela' else 'Cachorro' end) end || ' sumiu perto de você!')::text,
             format('%s (%s) %s por último: %s. %s Toque se viu.', a.nome, a.raca,
                    case when a.sexo = 'femea' then 'vista' else 'visto' end,
                    coalesce(nullif(a.local_texto, ''), 'perto de você'), coalesce(a.descricao || '.', '')),
             ('PERDIDO:' || a.qr_id)::text
        from perfis pf
       where pf.lat_aprox is not null
         and coalesce(array_length(pf.fcm_tokens, 1), 0) > 0
         and not exists (select 1 from membros_pet m where m.pet_id = a.pet_id and m.user_id = pf.id)
         and 6371 * 2 * asin(sqrt(
               power(sin(radians((pf.lat_aprox - a.lat) / 2)), 2) +
               cos(radians(a.lat)) * cos(radians(pf.lat_aprox)) *
               power(sin(radians((pf.lng_aprox - a.lng) / 2)), 2))) <= 3;
  end loop;

  -- 2º) Promoções (só Plus, como antes)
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
      select msg.uid, msg.tk, 'Promoção nova perto de você! 🐾'::text, msg.txt, a.parceiro_id::text from msg;
  end loop;
end $$;
revoke execute on function public.promo_para_enviar() from public, anon, authenticated;
grant execute on function public.promo_para_enviar() to service_role;
