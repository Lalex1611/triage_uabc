-- Límite de la contraseña en bytes, no en caracteres.
--
-- bcrypt (crypt con gen_salt('bf')) solo usa los primeros 72 bytes: una
-- contraseña con acentos o emojis de menos de 72 caracteres podía pasar de 72
-- bytes y guardarse truncada sin aviso. El mínimo sigue siendo de 8 caracteres.

create or replace function public.admin_assert_password(p_password text)
returns void
language plpgsql
immutable
as $$
begin
  if p_password is null or length(p_password) < 8 then
    raise exception 'La contraseña debe tener al menos 8 caracteres' using errcode = '22023';
  end if;
  if octet_length(p_password) > 72 then
    raise exception 'La contraseña es demasiado larga (máximo 72 bytes; los acentos y emojis ocupan más de uno)'
      using errcode = '22023';
  end if;
end;
$$;
