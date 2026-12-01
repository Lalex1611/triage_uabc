-- setup_super_admin también confirma el correo del super admin si falta.
--
-- tool/ensure_super_admin.dart no cambia la contraseña de una cuenta que ya
-- existe, pero si esa cuenta no tenía el correo confirmado (creada desde el
-- panel sin «Auto confirm», por ejemplo) no podía iniciar sesión aunque el
-- script dijera que sí. Ahora se confirma aquí, en ambos casos (recién marcada
-- o ya marcada), y el mensaje lo indica. La contraseña no se toca.

create or replace function public.setup_super_admin(p_email text)
returns text
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_email text := lower(trim(coalesce(p_email, '')));
  v_id uuid;
  v_current text;
  v_confirmed text := '';
begin
  select lower(u.email) into v_current
    from public.profiles p join auth.users u on u.id = p.id
   where p.is_super_admin;

  if v_current is not null and v_current <> v_email then
    raise exception 'Ya existe otro super administrador (%); no se reemplaza', v_current;
  end if;

  select u.id into v_id from auth.users u where lower(u.email) = v_email;
  if v_id is null then
    raise exception 'No existe una cuenta con el correo %. Créala primero en Authentication > Users', p_email;
  end if;

  update auth.users
     set email_confirmed_at = now(), updated_at = now()
   where id = v_id and email_confirmed_at is null;
  if found then
    v_confirmed := ' (correo confirmado)';
  end if;

  if v_current = v_email then
    return 'Sin cambios: ' || v_email || ' ya es el super administrador' || v_confirmed;
  end if;

  update public.profiles
     set role = 'admin',
         hospital_id = null,
         ambulance_unit_id = null,
         is_active = true,
         is_super_admin = true,
         full_name = coalesce(full_name, 'Super administrador')
   where id = v_id;

  return 'Listo: ' || v_email || ' es el super administrador' || v_confirmed;
end;
$$;

revoke all on function public.setup_super_admin(text) from public, anon, authenticated;
grant execute on function public.setup_super_admin(text) to service_role;
