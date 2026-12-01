-- Integridad al guardar unidades de ambulancia y su personal.
--
-- * Bloqueos en orden fijo: primero las unidades implicadas (la que se guarda y
--   las de origen del personal que llega) por id, luego los perfiles por id. Así
--   dos guardados que se pasan paramédicos (y el trigger clear_unit_responsible)
--   no se bloquean entre sí. admin_update_user usa el mismo orden.
-- * El responsable y el personal se validan con sus perfiles ya bloqueados: un
--   cambio de rol simultáneo espera o hace fallar el guardado.
-- * A una unidad que queda inactiva no se le puede agregar personal (igual que
--   admin_resolve_assignment); sí quitarlo, o agregarlo en el mismo guardado que
--   la activa.
-- * responsible_id solo admite NULL o un paramédico de esa misma unidad, también
--   en escrituras directas (trigger).

create or replace function public.admin_save_ambulance_unit(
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
  v_active boolean := coalesce(p_is_active, true);
  v_members uuid[] := p_member_ids;
  v_incoming uuid[];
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

  if p_responsible_id is not null and v_members is not null
     and not (p_responsible_id = any(v_members)) then
    v_members := array_append(v_members, p_responsible_id);
  end if;
  -- Quienes llegan a la unidad: el personal enviado, o solo el responsable
  v_incoming := coalesce(v_members, array_remove(array[p_responsible_id], null));

  -- 1. Unidades: la que se guarda y las de origen de quienes llegan
  perform 1 from public.ambulancias_unidades a
   where a.id = p_id
      or a.id in (select p.ambulance_unit_id from public.profiles p where p.id = any(v_incoming))
   order by a.id
   for update;

  -- 2. Perfiles: quienes llegan y el personal actual de la unidad
  perform 1 from public.profiles p
   where p.id = any(v_incoming)
      or (p_id is not null and p.ambulance_unit_id = p_id and p.role = 'paramedico')
   order by p.id
   for update;

  -- 3. Validaciones con los perfiles ya bloqueados
  if p_responsible_id is not null then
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

  if not v_active and exists (
    select 1 from public.profiles p
    where p.id = any(v_incoming) and p.ambulance_unit_id is distinct from p_id
  ) then
    raise exception 'No se puede agregar personal a una unidad inactiva; actívala primero'
      using errcode = '22023';
  end if;

  if p_id is null then
    insert into public.ambulancias_unidades (numero_economico, unit_type, plates, equipment, is_active)
    values (v_numero, nullif(trim(coalesce(p_unit_type, '')), ''), v_plates, v_equipment, v_active)
    returning id into v_id;
  else
    update public.ambulancias_unidades
       set numero_economico = v_numero,
           unit_type = nullif(trim(coalesce(p_unit_type, '')), ''),
           plates = v_plates,
           equipment = v_equipment,
           is_active = v_active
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

-- responsible_id: NULL o un paramédico de la misma unidad ---------------------------

create or replace function public.guard_unit_responsible()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.responsible_id is not null and not exists (
    select 1 from public.profiles p
    where p.id = new.responsible_id
      and p.role = 'paramedico'
      and p.ambulance_unit_id = new.id
  ) then
    raise exception 'El responsable debe ser un paramédico de esta unidad' using errcode = '23514';
  end if;
  return new;
end;
$$;

revoke all on function public.guard_unit_responsible() from public, anon, authenticated;

create trigger ambulancias_unidades_guard_responsible
before insert or update of responsible_id on public.ambulancias_unidades
for each row execute function public.guard_unit_responsible();
