-- Editar a un médico o paramédico cuyo hospital o unidad ya está inactivo.
--
-- Antes admin_update_user exigía un hospital / unidad activo siempre, así que no
-- se podía desactivar ni renombrar a un médico de un hospital inactivo. Ahora la
-- asignación que no cambia se conserva aunque esté inactiva:
--   * medico     -> conserva su hospital si se envía el mismo o se omite (null).
--   * paramedico -> conserva su unidad si se envía la misma (null = sin unidad).
-- Una asignación nueva o distinta sigue exigiendo hospital / unidad activo.

create or replace function public.admin_update_user(
  p_user_id uuid,
  p_full_name text,
  p_role public.user_role,
  p_hospital_id uuid,
  p_ambulance_unit_id uuid,
  p_is_active boolean
)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_name text := nullif(trim(coalesce(p_full_name, '')), '');
  v_current public.profiles%rowtype;
  v_hospital_id uuid;
  v_unit_id uuid;
begin
  perform public.admin_assert_can_manage(p_user_id, p_role);

  select * into v_current from public.profiles p where p.id = p_user_id;
  if v_name is null then
    raise exception 'Escribe el nombre completo del usuario' using errcode = '22023';
  end if;
  if p_user_id = auth.uid() and (p_role is distinct from 'admin' or p_is_active is not true) then
    raise exception 'No puedes quitarte el rol de administrador ni desactivar tu propia cuenta'
      using errcode = '22023';
  end if;

  if p_role = 'medico' and v_current.role = 'medico'
     and v_current.hospital_id is not null
     and coalesce(p_hospital_id, v_current.hospital_id) = v_current.hospital_id then
    v_hospital_id := v_current.hospital_id;
    v_unit_id := null;
  elsif p_role = 'paramedico' and v_current.role = 'paramedico'
     and v_current.ambulance_unit_id is not null
     and p_ambulance_unit_id = v_current.ambulance_unit_id then
    v_hospital_id := null;
    v_unit_id := v_current.ambulance_unit_id;
  else
    select r.hospital_id, r.ambulance_unit_id into v_hospital_id, v_unit_id
      from public.admin_resolve_assignment(p_role, p_hospital_id, p_ambulance_unit_id) r;
  end if;

  update public.profiles
     set full_name = v_name,
         role = p_role,
         hospital_id = v_hospital_id,
         ambulance_unit_id = v_unit_id,
         is_active = coalesce(p_is_active, true)
   where id = p_user_id;

  -- Al desactivar, la sesión abierta deja de renovarse.
  if v_current.is_active and p_is_active is false then
    delete from auth.sessions s where s.user_id = p_user_id;
  end if;
end;
$$;
