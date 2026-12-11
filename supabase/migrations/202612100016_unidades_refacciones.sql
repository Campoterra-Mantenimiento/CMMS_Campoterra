-- Unidades fijas y cantidades exactas de hasta tres decimales.
-- No convierte ni reasigna las existencias anteriores.
begin;
alter table public.piezas add column unidad_medida text
 check (unidad_medida in ('pieza','litro','mililitro','kilogramo','gramo','metro','centimetro','metro_cuadrado','metro_cubico','par','juego','rollo','envase'));
alter table public.piezas alter column stock type numeric(16,3), alter column stock_minimo type numeric(16,3);
alter table public.movimientos_piezas alter column cantidad type numeric(16,3);
alter table public.movimientos_piezas add column unidad_medida text;

create function public.configurar_unidad_refaccion(p_pieza integer, p_unidad text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare pieza public.piezas%rowtype;
begin
 perform 1 from campoterra_private.accesos where auth_user_id=auth.uid() and tipo='encargado' and activo for share;
 if not found then raise sqlstate 'PT403' using message='Acceso exclusivo del encargado activo'; end if;
 if p_unidad is null or p_unidad not in ('pieza','litro','mililitro','kilogramo','gramo','metro','centimetro','metro_cuadrado','metro_cubico','par','juego','rollo','envase') then
  raise sqlstate 'PT422' using message='Selecciona una unidad de medida válida'; end if;
 select * into pieza from public.piezas where id_pieza=p_pieza for update;
 if not found then raise sqlstate 'PT404' using message='La refacción no existe'; end if;
 if pieza.unidad_medida is not null and pieza.unidad_medida<>p_unidad then
  raise sqlstate 'PT409' using message='La unidad ya está definida. Crea otra refacción para una unidad diferente; no se convierten existencias'; end if;
 if p_unidad in ('pieza','par','juego','rollo','envase') and
    (pieza.stock<>trunc(pieza.stock) or pieza.stock_minimo<>trunc(pieza.stock_minimo)) then
  raise sqlstate 'PT422' using message='Esta unidad solo admite cantidades enteras'; end if;
 update public.piezas set unidad_medida=p_unidad where id_pieza=p_pieza returning * into pieza;
 return to_jsonb(pieza);
end; $$;
revoke all on function public.configurar_unidad_refaccion(integer,text) from public,anon,authenticated;
grant execute on function public.configurar_unidad_refaccion(integer,text) to authenticated;

-- Solo se usa dentro de funciones protegidas. No redondea cantidades inválidas.
create function campoterra_private.validar_cantidad(p_cantidad numeric,p_unidad text,p_cero boolean default false)
returns void language plpgsql set search_path='' as $$
begin
 if p_cantidad is null or p_cantidad::text in ('NaN','Infinity','-Infinity') or
    p_cantidad<0 or (not p_cero and p_cantidad=0) or p_cantidad>2147483647 or p_cantidad<>round(p_cantidad,3) then
  raise sqlstate 'PT422' using message='Cantidad inválida: usa hasta tres decimales y un valor dentro del rango permitido'; end if;
 if (p_unidad is null or p_unidad in ('pieza','par','juego','rollo','envase')) and p_cantidad<>trunc(p_cantidad) then
  raise sqlstate 'PT422' using message='Esta unidad requiere cantidades enteras; define una unidad de medida para fracciones'; end if;
end; $$;
revoke all on function campoterra_private.validar_cantidad(numeric,text,boolean) from public,anon,authenticated;

drop function public.crear_refaccion(text,text,text);
create function public.crear_refaccion(p_nombre text, p_codigo text, p_categoria text, p_unidad text default null)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare salida jsonb;
begin
    perform 1 from campoterra_private.accesos where auth_user_id=auth.uid() and tipo='encargado' and activo for share;
    if not found then raise sqlstate 'PT403' using message='Acceso exclusivo del encargado activo'; end if;
    if p_nombre is null or length(trim(p_nombre)) not between 1 and 100
       or p_codigo is null or length(trim(p_codigo)) not between 1 and 50
       or p_categoria is null or length(trim(p_categoria)) not between 1 and 50 then
        raise sqlstate 'PT422' using message='Nombre, código y categoría son obligatorios; revisa su longitud';
    end if;
    insert into public.piezas(nombre,codigo,categoria,stock,icon)
    values(trim(p_nombre),trim(p_codigo),trim(p_categoria),0,'cog-outline')
    returning to_jsonb(piezas.*) into salida;
    perform public.configurar_unidad_refaccion((salida->>'id_pieza')::integer,p_unidad);
    return salida || jsonb_build_object('unidad_medida',p_unidad);
exception when unique_violation then
    raise sqlstate 'PT409' using message='Ya existe una refacción con ese código. Revisa el inventario antes de volver a guardarla.';
end;
$$;
revoke all on function public.crear_refaccion(text,text,text,text) from public,anon,authenticated;
grant execute on function public.crear_refaccion(text,text,text,text) to authenticated;

drop function public.configurar_minimo_refaccion(integer,integer);
create function public.configurar_minimo_refaccion(p_pieza integer, p_minimo numeric)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare salida jsonb; pieza public.piezas%rowtype;
begin
    perform 1 from campoterra_private.accesos
    where auth_user_id=auth.uid() and tipo='encargado' and activo for share;
    if not found then raise sqlstate 'PT403' using message='Acceso exclusivo del encargado activo'; end if;
    select * into pieza from public.piezas where id_pieza=p_pieza for update;
    if p_minimo is not null then perform campoterra_private.validar_cantidad(p_minimo,pieza.unidad_medida,true); end if;
    update public.piezas set stock_minimo=p_minimo where id_pieza=p_pieza
    returning to_jsonb(piezas.*) into salida;
    if not found then raise sqlstate 'PT404' using message='La refacción no existe'; end if;
    return salida;
end;
$$;
revoke all on function public.configurar_minimo_refaccion(integer,numeric) from public,anon,authenticated;
grant execute on function public.configurar_minimo_refaccion(integer,numeric) to authenticated;

drop function public.registrar_entrada(uuid,integer,integer,text);
create function public.registrar_entrada(p_clave uuid,p_pieza integer,p_cantidad numeric,p_motivo text,p_unidad text default null)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare anterior campoterra_private.entradas_idempotencia%rowtype; datos jsonb; salida jsonb; pieza public.piezas%rowtype;
begin
    perform 1 from campoterra_private.accesos where auth_user_id=auth.uid() and tipo='encargado' and activo for share;
    if not found then raise sqlstate 'PT403' using message='Acceso exclusivo del encargado activo'; end if;
    if p_clave is null or p_pieza is null or p_cantidad is null or p_cantidad<=0
       or p_motivo is null or length(trim(p_motivo)) not between 1 and 255 then
        raise sqlstate 'PT422' using message='Pieza, cantidad positiva y motivo son obligatorios';
    end if;
    datos := jsonb_build_object('pieza',p_pieza,'cantidad',p_cantidad,'motivo',trim(p_motivo));
    if p_unidad is not null then datos := datos || jsonb_build_object('unidad',p_unidad); end if;
    perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_clave::text, 1));
    select * into anterior from campoterra_private.entradas_idempotencia where clave=p_clave;
    if found then
        if anterior.encargado<>auth.uid() or anterior.payload<>datos then raise sqlstate 'PT409' using message='Clave utilizada para otra entrada'; end if;
        return anterior.respuesta;
    end if;
    select * into pieza from public.piezas where id_pieza=p_pieza for update;
    if not found then raise sqlstate 'PT404' using message='Pieza no encontrada'; end if;
    if pieza.unidad_medida is distinct from p_unidad then raise sqlstate 'PT409' using message='La unidad cambió. Actualiza el inventario antes de registrar la entrada'; end if;
    perform campoterra_private.validar_cantidad(p_cantidad,pieza.unidad_medida);
    perform campoterra_private.validar_cantidad(pieza.stock+p_cantidad,pieza.unidad_medida,true);
    update public.piezas set stock=stock+p_cantidad where id_pieza=p_pieza returning to_jsonb(piezas.*) into salida;
    if salida is null then raise sqlstate 'PT404' using message='Pieza no encontrada'; end if;
    insert into public.movimientos_piezas(id_pieza,tipo,cantidad,motivo,unidad_medida) values(p_pieza,'Entrada',p_cantidad,trim(p_motivo),pieza.unidad_medida);
    insert into campoterra_private.entradas_idempotencia values(p_clave,auth.uid(),datos,salida);
    return salida;
