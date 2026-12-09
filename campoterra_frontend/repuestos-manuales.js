/* Repuestos externos: nunca modifica las piezas ni las salidas del inventario. */
(() => {
    let active = null;
    let busy = false;
    const modal = document.getElementById('modalDetalles');
    const container = document.createElement('section');
    container.className = 'border-top pt-3 mt-3';
    container.innerHTML = `
        <h6>Repuestos fuera de inventario</h6>
        <p class="small text-muted">Registra las refacciones que no están en el catálogo. No cambian las existencias.</p>
        <button type="button" class="btn btn-outline-primary" id="editarManuales">Editar repuestos</button>
        <form id="formManuales" hidden>
            <div id="filasManuales"></div>
            <button type="button" id="agregarManual" class="btn btn-outline-secondary btn-sm my-2">Agregar repuesto</button>
            <p class="small">Para quitar un repuesto manual, pulsa Quitar y guarda los cambios.</p>
            <button type="submit" class="btn btn-primary">Guardar cambios</button>
            <button type="button" id="cancelarManuales" class="btn btn-secondary">Cancelar</button>
        </form>
        <p id="estadoManuales" class="mt-2" role="status" aria-live="polite"></p>`;
    modal.querySelector('.modal-body').append(container);
    const form = container.querySelector('form');
    const rows = container.querySelector('#filasManuales');
    const edit = container.querySelector('#editarManuales');
    const status = container.querySelector('#estadoManuales');
    const add = container.querySelector('#agregarManual');

    function addRow(part = {}) {
        if (rows.children.length >= 30) return;
        const row = document.createElement('div');
        row.className = 'row g-2 border rounded p-2 mb-2';
        row.innerHTML = `
            <label class="col-md-5">Nombre<input class="form-control" name="nombre" maxlength="120" required></label>
            <label class="col-md-2">Cantidad<input class="form-control" name="cantidad" type="number" min="0.001" max="1000000" step="0.001" required></label>
            <label class="col-md-3">Unidad<input class="form-control" name="unidad" placeholder="piezas, litros…" maxlength="30" required></label>
            <div class="col-md-2 d-flex align-items-end"><button type="button" class="btn btn-outline-danger">Quitar</button></div>`;
        row.querySelector('[name=nombre]').value = part.nombre || '';
        row.querySelector('[name=cantidad]').value = part.cantidad ?? 1;
        row.querySelector('[name=unidad]').value = part.unidad || 'piezas';
        row.querySelector('button').onclick = () => { row.remove(); add.disabled = false; };
        rows.append(row);
        add.disabled = rows.children.length >= 30;
    }
    function finish() { form.hidden = true; edit.hidden = false; }
    edit.onclick = () => {
        rows.replaceChildren();
        add.disabled = false;
        (active.repuestos_manuales || []).forEach(addRow);
        if (!rows.children.length) addRow();
        form.hidden = false; edit.hidden = true; status.textContent = '';
    };
    add.onclick = () => addRow();
    container.querySelector('#cancelarManuales').onclick = finish;
    modal.addEventListener('hide.bs.modal', event => { if (busy) event.preventDefault(); });
    form.onsubmit = async event => {
        event.preventDefault();
        if (busy || !active || !form.reportValidity()) return;
        const parts = Array.from(rows.children, row => ({
            nombre: row.querySelector('[name=nombre]').value.trim(),
            cantidad: Number(row.querySelector('[name=cantidad]').value),
            unidad: row.querySelector('[name=unidad]').value.trim()
        }));
        if (parts.some(p => !p.nombre || !p.unidad)) {
            status.textContent = 'Escribe el nombre y la unidad de cada repuesto.'; return;
        }
        busy = true;
        form.querySelectorAll('input,button').forEach(el => { el.disabled = true; });
        status.textContent = 'Guardando…';
        try {
            const response = await window.CampoterraCloud.request(`/api/bitacoras/${active.id_bitacora}/repuestos-manuales`, {
                method: 'PUT', body: JSON.stringify({revision: active.revision_repuestos, repuestos: parts})
            });
            const result = await response.json();
            if (!response.ok) throw new Error(result.detail || 'No fue posible guardar.');
            Object.assign(active, result);
            active.detalles_repuestos = [active.repuestos_inventario,
                ...result.repuestos_manuales.map(p => `${p.nombre} (Cant: ${p.cantidad} ${p.unidad}) [Fuera de inventario]`)
            ].filter(Boolean).join('; ');
            document.getElementById('detalleRepuestos').textContent = active.detalles_repuestos || 'Ninguno.';
            finish(); status.textContent = 'Repuestos guardados. El inventario no cambió.';
        } catch (error) {
            status.textContent = error.message;
        } finally {
            busy = false;
            form.querySelectorAll('input,button').forEach(el => { el.disabled = false; });
            add.disabled = rows.children.length >= 30;
        }
    };
    window.CampoterraRepuestosManuales = {
        open(report) {
            active = report; finish(); status.textContent = '';
            container.hidden = !window.CampoterraCloud?.enabled;
            edit.disabled = !Number.isInteger(report.revision_repuestos);
            if (!container.hidden && edit.disabled) status.textContent = 'Falta habilitar los repuestos manuales en la base de datos.';
        }
    };
})();
