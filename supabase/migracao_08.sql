-- =====================================================================
-- Pet em Dia · MIGRAÇÃO 08 — Cupom de uso único por cliente
-- Cole tudo no SQL Editor do Supabase e clique em Run.
-- =====================================================================

-- Pegar cupom: 1 uso por cliente em cada promoção (enquanto ela existir).
create or replace function public.pegar_cupom(p_parceiro uuid, p_oferta text)
returns text language plpgsql security definer set search_path = public as $$
declare v_oferta jsonb; v_codigo text; i int := 0;
begin
  if auth.uid() is null then raise exception 'Entre no app primeiro.'; end if;
  -- Só promoções ligadas e dentro da validade (a lista "ofertas" já vem filtrada).
  select o into v_oferta from parceiros p, jsonb_array_elements(p.ofertas) o
   where p.id = p_parceiro and p.ativo and o->>'id' = p_oferta;
  if v_oferta is null then raise exception 'Esta promoção foi encerrada.'; end if;
  if nullif(v_oferta->>'validade', '') is not null and (v_oferta->>'validade')::date < current_date then
    raise exception 'Esta promoção foi encerrada.';
  end if;

  if exists (select 1 from cupons where user_id = auth.uid() and parceiro_id = p_parceiro
             and oferta_id = p_oferta and usado) then
    raise exception 'Você já usou esta promoção.';
  end if;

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

-- Conferir no balcão: avisa se a promoção venceu ou foi desligada.
create or replace function public.parceiro_conferir_cupom(p_codigo text) returns json
language plpgsql stable security definer set search_path = public as $$
declare v uuid := meu_parceiro_id(); c record; o jsonb; vale boolean;
begin
  if v is null then raise exception 'Seu e-mail não está ligado a nenhuma loja.'; end if;
  select cu.*, split_part(coalesce(nullif(pf.nome, ''), 'Cliente'), ' ', 1) as cliente
    into c from cupons cu left join perfis pf on pf.id = cu.user_id
   where upper(cu.codigo) = upper(trim(p_codigo)) and cu.parceiro_id = v;
  if not found then return json_build_object('achou', false); end if;
  select x into o from parceiros p, jsonb_array_elements(p.ofertas_todas) x
   where p.id = v and x->>'id' = c.oferta_id;
  vale := o is not null and coalesce((o->>'ativo')::boolean, true)
          and (nullif(o->>'validade', '') is null or (o->>'validade')::date >= current_date);
  return json_build_object('achou', true, 'codigo', c.codigo, 'titulo', c.titulo,
    'precoDe', o->'precoDe', 'precoPor', o->'precoPor', 'descontoPct', c.desconto_pct,
    'validade', o->>'validade', 'vale', vale,
    'cliente', c.cliente, 'criado_em', c.criado_em, 'usado', c.usado, 'usado_em', c.usado_em);
end $$;

create or replace function public.parceiro_usar_cupom(p_codigo text) returns void
language plpgsql security definer set search_path = public as $$
declare v uuid := meu_parceiro_id(); c record; o jsonb;
begin
  if v is null then raise exception 'Seu e-mail não está ligado a nenhuma loja.'; end if;
  select * into c from cupons where upper(codigo) = upper(trim(p_codigo)) and parceiro_id = v;
  if not found then raise exception 'Cupom não encontrado.'; end if;
  if c.usado then raise exception 'Este cupom já foi usado.'; end if;
  select x into o from parceiros p, jsonb_array_elements(p.ofertas_todas) x
   where p.id = v and x->>'id' = c.oferta_id;
  if o is null or not coalesce((o->>'ativo')::boolean, true)
     or (nullif(o->>'validade', '') is not null and (o->>'validade')::date < current_date) then
    raise exception 'Esta promoção venceu ou foi desligada.';
  end if;
  update cupons set usado = true, usado_em = now() where codigo = c.codigo;
end $$;

-- O app passa a ver na hora quando o cupom foi usado (fica "✔ Já usado").
do $$ begin
  alter publication supabase_realtime add table public.cupons;
exception when duplicate_object then null; end $$;
