-- La protección del super admin también aplica sin JWT (SQL Editor, llave de
-- servicio). Antes guard_profile_update salía en cuanto auth.uid() era nulo, así
-- que desde ahí se podía quitar la marca, desactivar o cambiar de rol al super
-- admin.
--
-- Sin JWT:
--   * Se puede marcar una cuenta sin protección como super admin (seed y
--     setup_super_admin); el índice único sigue impidiendo que haya dos.
--   * No se puede quitar la marca, ni cambiar id, rol, hospital, unidad o estado
--     del super admin. Su nombre sí.
-- Con JWT, igual que en 20261130130000_super_admin.sql.

create or replace function public.guard_profile_update()
returns trigger
language plpgsql
as $$
declare
  v_is_admin boolean;
begin
  if old.is_super_admin and (
       new.is_super_admin is distinct from old.is_super_admin
       or new.id is distinct from old.id
       or new.role is distinct from old.role
       or new.hospital_id is distinct from old.hospital_id
       or new.ambulance_unit_id is distinct from old.ambulance_unit_id
       or new.is_active is distinct from old.is_active
     ) then
    raise exception 'El super administrador no puede cambiar su rol ni desactivarse';
  end if;

  if auth.uid() is null then
    return new;
  end if;

  if new.is_super_admin is distinct from old.is_super_admin then
    raise exception 'La marca de super administrador no se puede cambiar desde la app';
  end if;

  if old.is_super_admin then
    if auth.uid() is distinct from old.id then
      raise exception 'La cuenta del super administrador está protegida';
    end if;
    return new;
  end if;

  if current_setting('app.internal_rpc', true) = 'on' then
    return new;
  end if;

  v_is_admin := public.app_current_role() = 'admin';

  if v_is_admin then
    -- Un admin normal no toca a otros administradores ni crea nuevos.
    if not public.app_is_super_admin()
       and (old.role = 'admin' or new.role = 'admin')
       and (
         old.id is distinct from auth.uid()
         or new.role is distinct from old.role
         or new.is_active is distinct from old.is_active
       ) then
      raise exception 'Solo el super administrador puede gestionar administradores';
    end if;
    return new;
  end if;

  if new.id is distinct from old.id
     or new.role is distinct from old.role
     or new.hospital_id is distinct from old.hospital_id
     or new.ambulance_unit_id is distinct from old.ambulance_unit_id
     or new.is_active is distinct from old.is_active then
    raise exception 'Solo un administrador puede modificar rol, hospital, unidad o estado del usuario';
  end if;
  return new;
end;
$$;
