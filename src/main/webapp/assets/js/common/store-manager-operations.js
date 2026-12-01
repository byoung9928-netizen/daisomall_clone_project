(() => {
    const root = document.querySelector('.store-operations');
    if (!root) return;
    const openers = new WeakMap();

    root.addEventListener('click', event => {
        const opener = event.target.closest('[data-ops-open]');
        if (opener) {
            const dialog = document.getElementById(opener.dataset.opsOpen);
            if (dialog && root.contains(dialog) && !dialog.open) {
                openers.set(dialog, opener);
                dialog.showModal();
            }
        }
        if (event.target.closest('[data-ops-close]')) event.target.closest('dialog').close();
    });
    root.addEventListener('close', event => openers.get(event.target)?.focus({ preventScroll: true }), true);

    root.addEventListener('change', event => {
        const input = event.target;
        if (input.matches('input[type=date][name=start], input[type=date][name=end]')) {
            input.form.querySelector('[data-store-period]').value = 'custom';
        }
        if (input.matches('[data-pickup-checklist] input[type=checkbox]')) {
            const form = input.form;
            const button = form.querySelector('button[value=ready]');
            button.disabled = [...form.querySelectorAll('input[type=checkbox]')].some(check => !check.checked);
        }
    });
    root.addEventListener('submit', event => {
        const form = event.target;
        if (!form.matches('[data-pickup-checklist]')) return;
        if (form.dataset.saving) {
            event.preventDefault();
            return;
        }
        form.dataset.saving = 'true';
        form.setAttribute('aria-busy', 'true');
    });
    window.addEventListener('pageshow', event => {
        if (!event.persisted) return;
        root.querySelectorAll('[data-pickup-checklist][data-saving]').forEach(form => {
            delete form.dataset.saving;
            form.removeAttribute('aria-busy');
        });
    });
})();
