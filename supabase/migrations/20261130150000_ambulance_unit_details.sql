-- Detalle de las unidades de ambulancia para el panel de administración.
--
-- * plates: placas del vehículo (opcional, únicas).
-- * equipment: equipamiento a bordo, elegido de un catálogo en la app
--   (lib/features/admin/domain/constants/admin_ambulance_catalog.dart).
-- * responsible_id: paramédico responsable; siempre forma parte de la unidad.
-- * unit_type sigue siendo texto: la app ofrece los tipos comunes (NOM-034) y
--   «Otra» para escribir uno distinto.
--
-- El personal de la unidad se gestiona desde la propia unidad: el admin agrega
-- o quita paramédicos y puede vaciarla. Por eso un paramédico ya puede quedar
-- sin unidad asignada (antes era obligatoria).

alter table public.ambulancias_unidades
  add column plates text,
  add column equipment text[] not null default '{}',
  add column responsible_id uuid references public.profiles (id) on delete set null;

create unique index ambulancias_unidades_plates_unique
  on public.ambulancias_unidades (upper(plates)) where plates is not null;

comment on column public.ambulancias_unidades.responsible_id is
  'Paramédico responsable de la unidad (es miembro de ella: profiles.ambulance_unit_id).';

-- Asignación de rol: la unidad del paramédico pasa a ser opcional -------------------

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
  elsif p_role = 'paramedico' and p_ambulance_unit_id is not null then
    perform 1 from public.ambulancias_unidades u
      where u.id = p_ambulance_unit_id and u.is_deleted = false and u.is_active = true;
    if not found then
      raise exception 'La unidad elegida no existe o está inactiva' using errcode = '22023';
    end if;
    ambulance_unit_id := p_ambulance_unit_id;
  end if;
end;
$$;

-- Si un paramédico deja la unidad (por cualquier vía), deja de ser su responsable.
create or replace function public.clear_unit_responsible()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if old.ambulance_unit_id is not null
     and (new.ambulance_unit_id is distinct from old.ambulance_unit_id
          or new.role is distinct from 'paramedico') then
    update public.ambulancias_unidades
       set responsible_id = null
     where id = old.ambulance_unit_id and responsible_id = new.id;
  end if;
  return new;
end;
$$;

create trigger profiles_clear_unit_responsible
after update of ambulance_unit_id, role on public.profiles
for each row execute function public.clear_unit_responsible();

-- Lista de unidades con su personal ---------------------------------------------------

drop function if exists public.admin_list_ambulance_units();

