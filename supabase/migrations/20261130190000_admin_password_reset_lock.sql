-- Cambio de contraseña desde el panel sin carrera con un cambio de rol.
--
-- admin_set_user_password leía el rol del usuario sin bloquear la fila: si el
-- super admin lo ascendía a administrador al mismo tiempo, un admin normal podía
-- cambiarle la contraseña con el rol anterior ya comprobado. Ahora bloquea la
-- fila del perfil antes de leer el rol (espera a un cambio en curso y ve el ya
-- confirmado) y mantiene el bloqueo hasta cambiar la contraseña.

create or replace function public.admin_set_user_password(
  p_user_id uuid,
  p_password text
)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_role public.user_role;
begin
  select p.role into v_role from public.profiles p where p.id = p_user_id for update;
  perform public.admin_assert_can_manage(p_user_id, v_role);
  perform public.admin_assert_password(p_password);

  update auth.users
     set encrypted_password = extensions.crypt(p_password, extensions.gen_salt('bf')),
         updated_at = now()
   where id = p_user_id;
  if not found then
    raise exception 'El usuario no existe' using errcode = 'P0002';
  end if;

  -- Las sesiones abiertas con la contraseña anterior se cierran (salvo la propia).
  delete from auth.sessions s
   where s.user_id = p_user_id and p_user_id is distinct from auth.uid();
end;
$$;
