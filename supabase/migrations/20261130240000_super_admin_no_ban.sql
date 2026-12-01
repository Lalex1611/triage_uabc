-- El super admin no se puede bloquear (ban) en Supabase Auth.
--
-- El guard de perfiles protege su fila en public.profiles, pero desde el panel
-- de Supabase (Authentication > Ban user) o con la llave de servicio se podía
-- poner banned_until en auth.users y dejarlo sin poder entrar. Quitarle un
-- bloqueo sí se permite; a los demás usuarios no les afecta.

create or replace function public.guard_super_admin_ban()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.banned_until is not null
     and new.banned_until > now()
     and new.banned_until is distinct from old.banned_until
     and exists (select 1 from public.profiles p where p.id = new.id and p.is_super_admin) then
    raise exception 'La cuenta del super administrador no se puede bloquear';
  end if;
  return new;
end;
$$;

revoke all on function public.guard_super_admin_ban() from public, anon, authenticated;

create trigger auth_users_guard_super_admin_ban
before update of banned_until on auth.users
for each row execute function public.guard_super_admin_ban();
