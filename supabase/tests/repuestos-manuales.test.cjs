const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {PGlite} = require(process.env.PGLITE_MODULE || '@electric-sql/pglite');
test('repuestos manuales: permisos, validación, conflictos, auditoría e inventario intacto', async () => {
  const db = new PGlite();
  const boss='00000000-0000-0000-0000-000000000001';
  const device='00000000-0000-0000-0000-000000000002';
  try {
    await db.exec(`create role anon; create role authenticated;
      create schema auth; create table auth.users(id uuid primary key);
      create function auth.uid() returns uuid language sql stable as
      $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
      grant usage on schema auth to authenticated;
      insert into auth.users values ('${boss}'),('${device}');`);
    for (const name of ['202610060001_pilot_base.sql','202612090015_repuestos_manuales.sql'])
      await db.exec(fs.readFileSync(path.join(__dirname,'../migrations',name),'utf8'));
    await db.exec(`insert into campoterra_private.accesos(auth_user_id,tipo,nombre) values
      ('${boss}','encargado','Encargado'),('${device}','dispositivo','Tablet');
      insert into public.tecnicos(nombre) values ('Técnico');
      insert into public.turnos(descripcion,hora_inicio,hora_fin) values ('Día','06:00','14:00');
      insert into public.areas_mantenimiento(nombre) values ('Área');
      insert into public.piezas(nombre,codigo,stock) values ('Banda','B',7);
      insert into public.bitacoras(id_area,id_tecnico,id_turno,tipo_mantenimiento,descripcion,fecha_registro,dispositivo_id,detalles_repuestos)
      values(1,1,1,'Preventivo','Prueba',now(),'${device}','Banda (Cant: 1)');`);
    async function save(user,rev,parts,role='authenticated') {
      await db.exec(`begin; set local role ${role}`);
      try {
        await db.query("select set_config('request.jwt.claim.sub',$1,true)",[user]);
        const r=await db.query('select public.guardar_repuestos_manuales(1,$1,$2::jsonb) as r',[rev,JSON.stringify(parts)]);
        await db.exec('commit');return r.rows[0].r;
      } catch(e) {await db.exec('rollback');throw e;}
    }
    const parts=[{nombre:'Banda comprada',cantidad:2.5,unidad:'metros'}];
    await assert.rejects(save(device,0,parts),/exclusivo/);
    await assert.rejects(save(boss,0,parts,'anon'),/permission denied/);
    await assert.rejects(save(boss,0,[{nombre:' ',cantidad:1,unidad:'pza'}]),/válidos/);
    await assert.rejects(save(boss,0,[{nombre:'X',cantidad:-1,unidad:'pza'}]),/Cantidad/);
    await assert.rejects(save(boss,0,[{nombre:'X',cantidad:0.0001,unidad:'pza'}]),/Cantidad/);
    await assert.rejects(save(boss,0,Array(31).fill(parts[0])),/Máximo/);
    assert.equal((await save(boss,0,parts)).revision_repuestos,1);
    assert.equal((await save(boss,0,parts)).revision_repuestos,1);
    await assert.rejects(save(boss,0,[]),/Otro usuario/);
    assert.equal((await save(boss,1,[])).revision_repuestos,2);
    const history=await db.query('select * from campoterra_private.historial_repuestos_manuales order by id');
    assert.equal(history.rows.length,2);
    assert.equal(history.rows[0].encargado,boss);
    assert.deepEqual(history.rows[1].anteriores,parts);
    assert.equal((await db.query('select stock from public.piezas')).rows[0].stock,7);
    assert.equal((await db.query('select detalles_repuestos from public.bitacoras')).rows[0].detalles_repuestos,'Banda (Cant: 1)');
    await db.exec(`update campoterra_private.accesos set activo=false where auth_user_id='${boss}'`);
    await assert.rejects(save(boss,2,parts),/exclusivo/);
  } finally {await db.close();}
});

