-- =====================================================================
--  TRUCK SHOP — 9. PAPELERA DE RECICLAJE
--  Todo lo que se elimina de Trabajos, Aceites, Requerimientos y Engrase
--  se guarda en la tabla "papelera" con el usuario que lo eliminó y la
--  fecha y hora. Solo el administrador puede ver la papelera y
--  restablecer un registro (vuelve a su tabla con el mismo id y datos).
--  Pégalo UNA vez en Supabase → SQL Editor → Run. Se puede volver a
--  ejecutar sin problema.
-- =====================================================================

create table if not exists public.papelera (
  id                    bigint generated always as identity primary key,
  tabla                 text not null,          -- trabajos | aceites | requerimientos | engrases
  registro_id           text not null,          -- id del registro eliminado
  datos                 jsonb not null,         -- el registro completo, tal como estaba
  eliminado_por         uuid,
  eliminado_por_usuario text,
  eliminado_por_nombre  text,
  eliminado_en          timestamptz not null default now()
);
create index if not exists papelera_eliminado_en_idx on public.papelera (eliminado_en desc);

-- Solo el administrador la puede leer. Nadie escribe directo en ella:
-- se llena sola al eliminar y se vacía al restablecer (funciones de abajo).
alter table public.papelera enable row level security;
drop policy if exists papelera_leer on public.papelera;
create policy papelera_leer on public.papelera for select to authenticated using (public.es_admin());

-- Al eliminar un registro se copia a la papelera con quién y cuándo.
create or replace function public.guardar_en_papelera()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_usuario text;
  v_nombre  text;
begin
  select p.usuario, p.nombre into v_usuario, v_nombre from public.perfiles p where p.id = auth.uid();
  insert into public.papelera (tabla, registro_id, datos, eliminado_por, eliminado_por_usuario, eliminado_por_nombre)
  values (tg_table_name, old.id::text, to_jsonb(old), auth.uid(), v_usuario, v_nombre);
  return old;
end;
$$;

do $$
declare t text;
begin
  foreach t in array array['trabajos', 'aceites', 'requerimientos', 'engrases'] loop
    if to_regclass('public.' || t) is not null then
      execute format('drop trigger if exists papelera_al_eliminar on public.%I', t);
      execute format('create trigger papelera_al_eliminar after delete on public.%I for each row execute function public.guardar_en_papelera()', t);
    end if;
  end loop;
end $$;

-- Restablecer (solo el administrador): el registro vuelve a su tabla con
-- el mismo id y todos sus datos, y sale de la papelera.
create or replace function public.restaurar_papelera(p_id bigint)
returns text language plpgsql security definer set search_path = public as $$
declare
  r public.papelera;
begin
  if not public.es_admin() then
    raise exception 'Solo el administrador puede restablecer registros.';
  end if;
  select * into r from public.papelera where id = p_id for update;
  if not found then
    raise exception 'El registro ya no está en la papelera.';
  end if;
  if r.tabla not in ('trabajos', 'aceites', 'requerimientos', 'engrases') then
    raise exception 'No se puede restablecer este tipo de registro.';
  end if;
  execute format(
    'insert into public.%I select * from jsonb_populate_record(null::public.%I, $1) on conflict (id) do nothing',
    r.tabla, r.tabla) using r.datos;
  delete from public.papelera where id = p_id;
  return r.tabla;
end;
$$;

revoke all on function public.restaurar_papelera(bigint) from public, anon;
grant execute on function public.restaurar_papelera(bigint) to authenticated;
grant select on public.papelera to authenticated;

-- Eliminar definitivamente un registro de la papelera (solo el administrador).
create or replace function public.eliminar_de_papelera(p_id bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.es_admin() then
    raise exception 'Solo el administrador puede eliminar definitivamente.';
  end if;
  delete from public.papelera where id = p_id;
end;
$$;

-- Vaciar la papelera (solo el administrador): todo, o solo un tipo
-- (trabajos, aceites, requerimientos o engrases). Devuelve cuántos borró.
create or replace function public.vaciar_papelera(p_tabla text default null)
returns integer language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if not public.es_admin() then
    raise exception 'Solo el administrador puede vaciar la papelera.';
  end if;
  delete from public.papelera where p_tabla is null or tabla = p_tabla;
  get diagnostics n = row_count;
  return n;
end;
$$;

revoke all on function public.eliminar_de_papelera(bigint) from public, anon;
revoke all on function public.vaciar_papelera(text) from public, anon;
grant execute on function public.eliminar_de_papelera(bigint) to authenticated;
grant execute on function public.vaciar_papelera(text) to authenticated;
