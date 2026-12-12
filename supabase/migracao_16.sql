-- Migração 16: clientes podem indicar HOTEL (além de petshop e veterinário).
do $$ declare c text; begin
  for c in select conname from pg_constraint
            where conrelid = 'public.indicacoes'::regclass and contype = 'c'
              and pg_get_constraintdef(oid) like '%tipo%' loop
    execute format('alter table public.indicacoes drop constraint %I', c);
  end loop;
end $$;
alter table public.indicacoes add constraint indicacoes_tipo_check
  check (tipo in ('petshop', 'veterinario', 'hotel'));
