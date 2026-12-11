# Unidades de medida y cantidades decimales

Implementación para el despliegue institucional con Supabase. No instala cambios en la nube ni genera un APK por sí sola. El backend Python antiguo no incorpora esta migración.

## Funcionamiento

- Cada refacción tiene una unidad fija: pieza, litro, mililitro, kilogramo, gramo, metro, centímetro, metro cuadrado, metro cúbico, par, juego, rollo o envase.
- Las unidades de medida permiten hasta tres decimales. Las piezas, pares, juegos, rollos y envases se cuentan como enteros.
- La unidad se elige en **Inventario > Nueva refacción**. Para registros existentes aparece **Definir unidad**, con confirmación del significado de la existencia y del mínimo actuales.
- La migración deja las unidades anteriores sin definir y conserva sus cantidades. No deduce que un envase de aceite sea un litro y no convierte los movimientos históricos.
- Una unidad definida no se cambia a otra. Para controlar otra presentación o medida se crea otro código de material. Esto evita reinterpretar existencias, mínimos o reportes pendientes.
- El reabastecimiento, los mínimos, los movimientos y el Excel de faltantes incluyen la unidad.
- En la app, **Agregar** o tocar la cantidad abre un campo numérico. La selección conserva la unidad en el borrador, la cola local y el envío. El detalle local muestra la unidad capturada.
- Los nuevos reportes del servidor conservan la cantidad y unidad en su descripción de refacciones, utilizada por el detalle web y las exportaciones.
- Los repuestos manuales fuera del inventario mantienen su funcionamiento independiente y no descuentan existencias.

## Ejemplos

| Unidad del material | Cantidad a registrar | Significado |
|---|---:|---|
| Litro | 0.5 | Medio litro |
| Litro | 0.25 | 250 mililitros |
| Mililitro | 250 | 250 mililitros |
| Kilogramo | 0.5 | Medio kilogramo |
| Gramo | 250 | 250 gramos |

No existe conversión automática al consumir. Si la pintura está en litros, escribir 250 significaría 250 litros, no 250 ml. El formulario muestra la unidad y valida contra las existencias.

## Activación, en este orden

1. Revisar y sincronizar los reportes pendientes de los dispositivos antes de definir unidades. No borrar datos de la app para actualizarla.
2. Respaldar la base de datos. Ejecutar una sola vez `migrations/202612100016_unidades_refacciones.sql` en el SQL Editor de Supabase, después de las migraciones anteriores, incluida la 015. El archivo usa una transacción.
3. Publicar el panel institucional actualizado: `inventario.html`, `cloud.js`, `inventory-levels.js` y el nuevo `units.js`. La referencia del inventario tiene versión para evitar usar el código anterior en caché.
4. Generar e instalar el APK actualizado. Desde `campoterra_app`: `npx eas-cli build --platform android --profile preview`. El perfil existente genera un APK. La compilación no se ejecutó como parte de esta modificación.
5. Confirmar en el panel la unidad de los materiales existentes, conservando el significado real de sus cantidades. Abrir de nuevo el formulario móvil con conexión para actualizar sus catálogos.
6. Probar con un material de ensayo: entrada de 1 L, consumo de 0.25 L, existencia final 0.75 L. Revisar la bitácora en web, su exportación y el movimiento de inventario.

Una app anterior o un catálogo desactualizado no envían la unidad. Cuando el material ya tiene unidad, el servidor rechaza un nuevo consumo sin esa unidad para evitar descuentos ambiguos. Un reenvío de un reporte ya confirmado conserva su respuesta y no vuelve a descontar.

## Comprobaciones locales

- Pruebas JavaScript del panel y la app, incluida preservación de cantidad decimal y unidad en el envío.
- Prueba SQL con todas las migraciones: conservación de datos anteriores, permisos, unidad inmutable, mínimo decimal, entradas decimales, reenvío sin duplicados, unidad incorrecta, existencias insuficientes, límite de precisión, piezas indivisibles y consumo de 250 ml.
- Sintaxis JSX revisada. La comprobación de formularios utiliza un navegador local y respuestas simuladas.
- Estas pruebas no sustituyen ejecutar el nuevo APK en un dispositivo ni verificar la API de la base alojada después de instalar el SQL.

Los scripts de regresión SQL antiguos prueban sus migraciones originales. `tests/unidades.test.cjs` prueba el esquema actualizado completo.
