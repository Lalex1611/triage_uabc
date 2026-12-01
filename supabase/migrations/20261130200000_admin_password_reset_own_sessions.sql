-- Al cambiar la contraseña propia desde el panel se cierran las demás sesiones.
--
-- Antes, si el admin cambiaba su propia contraseña no se cerraba ninguna de sus
-- sesiones (otros dispositivos seguían entrando con la anterior). Ahora solo se
-- conserva la sesión desde la que se hace el cambio (session_id del JWT); si no
-- viene, se cierran todas. Para otro usuario se siguen cerrando todas.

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

  -- Las sesiones abiertas con la contraseña anterior se cierran (salvo la actual
  -- si el cambio es de la contraseña propia).
  delete from auth.sessions s
   where s.user_id = p_user_id
     and (
       p_user_id is distinct from auth.uid()
       or s.id is distinct from nullif(auth.jwt() ->> 'session_id', '')::uuid
     );
end;
$$;
