-- Super administrador: una sola cuenta protegida que siempre existe.
--
-- Jerarquía:
--   * super admin -> agrega, modifica y desactiva administradores (y todo lo demás).
--   * admin       -> agrega, modifica y desactiva médicos, paramédicos, hospitales
--                    y ambulancias. No puede tocar a otros administradores.
--   * Nadie puede eliminar registros: solo desactivarlos.
--
-- La cuenta del super admin está protegida en la base de datos (no solo en la app):
--   * Solo él mismo puede editar su fila, y solo su nombre y contraseña.
--   * No se puede desactivar, cambiar de rol ni quitarle la marca.
--   * No se puede borrar, ni siquiera desde el panel de Supabase (el borrado en
--     auth.users se propaga a profiles y ahí se rechaza).
--
-- Primer super admin en un proyecto nuevo: crear la cuenta en Authentication y
-- ejecutar en el SQL Editor  select public.setup_super_admin('correo@dominio');
-- Solo funciona mientras no exista ninguno (ver supabase/MIGRACIONES.md).

alter table public.profiles
  add column is_super_admin boolean not null default false;

-- Como máximo uno
create unique index profiles_single_super_admin
  on public.profiles (is_super_admin) where is_super_admin;

alter table public.profiles
  add constraint profiles_super_admin_is_active_admin
  check (not is_super_admin or (role = 'admin' and is_active));

comment on column public.profiles.is_super_admin is
  'Cuenta protegida del sistema; gestiona administradores. Ver 20261130130000_super_admin.sql.';

-- Instalaciones existentes: el admin activo más antiguo pasa a ser el super admin.
update public.profiles
   set is_super_admin = true
 where id = (
   select p.id from public.profiles p
   where p.role = 'admin' and p.is_active
   order by p.created_at, p.id
   limit 1
 )
 and not exists (select 1 from public.profiles where is_super_admin);

-- Utilidades -----------------------------------------------------------------------

create or replace function public.app_is_super_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((
    select p.is_super_admin from public.profiles p
    where p.id = auth.uid() and p.is_active and p.role = 'admin'
  ), false);
$$;

-- Comprueba que el usuario actual puede gestionar la cuenta [p_target] (fila
-- actual) para pasarla al rol [p_new_role]. Lo usan las RPC del panel.
create or replace function public.admin_assert_can_manage(
  p_target uuid,
  p_new_role public.user_role
)
returns void
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_target public.profiles%rowtype;
begin
  perform public.admin_assert_admin();

  if p_target is not null then
    select * into v_target from public.profiles where id = p_target;
    if not found then
      raise exception 'El usuario no existe' using errcode = 'P0002';
    end if;
    if v_target.is_super_admin and p_target is distinct from auth.uid() then
      raise exception 'La cuenta del super administrador está protegida'
        using errcode = '42501';
    end if;
  end if;

  if not public.app_is_super_admin()
     and (p_new_role = 'admin' or v_target.role = 'admin')
     and p_target is distinct from auth.uid() then
    raise exception 'Solo el super administrador puede gestionar administradores'
      using errcode = '42501';
  end if;
end;
$$;

-- Guard de perfiles ------------------------------------------------------------------
-- Reemplaza el de 20261009120400_triggers.sql. La protección del super admin va
-- antes que cualquier excepción salvo SQL directo / service role (auth.uid() nulo).

create or replace function public.guard_profile_update()
returns trigger
language plpgsql
as $$
declare
  v_is_admin boolean;
begin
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
    if new.id is distinct from old.id
       or new.role is distinct from old.role
       or new.hospital_id is distinct from old.hospital_id
       or new.ambulance_unit_id is distinct from old.ambulance_unit_id
       or new.is_active is distinct from old.is_active then
      raise exception 'El super administrador no puede cambiar su rol ni desactivarse';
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

-- Nada borra al super admin (tampoco el borrado en cascada desde auth.users).
create or replace function public.guard_profile_delete()
returns trigger
language plpgsql
as $$
begin
  if old.is_super_admin then
    raise exception 'La cuenta del super administrador no se puede eliminar';
  end if;
  return old;
end;
$$;

create trigger profiles_guard_delete
before delete on public.profiles
for each row execute function public.guard_profile_delete();

-- RPC del panel (reemplazan las de 20261130120000) ---------------------------------

drop function if exists public.admin_list_users();

