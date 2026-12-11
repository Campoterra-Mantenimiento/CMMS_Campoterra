const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {PGlite}=require(process.env.PGLITE_MODULE || '@electric-sql/pglite');
test('unidades: migración conserva cantidades, decimales exactos, permisos, reintentos e historial',async()=>{
 const db=new PGlite();
 const boss='00000000-0000-0000-0000-000000000001', device='00000000-0000-0000-0000-000000000002';
 const key=n=>`10000000-0000-0000-0000-${String(n).padStart(12,'0')}`;
 try {
  await db.exec(`create role anon; create role authenticated; create schema auth; create table auth.users(id uuid primary key);
  create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
  create function auth.jwt() returns jsonb language sql stable as $$select '{}'::jsonb$$;
  grant usage on schema auth to authenticated; insert into auth.users values('${boss}'),('${device}');`);
  const folder=path.join(__dirname,'../migrations');
  for(const f of fs.readdirSync(folder).filter(f=>f.endsWith('.sql') && f<'202612100016').sort()) await db.exec(fs.readFileSync(path.join(folder,f),'utf8'));
  await db.exec(`insert into campoterra_private.accesos(auth_user_id,tipo,nombre) values('${boss}','encargado','Jefe'),('${device}','dispositivo','App');
  insert into public.piezas(nombre,codigo,stock,stock_minimo) values('Anterior','OLD',5,2);
  insert into public.movimientos_piezas(id_pieza,tipo,cantidad,motivo) values(1,'Entrada',5,'Anterior');
  insert into public.tecnicos(nombre) values('Prueba'); insert into public.turnos(descripcion,hora_inicio,hora_fin) values('Día','06:00','14:00'); insert into public.areas_mantenimiento(nombre) values('Área');`);
  await db.exec(fs.readFileSync(path.join(folder,'202612100016_unidades_refacciones.sql'),'utf8'));
  async function rpc(user,sql,args=[],role='authenticated') {
   await db.exec(`begin; set local role ${role};`);
   try { await db.query("select set_config('request.jwt.claim.sub',$1,true)",[user]);const r=await db.query(sql,args);await db.exec('commit');return r.rows[0]?.r; }
   catch(e){await db.exec('rollback');throw e;}
  }
  const scalar=async sql=>(await db.query(sql)).rows[0].n;
  assert.equal(Number(await scalar('select stock as n from public.piezas where id_pieza=1')),5);
  assert.equal(await scalar('select unidad_medida as n from public.piezas where id_pieza=1'),null);
  await assert.rejects(rpc(device,"select public.configurar_unidad_refaccion(1,'litro') as r"),/encargado/);
  await assert.rejects(rpc(boss,"select public.configurar_unidad_refaccion(1,'litro') as r",[],'anon'),/permission denied/);
  await rpc(boss,"select public.configurar_unidad_refaccion(1,'litro') as r");
  assert.equal(await scalar('select unidad_medida as n from public.movimientos_piezas where id_pieza=1'),null);
  await assert.rejects(rpc(boss,"select public.configurar_unidad_refaccion(1,'mililitro') as r"),/ya está definida/);
  const piece=await rpc(boss,"select public.crear_refaccion('Pintura','PINT','General','litro') as r");
  const entry=(n,qty,unit='litro')=>rpc(boss,'select public.registrar_entrada($1,$2,$3,$4,$5) as r',[key(n),piece.id_pieza,qty,'Compra',unit]);
  await entry(1,2.5);await entry(1,2.5);
  assert.equal(Number(await scalar(`select stock as n from public.piezas where id_pieza=${piece.id_pieza}`)),2.5);
  await assert.rejects(entry(2,250,'mililitro'),/unidad cambió/);
  for(const q of [0,-1,0.0001,'NaN','Infinity',2147483648]) await assert.rejects(entry(2,q));
  await rpc(boss,'select public.configurar_minimo_refaccion($1,0.75) as r',[piece.id_pieza]);
  const payload={tecnico_id:1,turno_id:1,area_id:1,equipo_id:null,tipo_trabajo:'Preventivo',descripcion:'Pintura',fecha_registro:'2026-12-10T12:00:00Z',piezas:[{partId:piece.id_pieza,qty:0.25,unidad:'litro'}]};
  const send=(n,body=payload)=>rpc(device,'select public.registrar_reporte($1,$2) as r',[key(n),JSON.stringify(body)]);
  const first=await send(3);const replay=await send(3);assert.equal(first.folio_bitacora,replay.folio_bitacora);assert.equal(replay.idempotent_replay,true);
  assert.equal(Number(await scalar(`select stock as n from public.piezas where id_pieza=${piece.id_pieza}`)),2.25);
  assert.match(await scalar(`select detalles_repuestos as n from public.bitacoras where id_bitacora=${first.folio_bitacora}`),/0.250? litro/);
  await assert.rejects(send(4,{...payload,piezas:[{partId:piece.id_pieza,qty:0.25}]}),/desactualizada/);
  await assert.rejects(send(4,{...payload,piezas:[{partId:piece.id_pieza,qty:3,unidad:'litro'}]}),/Stock insuficiente/);
  assert.equal(Number(await scalar(`select stock as n from public.piezas where id_pieza=${piece.id_pieza}`)),2.25);
  const bolt=await rpc(boss,"select public.crear_refaccion('Tornillo','TOR','General','pieza') as r");
  await assert.rejects(rpc(boss,'select public.registrar_entrada($1,$2,0.5,$3,$4) as r',[key(5),bolt.id_pieza,'Compra','pieza']),/enteras/);
  await assert.rejects(send(8,{...payload,piezas:[{partId:bolt.id_pieza,qty:0.5,unidad:'pieza'},{partId:bolt.id_pieza,qty:0.5,unidad:'pieza'}]}),/enteras/);
  const paint=await rpc(boss,"select public.crear_refaccion('Pintura ml','PML','General','mililitro') as r");
  await rpc(boss,'select public.registrar_entrada($1,$2,1000,$3,$4) as r',[key(6),paint.id_pieza,'Compra','mililitro']);
  await send(7,{...payload,piezas:[{partId:paint.id_pieza,qty:250,unidad:'mililitro'}]});
  assert.equal(Number(await scalar(`select stock as n from public.piezas where id_pieza=${paint.id_pieza}`)),750);
 } finally {await db.close();}
});
