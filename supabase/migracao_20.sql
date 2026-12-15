-- Migração 20: HOTEL também pode ser parceiro (aparece na aba Parceiros do app).
do $$ declare c text; begin
  for c in select conname from pg_constraint
            where conrelid = 'public.parceiros'::regclass and contype = 'c'
              and pg_get_constraintdef(oid) like '%tipo%' loop
    execute format('alter table public.parceiros drop constraint %I', c);
  end loop;
end $$;
alter table public.parceiros add constraint parceiros_tipo_check
  check (tipo in ('petshop', 'veterinario', 'hotel'));

-- "Quero ser parceiro" no site também aceita hotel.
create or replace function public.quero_ser_parceiro(p_tipo text, p_nome text, p_cidade text,
                                                     p_telefone text, p_contato text, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Entre com o Google primeiro.'; end if;
  if coalesce(trim(p_nome), '') = '' then raise exception 'Escreva o nome da loja.'; end if;
  if exists (select 1 from indicacoes where user_id = auth.uid() and origem = 'parceiro'
             and criado_em > now() - interval '1 day') then
    raise exception 'Já recebemos seu pedido. Vamos chamar você no WhatsApp.';
  end if;
  insert into indicacoes (user_id, tipo, nome, cidade, telefone, contato, motivo, origem, email)
  values (auth.uid(), case when p_tipo in ('veterinario', 'hotel') then p_tipo else 'petshop' end,
          left(trim(p_nome), 80), left(p_cidade, 60), left(p_telefone, 20), left(p_contato, 80),
          left(p_motivo, 300), 'parceiro', auth.jwt()->>'email');
end $$;
