-- Panel de administración: alta y gestión de usuarios, hospitales y ambulancias.
--
-- Crear una cuenta en Supabase Auth requiere privilegios que no pueden ir en la
-- app (service_role). Estas RPC son SECURITY DEFINER y solo las ejecuta un admin
-- activo: insertan en auth.users / auth.identities igual que supabase/seed.sql.
-- El trigger on_auth_user_created crea el perfil como consulta_externa y aquí
-- mismo se le asigna el rol, hospital o unidad que eligió el admin.
--
-- Reglas:
--   * medico     -> requiere hospital activo.
--   * paramedico -> requiere unidad de ambulancia activa.
--   * admin      -> sin hospital ni unidad.
--   * Un admin no puede desactivarse ni quitarse el rol a sí mismo.
--   * Desactivar a un usuario o cambiar su contraseña cierra sus sesiones.

-- Utilidades ---------------------------------------------------------------------

create or replace function public.admin_assert_admin()
returns void
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if public.app_current_role() is distinct from 'admin'::public.user_role then
    raise exception 'Solo un administrador puede realizar esta acción'
      using errcode = '42501';
  end if;
end;
$$;

-- Valida la combinación rol / hospital / unidad y devuelve los valores que se
-- guardan (hospital y unidad en null cuando el rol no los usa).
create or replace function public.admin_resolve_assignment(
  p_role public.user_role,
  p_hospital_id uuid,
  p_ambulance_unit_id uuid,
  out hospital_id uuid,
  out ambulance_unit_id uuid
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if p_role is null or p_role = 'consulta_externa' then
    raise exception 'Elige un rol válido: administrador, médico o paramédico'
      using errcode = '22023';
  end if;

  hospital_id := null;
  ambulance_unit_id := null;

  if p_role = 'medico' then
    if p_hospital_id is null then
      raise exception 'Un médico necesita un hospital asignado' using errcode = '22023';
    end if;
    perform 1 from public.hospitals h
      where h.id = p_hospital_id and h.is_deleted = false and h.is_active = true;
    if not found then
      raise exception 'El hospital elegido no existe o está inactivo' using errcode = '22023';
    end if;
    hospital_id := p_hospital_id;
  elsif p_role = 'paramedico' then
    if p_ambulance_unit_id is null then
      raise exception 'Un paramédico necesita una unidad de ambulancia asignada'
        using errcode = '22023';
    end if;
    perform 1 from public.ambulancias_unidades u
      where u.id = p_ambulance_unit_id and u.is_deleted = false and u.is_active = true;
    if not found then
      raise exception 'La unidad elegida no existe o está inactiva' using errcode = '22023';
    end if;
    ambulance_unit_id := p_ambulance_unit_id;
  end if;
end;
$$;

create or replace function public.admin_assert_password(p_password text)
returns void
language plpgsql
immutable
as $$
begin
  if p_password is null or length(p_password) < 8 then
    raise exception 'La contraseña debe tener al menos 8 caracteres' using errcode = '22023';
  end if;
  if length(p_password) > 72 then
    raise exception 'La contraseña no puede tener más de 72 caracteres' using errcode = '22023';
  end if;
end;
$$;

-- Usuarios -----------------------------------------------------------------------

create or replace function public.admin_list_users()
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
    p.created_at,
    u.last_sign_in_at
  from public.profiles p
  join auth.users u on u.id = p.id
  left join public.hospitals h on h.id = p.hospital_id
  left join public.ambulancias_unidades a on a.id = p.ambulance_unit_id
  order by p.is_active desc, lower(coalesce(p.full_name, u.email));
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
  perform public.admin_assert_admin();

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
  perform public.admin_assert_admin();

  select p.is_active into v_was_active from public.profiles p where p.id = p_user_id;
  if not found then
    raise exception 'El usuario no existe' using errcode = 'P0002';
  end if;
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
begin
  perform public.admin_assert_admin();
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

-- Hospitales ---------------------------------------------------------------------

create or replace function public.admin_list_hospitals()
returns table (
  id uuid,
  name text,
  address text,
  is_public boolean,
  contact_phone text,
  center_kind public.hospital_reception_kind,
  accepted_insurance text[],
  latitude double precision,
  longitude double precision,
  is_active boolean,
  medico_count int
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
    h.id,
    h.name,
    h.address,
    h.is_public,
    h.contact_phone,
    h.center_kind,
    h.accepted_insurance,
    st_y(h.location::geometry),
    st_x(h.location::geometry),
    h.is_active,
    (select count(*)::int from public.profiles p
      where p.hospital_id = h.id and p.role = 'medico' and p.is_active)
  from public.hospitals h
  where h.is_deleted = false
  order by h.is_active desc, lower(h.name);
end;
$$;

-- p_id null = crear; si no, edita ese hospital. Devuelve el id.
create or replace function public.admin_save_hospital(
  p_id uuid,
  p_name text,
  p_address text,
  p_is_public boolean,
  p_contact_phone text,
  p_center_kind public.hospital_reception_kind,
  p_accepted_insurance text[],
  p_latitude double precision,
  p_longitude double precision,
  p_is_active boolean
)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_name text := nullif(trim(coalesce(p_name, '')), '');
  v_location geography;
  v_insurance text[];
  v_id uuid;
begin
  perform public.admin_assert_admin();

  if v_name is null then
    raise exception 'Escribe el nombre del hospital' using errcode = '22023';
  end if;
  if (p_latitude is null) <> (p_longitude is null) then
    raise exception 'Escribe latitud y longitud, o deja ambas vacías' using errcode = '22023';
  end if;
  if p_latitude is not null then
    if p_latitude not between -90 and 90 or p_longitude not between -180 and 180 then
      raise exception 'Las coordenadas no son válidas' using errcode = '22023';
    end if;
    v_location := st_setsrid(st_makepoint(p_longitude, p_latitude), 4326)::geography;
  end if;

  select coalesce(array_agg(distinct x order by x), '{}')
    into v_insurance
    from unnest(coalesce(p_accepted_insurance, '{}')) as t(raw),
         lateral (select nullif(trim(raw), '') as x) n
   where x is not null;

  if p_id is null then
    insert into public.hospitals (
      name, address, is_public, contact_phone, center_kind, accepted_insurance, location, is_active
    ) values (
      v_name, nullif(trim(coalesce(p_address, '')), ''), p_is_public,
      nullif(trim(coalesce(p_contact_phone, '')), ''), p_center_kind, v_insurance, v_location,
      coalesce(p_is_active, true)
    )
    returning id into v_id;
  else
    update public.hospitals
       set name = v_name,
           address = nullif(trim(coalesce(p_address, '')), ''),
           is_public = p_is_public,
           contact_phone = nullif(trim(coalesce(p_contact_phone, '')), ''),
           center_kind = p_center_kind,
           accepted_insurance = v_insurance,
           location = v_location,
           is_active = coalesce(p_is_active, true)
     where id = p_id and is_deleted = false
    returning id into v_id;
    if v_id is null then
      raise exception 'El hospital no existe' using errcode = 'P0002';
    end if;
  end if;

  return v_id;
end;
$$;

-- Ambulancias --------------------------------------------------------------------

create or replace function public.admin_list_ambulance_units()
returns table (
  id uuid,
  numero_economico text,
  unit_type text,
  is_active boolean,
  paramedic_count int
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
    a.id,
    a.numero_economico,
    a.unit_type,
    a.is_active,
    (select count(*)::int from public.profiles p
      where p.ambulance_unit_id = a.id and p.role = 'paramedico' and p.is_active)
  from public.ambulancias_unidades a
  where a.is_deleted = false
  order by a.is_active desc, a.numero_economico;
end;
$$;

create or replace function public.admin_save_ambulance_unit(
  p_id uuid,
  p_numero_economico text,
  p_unit_type text,
  p_is_active boolean
)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_numero text := upper(nullif(trim(coalesce(p_numero_economico, '')), ''));
  v_id uuid;
begin
  perform public.admin_assert_admin();

  if v_numero is null then
    raise exception 'Escribe el número económico de la unidad' using errcode = '22023';
  end if;
  if exists (
    select 1 from public.ambulancias_unidades a
    where upper(a.numero_economico) = v_numero and a.id is distinct from p_id
  ) then
    raise exception 'Ya existe una unidad con ese número económico' using errcode = '23505';
  end if;

  if p_id is null then
    insert into public.ambulancias_unidades (numero_economico, unit_type, is_active)
    values (v_numero, nullif(trim(coalesce(p_unit_type, '')), ''), coalesce(p_is_active, true))
    returning id into v_id;
  else
    update public.ambulancias_unidades
       set numero_economico = v_numero,
           unit_type = nullif(trim(coalesce(p_unit_type, '')), ''),
           is_active = coalesce(p_is_active, true)
     where id = p_id and is_deleted = false
    returning id into v_id;
    if v_id is null then
      raise exception 'La unidad no existe' using errcode = 'P0002';
    end if;
  end if;

  return v_id;
end;
$$;

-- Permisos -----------------------------------------------------------------------
-- Las auxiliares no se exponen; las RPC del panel solo para usuarios autenticados
-- (cada una vuelve a comprobar que sea admin).

revoke all on function public.admin_assert_admin() from public, anon, authenticated;
revoke all on function public.admin_resolve_assignment(public.user_role, uuid, uuid) from public, anon, authenticated;
revoke all on function public.admin_assert_password(text) from public, anon, authenticated;

revoke all on function public.admin_list_users() from public, anon;
revoke all on function public.admin_create_user(text, text, text, public.user_role, uuid, uuid) from public, anon;
revoke all on function public.admin_update_user(uuid, text, public.user_role, uuid, uuid, boolean) from public, anon;
revoke all on function public.admin_set_user_password(uuid, text) from public, anon;
revoke all on function public.admin_list_hospitals() from public, anon;
revoke all on function public.admin_save_hospital(uuid, text, text, boolean, text, public.hospital_reception_kind, text[], double precision, double precision, boolean) from public, anon;
revoke all on function public.admin_list_ambulance_units() from public, anon;
revoke all on function public.admin_save_ambulance_unit(uuid, text, text, boolean) from public, anon;

grant execute on function public.admin_list_users() to authenticated;
grant execute on function public.admin_create_user(text, text, text, public.user_role, uuid, uuid) to authenticated;
grant execute on function public.admin_update_user(uuid, text, public.user_role, uuid, uuid, boolean) to authenticated;
grant execute on function public.admin_set_user_password(uuid, text) to authenticated;
grant execute on function public.admin_list_hospitals() to authenticated;
grant execute on function public.admin_save_hospital(uuid, text, text, boolean, text, public.hospital_reception_kind, text[], double precision, double precision, boolean) to authenticated;
grant execute on function public.admin_list_ambulance_units() to authenticated;
grant execute on function public.admin_save_ambulance_unit(uuid, text, text, boolean) to authenticated;
