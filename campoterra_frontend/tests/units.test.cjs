const {test}=require('node:test');const assert=require('node:assert/strict');const u=require('../units');
test('cantidades: acepta fracciones y coma decimal, rechaza exceso de precisión y piezas fraccionadas',()=>{
 assert.equal(u.parse('0,5','litro'),0.5);assert.equal(u.parse('250','mililitro'),250);assert.equal(u.parse('0.001','kilogramo'),0.001);
 for(const q of ['0','-1','Infinity','1e2','0.0001','1,2,3','']) assert.throws(()=>u.parse(q,'litro'));
 assert.throws(()=>u.parse('0.5','pieza'));assert.throws(()=>u.parse('0.5',null));assert.equal(u.parse('0','litro',true),0);
 assert.match(u.format(0.5,'litro'),/0.5 L/);
});