create function public.admin_list_ambulance_units()
returns table (
  id uuid,
  numero_economico text,
  unit_type text,
  plates text,
  equipment text[],
  is_active boolean,
  responsible_id uuid,
  responsible_name text,
  paramedic_count int,
  members jsonb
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
    a.plates,
    a.equipment,
    a.is_active,
    a.responsible_id,
    r.full_name,
    (select count(*)::int from public.profiles p
      where p.ambulance_unit_id = a.id and p.role = 'paramedico' and p.is_active),
    coalesce((
      select jsonb_agg(
               jsonb_build_object(
                 'id', p.id,
                 'full_name', p.full_name,
                 'email', u.email,
                 'is_active', p.is_active
               )
               order by p.is_active desc, lower(coalesce(p.full_name, u.email))
             )
      from public.profiles p
      join auth.users u on u.id = p.id
      where p.ambulance_unit_id = a.id and p.role = 'paramedico'
    ), '[]'::jsonb)
  from public.ambulancias_unidades a
  left join public.profiles r on r.id = a.responsible_id
  where a.is_deleted = false
  order by a.is_active desc, a.numero_economico;
end;
$$;

-- Guardar unidad, equipamiento, responsable y personal ----------------------------------
-- p_member_ids: lista completa del personal (los que no estén salen de la unidad);
-- null deja el personal como está. El responsable se agrega al personal si falta.

drop function if exists public.admin_save_ambulance_unit(uuid, text, text, boolean);

create function public.admin_save_ambulance_unit(
  p_id uuid,
  p_numero_economico text,
  p_unit_type text,
  p_is_active boolean,
  p_plates text default null,
  p_equipment text[] default '{}',
  p_responsible_id uuid default null,
  p_member_ids uuid[] default null
)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_numero text := upper(nullif(trim(coalesce(p_numero_economico, '')), ''));
  v_plates text := upper(nullif(trim(coalesce(p_plates, '')), ''));
  v_members uuid[] := p_member_ids;
  v_equipment text[];
  v_id uuid;
begin
  perform public.admin_assert_admin();

  if v_numero is null then
    raise exception 'Escribe el número de unidad' using errcode = '22023';
  end if;
  if exists (
    select 1 from public.ambulancias_unidades a
    where upper(a.numero_economico) = v_numero and a.id is distinct from p_id
  ) then
    raise exception 'Ya existe una unidad con ese número' using errcode = '23505';
  end if;
  if v_plates is not null and exists (
    select 1 from public.ambulancias_unidades a
    where upper(a.plates) = v_plates and a.id is distinct from p_id
  ) then
    raise exception 'Ya existe una unidad con esas placas' using errcode = '23505';
  end if;

  select coalesce(array_agg(distinct x order by x), '{}')
    into v_equipment
    from unnest(coalesce(p_equipment, '{}')) as t(raw),
         lateral (select nullif(trim(raw), '') as x) n
   where x is not null;

  if p_responsible_id is not null then
    if v_members is not null and not (p_responsible_id = any(v_members)) then
      v_members := array_append(v_members, p_responsible_id);
    end if;
    perform 1 from public.profiles p
      where p.id = p_responsible_id and p.role = 'paramedico' and p.is_active;
    if not found then
      raise exception 'El responsable debe ser un paramédico activo' using errcode = '22023';
    end if;
  end if;

  if v_members is not null and exists (
    select 1 from unnest(v_members) m(id)
    left join public.profiles p on p.id = m.id
    where p.id is null or p.role is distinct from 'paramedico'
  ) then
    raise exception 'Solo se pueden agregar paramédicos a una unidad' using errcode = '22023';
  end if;

  if p_id is null then
    insert into public.ambulancias_unidades (numero_economico, unit_type, plates, equipment, is_active)
    values (v_numero, nullif(trim(coalesce(p_unit_type, '')), ''), v_plates, v_equipment,
            coalesce(p_is_active, true))
    returning id into v_id;
  else
    update public.ambulancias_unidades
       set numero_economico = v_numero,
           unit_type = nullif(trim(coalesce(p_unit_type, '')), ''),
           plates = v_plates,
           equipment = v_equipment,
           is_active = coalesce(p_is_active, true)
     where id = p_id and is_deleted = false
    returning id into v_id;
    if v_id is null then
      raise exception 'La unidad no existe' using errcode = 'P0002';
    end if;
  end if;

  -- Personal: quienes salen quedan sin unidad; quienes entran se mueven aquí.
  if v_members is not null then
    update public.profiles
       set ambulance_unit_id = null
     where ambulance_unit_id = v_id and role = 'paramedico' and not (id = any(v_members));
    update public.profiles
       set ambulance_unit_id = v_id
     where id = any(v_members) and ambulance_unit_id is distinct from v_id;
  elsif p_responsible_id is not null then
    update public.profiles
       set ambulance_unit_id = v_id
     where id = p_responsible_id and ambulance_unit_id is distinct from v_id;
  end if;

  -- Al final: mover personal pudo limpiar al responsable anterior (trigger).
  update public.ambulancias_unidades set responsible_id = p_responsible_id where id = v_id;

  return v_id;
end;
$$;

revoke all on function public.clear_unit_responsible() from public, anon, authenticated;
revoke all on function public.admin_list_ambulance_units() from public, anon;
revoke all on function public.admin_save_ambulance_unit(uuid, text, text, boolean, text, text[], uuid, uuid[]) from public, anon;
grant execute on function public.admin_list_ambulance_units() to authenticated;
grant execute on function public.admin_save_ambulance_unit(uuid, text, text, boolean, text, text[], uuid, uuid[]) to authenticated;
