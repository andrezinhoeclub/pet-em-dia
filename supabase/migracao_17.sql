-- Migração 17: aviso no celular do admin também quando um CLIENTE indica um lugar pelo app.
create or replace function public.enfileirar_aviso_admin()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_quem text; v_tipo text;
begin
  v_tipo := case new.tipo when 'veterinario' then '🩺 Veterinário'
                          when 'hotel' then '🏨 Hotel' else '🏪 Petshop' end;
  if new.origem = 'parceiro' then
    insert into avisos_admin (titulo, corpo)
    values ('🏪 Novo parceiro querendo entrar',
            v_tipo || ': ' || coalesce(new.nome, 'Uma loja') || coalesce(' · ' || new.cidade, '') ||
            coalesce(' · ' || new.telefone, '') || '. Veja em Indicações no admin.');
  else
    select nome into v_quem from perfis where id = new.user_id;
    insert into avisos_admin (titulo, corpo)
    values ('🤝 Cliente indicou um lugar',
            coalesce(v_quem, 'Um cliente') || ' indicou ' || v_tipo || ': ' || coalesce(new.nome, '?') ||
            coalesce(' · ' || new.cidade, '') || coalesce(' · ' || new.telefone, '') ||
            '. Veja em Indicações no admin.');
  end if;
  begin
    perform net.http_post(
      url := 'https://zhntqdaffqjxxsugbxpy.supabase.co/functions/v1/avisar-admin',
      headers := '{"Content-Type":"application/json"}'::jsonb, body := '{}'::jsonb);
  exception when others then null; end;
  return new;
end $$;
