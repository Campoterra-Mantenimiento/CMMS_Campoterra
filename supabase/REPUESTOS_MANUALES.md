# Repuestos fuera de inventario

Aplicar una vez `migrations/202612090015_repuestos_manuales.sql` desde SQL Editor
como postgres y después publicar el panel actualizado.

En Historial de Bitácoras, abrir Ver y pulsar Editar repuestos. Se pueden agregar
hasta 30 filas con nombre, cantidad positiva (hasta tres decimales) y unidad.
Guardar una lista vacía elimina los repuestos manuales de esa bitácora.

Solo el encargado activo puede guardar. La RPC conserva los consumos originales,
las existencias y el texto original de repuestos del técnico. Los agregados se
guardan en `bitacoras.repuestos_manuales`; el adaptador web los incorpora a la
consulta y a PDF/Excel con la etiqueta «Fuera de inventario».

La revisión impide sobrescribir cambios de otra sesión. Ante un conflicto,
cerrar el detalle y actualizar la página antes de volver a editar. Un reintento
con el mismo contenido no duplica el historial. Las modificaciones quedan en
`campoterra_private.historial_repuestos_manuales`, con autor, fecha y valores
anteriores/nuevos; esa tabla no está expuesta al cliente.

No requiere otro APK: la pantalla móvil no muestra estos agregados administrativos.
Las bitácoras con historial de edición tienen una nueva referencia que impide
su eliminación directa; los scripts antiguos de borrado de pruebas no eliminan
automáticamente ese historial.

