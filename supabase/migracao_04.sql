-- Pet em Dia · Migração 04
-- 1) Foto: permite o app conferir as fotos no armazenamento (corrige "não deu para subir a foto")
drop policy if exists fotos_ver on storage.objects;
create policy fotos_ver on storage.objects for select to authenticated
  using (bucket_id = 'pets');

-- 2) Família: o dono remove alguém; o convidado pode sair sozinho. O dono nunca sai.
drop policy if exists membros_remover on public.membros_pet;
create policy membros_remover on public.membros_pet for delete to authenticated
  using (
    user_id <> (select dono_id from public.pets where id = pet_id)
    and (user_id = auth.uid()
         or exists (select 1 from public.pets where id = pet_id and dono_id = auth.uid()))
  );
grant delete on public.membros_pet to authenticated;