create function public.admin_list_users()
returns table (
  id uuid,
  email text,
  full_name text,
  role public.user_role,
  hospital_id uuid,
  hospital_name text,
  ambulance_unit_id uuid,
  ambulance_unit_label text,
  is_active boolean,
  is_super_admin boolean,
  created_at timestamptz,
  last_sign_in_at timestamptz
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  perform public.admin_assert_admin();

  return query
  select
    p.id,
    u.email::text,
    p.full_name,
    p.role,
    p.hospital_id,
    h.name,
    p.ambulance_unit_id,
    a.numero_economico,
    p.is_active,
    p.is_super_admin,
    p.created_at,
    u.last_sign_in_at
  from public.profiles p
  join auth.users u on u.id = p.id
  left join public.hospitals h on h.id = p.hospital_id
  left join public.ambulancias_unidades a on a.id = p.ambulance_unit_id
  order by p.is_super_admin desc, p.is_active desc, lower(coalesce(p.full_name, u.email));
end;
$$;

create or replace function public.admin_create_user(
  p_email text,
  p_password text,
  p_full_name text,
  p_role public.user_role,
  p_hospital_id uuid default null,
  p_ambulance_unit_id uuid default null
)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_email text := lower(trim(coalesce(p_email, '')));
  v_name text := nullif(trim(coalesce(p_full_name, '')), '');
  v_id uuid := gen_random_uuid();
  v_assignment record;
begin
  perform public.admin_assert_can_manage(null, p_role);

  if v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'Escribe un correo electrónico válido' using errcode = '22023';
  end if;
  if v_name is null then
    raise exception 'Escribe el nombre completo del usuario' using errcode = '22023';
  end if;
  perform public.admin_assert_password(p_password);
  select * into v_assignment
    from public.admin_resolve_assignment(p_role, p_hospital_id, p_ambulance_unit_id);

  if exists (select 1 from auth.users u where lower(u.email) = v_email) then
    raise exception 'Ya existe una cuenta con ese correo' using errcode = '23505';
  end if;

  insert into auth.users (
    instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
    confirmation_token, recovery_token, email_change_token_new, email_change
  ) values (
    '00000000-0000-0000-0000-000000000000', v_id, 'authenticated', 'authenticated', v_email,
    extensions.crypt(p_password, extensions.gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}', jsonb_build_object('full_name', v_name),
    now(), now(),
    -- GoTrue falla con "Database error querying schema" si estos tokens son NULL
    '', '', '', ''
  );

  insert into auth.identities (
    id, user_id, provider_id, provider, identity_data, last_sign_in_at, created_at, updated_at
  ) values (
    gen_random_uuid(), v_id, v_id::text, 'email',
    jsonb_build_object('sub', v_id::text, 'email', v_email, 'email_verified', true),
    null, now(), now()
  );

  -- on_auth_user_created ya creó el perfil como consulta_externa.
  update public.profiles
     set full_name = v_name,
         role = p_role,
         hospital_id = v_assignment.hospital_id,
         ambulance_unit_id = v_assignment.ambulance_unit_id,
         is_active = true
   where id = v_id;

  return v_id;
end;
$$;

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
  v_was_active boolean;
  v_assignment record;
begin
  perform public.admin_assert_can_manage(p_user_id, p_role);

  select p.is_active into v_was_active from public.profiles p where p.id = p_user_id;
  if v_name is null then
    raise exception 'Escribe el nombre completo del usuario' using errcode = '22023';
  end if;
  if p_user_id = auth.uid() and (p_role is distinct from 'admin' or p_is_active is not true) then
    raise exception 'No puedes quitarte el rol de administrador ni desactivar tu propia cuenta'
      using errcode = '22023';
  end if;
  select * into v_assignment
    from public.admin_resolve_assignment(p_role, p_hospital_id, p_ambulance_unit_id);

  update public.profiles
     set full_name = v_name,
         role = p_role,
         hospital_id = v_assignment.hospital_id,
         ambulance_unit_id = v_assignment.ambulance_unit_id,
         is_active = coalesce(p_is_active, true)
   where id = p_user_id;

  -- Al desactivar, la sesión abierta deja de renovarse.
  if v_was_active and p_is_active is false then
    delete from auth.sessions s where s.user_id = p_user_id;
  end if;
end;
$$;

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
  select p.role into v_role from public.profiles p where p.id = p_user_id;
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

-- Alta del primer super admin --------------------------------------------------------
-- Solo desde el SQL Editor de Supabase (rol postgres): no se expone a la app.
-- Convierte una cuenta ya creada en Authentication en el super admin, y solo
-- si todavía no existe ninguno; después ya no hace nada.

create or replace function public.setup_super_admin(p_email text)
returns text
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_id uuid;
begin
  if exists (select 1 from public.profiles where is_super_admin) then
    raise exception 'Ya existe un super administrador; esta función solo sirve para el primero';
  end if;

  select u.id into v_id from auth.users u
   where lower(u.email) = lower(trim(coalesce(p_email, '')));
  if v_id is null then
    raise exception 'No existe una cuenta con el correo %. Créala primero en Authentication > Users', p_email;
  end if;

  update public.profiles
     set role = 'admin',
         hospital_id = null,
         ambulance_unit_id = null,
         is_active = true,
         is_super_admin = true,
         full_name = coalesce(full_name, 'Super administrador')
   where id = v_id;

  return 'Listo: ' || p_email || ' es el super administrador';
end;
$$;

-- Permisos ----------------------------------------------------------------------------

revoke all on function public.app_is_super_admin() from public, anon;
grant execute on function public.app_is_super_admin() to authenticated;

revoke all on function public.admin_assert_can_manage(uuid, public.user_role) from public, anon, authenticated;
revoke all on function public.setup_super_admin(text) from public, anon, authenticated;

revoke all on function public.admin_list_users() from public, anon;
grant execute on function public.admin_list_users() to authenticated;
