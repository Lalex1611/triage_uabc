-- El responsable de una unidad deja de serlo si se desactiva su cuenta.
--
-- Antes clear_unit_responsible solo actuaba si el paramédico salía de la unidad o
-- cambiaba de rol: un responsable desactivado seguía apuntado y la unidad ya no
-- se podía guardar («El responsable debe ser un paramédico activo»). Ahora al
-- desactivarlo se quita como responsable, pero sigue en el personal de la unidad.

create or replace function public.clear_unit_responsible()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if old.ambulance_unit_id is not null
     and (new.ambulance_unit_id is distinct from old.ambulance_unit_id
          or new.role is distinct from 'paramedico'
          or (old.is_active and new.is_active is not true)) then
    update public.ambulancias_unidades
       set responsible_id = null
     where id = old.ambulance_unit_id and responsible_id = new.id;
  end if;
  return new;
end;
$$;

drop trigger profiles_clear_unit_responsible on public.profiles;

create trigger profiles_clear_unit_responsible
after update of ambulance_unit_id, role, is_active on public.profiles
for each row execute function public.clear_unit_responsible();

-- Responsables ya desactivados antes de esta migración.
update public.ambulancias_unidades a
   set responsible_id = null
  from public.profiles p
 where p.id = a.responsible_id and not p.is_active;
