-- Ejecutar una vez como postgres. No modifica inventario ni consumos originales.
begin;
alter table public.bitacoras
    add column repuestos_manuales jsonb not null default '[]'::jsonb,
    add column revision_repuestos integer not null default 0;

create table campoterra_private.historial_repuestos_manuales (
    id bigint generated always as identity primary key,
    id_bitacora integer not null references public.bitacoras,
    encargado uuid not null references auth.users,
    fecha timestamptz not null default now(),
    anteriores jsonb not null,
    nuevos jsonb not null
);
alter table campoterra_private.historial_repuestos_manuales enable row level security;
revoke all on campoterra_private.historial_repuestos_manuales from public, anon, authenticated;

create function public.guardar_repuestos_manuales(p_folio integer, p_revision integer, p_repuestos jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare actual public.bitacoras%rowtype; item jsonb; cantidad numeric;
    limpio jsonb := '[]'::jsonb;
begin
    perform 1 from campoterra_private.accesos
        where auth_user_id=auth.uid() and tipo='encargado' and activo for share;
    if not found then raise sqlstate 'PT403' using message='Acceso exclusivo del encargado activo'; end if;
    if p_revision is null or p_revision < 0 or p_repuestos is null
        or jsonb_typeof(p_repuestos)<>'array' then
        raise sqlstate 'PT422' using message='Lista de repuestos inválida';
    end if;
    if jsonb_array_length(p_repuestos)>30 then
        raise sqlstate 'PT422' using message='Máximo 30 repuestos manuales';
    end if;
    for item in select value from jsonb_array_elements(p_repuestos) loop
        if jsonb_typeof(item)<>'object' or jsonb_typeof(item->'nombre') is distinct from 'string'
            or jsonb_typeof(item->'unidad') is distinct from 'string'
            or jsonb_typeof(item->'cantidad') is distinct from 'number'
            or length(trim(item->>'nombre')) not between 1 and 120
            or length(trim(item->>'unidad')) not between 1 and 30 then
            raise sqlstate 'PT422' using message='Indica nombre, cantidad y unidad válidos';
        end if;
        cantidad := (item->>'cantidad')::numeric;
        if cantidad <= 0 or cantidad > 1000000 or cantidad <> round(cantidad,3) then
            raise sqlstate 'PT422' using message='Cantidad mayor que cero, máximo 1000000 y tres decimales';
        end if;
        limpio := limpio || jsonb_build_array(jsonb_build_object('nombre',trim(item->>'nombre'),
            'cantidad',cantidad,'unidad',trim(item->>'unidad')));
    end loop;
    select * into actual from public.bitacoras where id_bitacora=p_folio for update;
    if not found then raise sqlstate 'PT404' using message='La bitácora ya no existe'; end if;
    -- Un reintento de la misma actualización no genera otra modificación.
    if actual.repuestos_manuales=limpio then
        return jsonb_build_object('repuestos_manuales',limpio,'revision_repuestos',actual.revision_repuestos);
    end if;
    if actual.revision_repuestos<>p_revision then
        raise sqlstate 'PT409' using message='Otro usuario modificó los repuestos. Cierra y actualiza el historial antes de editar.';
    end if;
    insert into campoterra_private.historial_repuestos_manuales(id_bitacora,encargado,anteriores,nuevos)
        values(p_folio,auth.uid(),actual.repuestos_manuales,limpio);
    update public.bitacoras set repuestos_manuales=limpio, revision_repuestos=revision_repuestos+1
        where id_bitacora=p_folio;
    return jsonb_build_object('repuestos_manuales',limpio,'revision_repuestos',actual.revision_repuestos+1);
end;
$$;
revoke all on function public.guardar_repuestos_manuales(integer,integer,jsonb) from public, anon, authenticated;
grant execute on function public.guardar_repuestos_manuales(integer,integer,jsonb) to authenticated;
commit;
