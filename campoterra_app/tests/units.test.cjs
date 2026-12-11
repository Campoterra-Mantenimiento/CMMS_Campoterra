const {test}=require('node:test');const assert=require('node:assert/strict');const fs=require('node:fs');const vm=require('node:vm');const path=require('node:path');
const context={};vm.createContext(context);vm.runInContext(fs.readFileSync(path.join(__dirname,'../src/utils/units.js'),'utf8').replace(/export /g,'')+'\nglobalThis.parse=parseQuantity;',context);
test('captura móvil: fracciones, existencias y unidad conocida',()=>{
 assert.equal(context.parse('0,5','litro',1),0.5);assert.equal(context.parse('250','mililitro',1000),250);
 for(const args of [[0.5,'pieza',5],[0.25,'litro',0.1],['0.0001','litro',5],[1,null,5],[1,'otra',5]])assert.throws(()=>context.parse(...args));
});
