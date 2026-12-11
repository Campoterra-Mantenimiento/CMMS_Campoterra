/* Una unidad fija por material. No se convierten cantidades automáticamente. */
(function (root) {
    const labels = { pieza: 'Piezas (pza)', litro: 'Litros (L)', mililitro: 'Mililitros (ml)', kilogramo: 'Kilogramos (kg)', gramo: 'Gramos (g)', metro: 'Metros (m)', centimetro: 'Centímetros (cm)', metro_cuadrado: 'Metros cuadrados (m²)', metro_cubico: 'Metros cúbicos (m³)', par: 'Pares', juego: 'Juegos', rollo: 'Rollos', envase: 'Envases' };
    const symbols = { pieza:'pza', litro:'L', mililitro:'ml', kilogramo:'kg', gramo:'g', metro:'m', centimetro:'cm', metro_cuadrado:'m²', metro_cubico:'m³', par:'par', juego:'juego', rollo:'rollo', envase:'envase' };
    const fractional = unit => ['litro','mililitro','kilogramo','gramo','metro','centimetro','metro_cuadrado','metro_cubico'].includes(unit);
    const parse = (raw, unit, zero = false) => {
        const value = String(raw).trim().replace(',', '.');
        if (!/^\d+(\.\d{1,3})?$/.test(value)) throw new Error('Usa una cantidad numérica con hasta tres decimales.');
        const n = Number(value);
        if (n > 2147483647 || n < 0 || (!zero && n === 0) || (!fractional(unit) && !Number.isInteger(n))) throw new Error('Cantidad inválida para esta unidad de medida.');
        return n;
    };
    const api = { labels, fractional, parse, symbol: unit => symbols[unit] || 'Sin definir', format: (qty,unit) => `${Number(qty).toLocaleString('es-MX',{maximumFractionDigits:3})} ${symbols[unit] || '(unidad sin definir)'}` };
    if (typeof module !== 'undefined') module.exports = api;
    else root.InventoryUnits = api;
})(typeof window === 'undefined' ? globalThis : window);