exception when numeric_value_out_of_range then raise sqlstate 'PT422' using message='Cantidad fuera de rango';
end;
$$;

revoke all on function public.registrar_entrada(uuid,integer,numeric,text,text) from public,anon,authenticated;
grant execute on function public.registrar_entrada(uuid,integer,numeric,text,text) to authenticated;

create or replace function public.registrar_reporte(p_clave uuid, p_reporte jsonb)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
    dispositivo uuid := auth.uid();
    anterior campoterra_private.reportes_idempotencia%rowtype;
    folio integer;
    tecnico integer;
    turno integer;
    area integer;
    equipo integer;
    fecha timestamptz;
    item jsonb;
    consumo record;
    pieza public.piezas%rowtype;
    detalles text := '';
begin
    -- La identidad viene del token, nunca del cuerpo enviado por la tablet.
    perform 1 from campoterra_private.accesos
      where auth_user_id = dispositivo and tipo = 'dispositivo' and activo
      for share;
    if not found then
        raise sqlstate 'PT403' using message = 'Dispositivo no autorizado o desactivado';
    end if;
    if p_clave is null or p_reporte is null or jsonb_typeof(p_reporte) <> 'object' then
        raise sqlstate 'PT422' using message = 'Clave y reporte son obligatorios';
    end if;

    -- Serializa la misma clave entre sesiones; se libera al finalizar la transacción.
    perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_clave::text, 0));
    select * into anterior from campoterra_private.reportes_idempotencia
      where idempotency_key = p_clave;
    if found then
        if anterior.dispositivo_id <> dispositivo or anterior.payload <> p_reporte then
            raise sqlstate 'PT409' using message = 'La clave ya se utilizó para otro reporte';
        end if;
        return jsonb_build_object('status','success','folio_bitacora',anterior.response_folio,
            'message','¡Reporte guardado con éxito!','idempotent_replay',true);
    end if;

    if not (p_reporte ?& array['tecnico_id','turno_id','area_id','tipo_trabajo','descripcion','fecha_registro','piezas'])
       or jsonb_typeof(p_reporte->'descripcion') is distinct from 'string'
       or length(trim(p_reporte->>'descripcion')) not between 1 and 10000
       or coalesce(p_reporte->>'tipo_trabajo','') not in ('Preventivo','Correctivo')
       or jsonb_typeof(p_reporte->'piezas') is distinct from 'array' then
        raise sqlstate 'PT422' using message = 'Datos del reporte incompletos o inválidos';
    end if;
    if jsonb_array_length(p_reporte->'piezas') > 100 then
        raise sqlstate 'PT422' using message = 'Demasiadas piezas en el reporte';
    end if;
    begin
        if coalesce(p_reporte->>'tecnico_id','') !~ '^[1-9][0-9]*$'
           or coalesce(p_reporte->>'turno_id','') !~ '^[1-9][0-9]*$'
           or coalesce(p_reporte->>'area_id','') !~ '^[1-9][0-9]*$'
           or (p_reporte->>'equipo_id' is not null and p_reporte->>'equipo_id' !~ '^[1-9][0-9]*$')
           or coalesce(p_reporte->>'fecha_registro','') !~ '(Z|[+-][0-9]{2}:[0-9]{2})$' then
            raise sqlstate 'PT422' using message = 'Identificadores o fecha inválidos';
        end if;
        tecnico := (p_reporte->>'tecnico_id')::integer;
        turno := (p_reporte->>'turno_id')::integer;
        area := (p_reporte->>'area_id')::integer;
        equipo := (p_reporte->>'equipo_id')::integer;
        fecha := (p_reporte->>'fecha_registro')::timestamptz;
    exception when data_exception then
        raise sqlstate 'PT422' using message = 'Identificadores o fecha inválidos';
    end;
    perform 1 from public.tecnicos where id_tecnico = tecnico and estado = 'Activo' for share;
    if not found then raise sqlstate 'PT422' using message = 'Técnico no activo'; end if;
    perform 1 from public.turnos where id_turno = turno for share;
    if not found then raise sqlstate 'PT422' using message = 'Turno inexistente'; end if;
    perform 1 from public.areas_mantenimiento where id_area = area and activa for share;
    if not found then raise sqlstate 'PT422' using message = 'Área no activa'; end if;
    if equipo is not null then
        perform 1 from public.equipos where id_equipo = equipo for share;
        if not found then raise sqlstate 'PT422' using message = 'Equipo inexistente'; end if;
    end if;

    for item in select value from jsonb_array_elements(p_reporte->'piezas') loop
        if jsonb_typeof(item) <> 'object'
           or coalesce(item->>'partId','') !~ '^[1-9][0-9]*$'
           or coalesce(item->>'qty','') !~ '^[0-9]+(\.[0-9]{1,3})?$' or (item->>'qty')::numeric<=0 then
            raise sqlstate 'PT422' using message = 'Pieza y cantidad positiva de hasta tres decimales son obligatorias';
        end if;
        if (item->>'partId')::numeric > 2147483647 or (item->>'qty')::numeric > 2147483647 then
            raise sqlstate 'PT422' using message = 'Cantidad o identificador fuera de rango';
        end if;
    end loop;

    insert into public.bitacoras(id_equipo,id_area,id_tecnico,id_turno,
        tipo_mantenimiento,descripcion,fecha_registro,dispositivo_id)
    values (equipo,area,tecnico,turno,p_reporte->>'tipo_trabajo',
        p_reporte->>'descripcion',fecha,dispositivo)
    returning id_bitacora into folio;

    -- Agrupa repeticiones y bloquea siempre por ID para evitar descuentos perdidos.
    for consumo in
        select (value->>'partId')::integer as id, sum((value->>'qty')::numeric) as cantidad
        from jsonb_array_elements(p_reporte->'piezas') group by 1 order by 1
    loop
        select * into pieza from public.piezas where id_pieza = consumo.id for update;
        if not found then raise sqlstate 'PT422' using message = 'Pieza inexistente'; end if;
        perform campoterra_private.validar_cantidad(consumo.cantidad,pieza.unidad_medida);
        for item in select value from jsonb_array_elements(p_reporte->'piezas')
          where (value->>'partId')::integer=consumo.id loop
          perform campoterra_private.validar_cantidad((item->>'qty')::numeric,pieza.unidad_medida);
        end loop;
        if exists(select 1 from jsonb_array_elements(p_reporte->'piezas') v
          where (v->>'partId')::integer=consumo.id and (v->>'unidad') is distinct from pieza.unidad_medida) then
          raise sqlstate 'PT409' using message='Unidad de refacción desactualizada. Actualiza la app y revisa el reporte antes de reenviarlo'; end if;
        if pieza.stock < consumo.cantidad then
            raise sqlstate 'PT409' using message = 'Stock insuficiente para ' || pieza.nombre;
        end if;
        update public.piezas set stock = stock - consumo.cantidad where id_pieza = consumo.id;
        insert into public.movimientos_piezas(id_pieza,id_bitacora,tipo,cantidad,motivo,unidad_medida)
        values (consumo.id,folio,'Salida',consumo.cantidad,'Reporte de mantenimiento #' || folio,pieza.unidad_medida);
        detalles := detalles || case when detalles = '' then '' else ', ' end
                    || pieza.nombre || ' (Cant: ' || consumo.cantidad || ' ' || coalesce(pieza.unidad_medida,'unidad sin definir') || ')';
    end loop;
    update public.bitacoras set detalles_repuestos = nullif(detalles,'') where id_bitacora = folio;
    insert into public.notificaciones(tipo,titulo,mensaje,enlace,referencia_id)
    values ('nuevo_reporte','Nuevo reporte registrado','Reporte de mantenimiento #' || folio,
            'bitacoras.html',folio);
    insert into campoterra_private.reportes_idempotencia
        (idempotency_key,dispositivo_id,payload,response_folio)
    values (p_clave,dispositivo,p_reporte,folio);
    return jsonb_build_object('status','success','folio_bitacora',folio,
        'message','¡Reporte guardado con éxito!','idempotent_replay',false);
end;
$$;

revoke all on function public.registrar_reporte(uuid,jsonb) from public, anon, authenticated;
grant execute on function public.registrar_reporte(uuid,jsonb) to authenticated;
-- No se conceden INSERT/UPDATE/DELETE sobre tablas a los clientes.

notify pgrst,'reload schema';
commit;
