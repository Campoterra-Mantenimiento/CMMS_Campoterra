export function unitLabel(unit) {
  return { pieza:'pza', litro:'L', mililitro:'ml', kilogramo:'kg', gramo:'g', metro:'m', centimetro:'cm', metro_cuadrado:'m²', metro_cubico:'m³', par:'par', juego:'juego', rollo:'rollo', envase:'envase' }[unit] || '(unidad sin definir)';
}
export function parseQuantity(raw, unit, stock = 2147483647) {
  const value = String(raw).trim().replace(',', '.');
  if (!/^\d+(\.\d{1,3})?$/.test(value)) throw new Error('Escribe una cantidad con hasta tres decimales.');
  const qty = Number(value);
  const fractional = ['litro','mililitro','kilogramo','gramo','metro','centimetro','metro_cuadrado','metro_cubico'].includes(unit);
  if (!unit || unitLabel(unit) === '(unidad sin definir)') throw new Error('El encargado debe definir la unidad.');
  if (qty <= 0 || qty > 2147483647 || !Number.isFinite(Number(stock)) || qty > Number(stock)) throw new Error('La cantidad debe ser mayor que cero y no superar las existencias.');
  if (!fractional && !Number.isInteger(qty)) throw new Error('Esta unidad solo admite cantidades enteras.');
  return qty;
}
