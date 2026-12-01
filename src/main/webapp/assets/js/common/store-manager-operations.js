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

(() => {
    const page = document.querySelector('.store-operations');
    if (!page) return;
    const number = new Intl.NumberFormat('ko-KR');
    const colors = ['#146c91', '#7755bd'];
    const channelLabels = ['픽업', '오프라인 시연'];

    function lineChart(block, values) {
        const canvas = block.querySelector('canvas');
        const caption = block.querySelector('.ops-chart-tip');
        const ctx = canvas.getContext('2d');
        if (!ctx || !values.length) return;
        const series = block.dataset.demo === 'true' ? 2 : 1;
        let selected = -1;
        let points = [];
        canvas.hidden = false;
        canvas.tabIndex = 0;

        function draw() {
            const width = canvas.clientWidth;
            const height = canvas.clientHeight;
            if (width < 60 || height < 40) return;
            const dpr = window.devicePixelRatio || 1;
            canvas.width = Math.round(width * dpr);
            canvas.height = Math.round(height * dpr);
            ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
            const left = Math.min(63, width * .23), right = width - 18;
            const top = 16, bottom = height - 28;
            const max = Math.max(1, ...values.map(item => Math.max(item.first, series === 2 ? item.second : 0)));
            const y = value => bottom - (bottom - top) * value / max;
            points = values.map((_, i) => values.length === 1 ? (left + right) / 2 : left + (right - left) * i / (values.length - 1));
            ctx.font = '11px sans-serif';
            for (let i = 0; i <= 4; i++) {
                const value = max * i / 4;
                const axis = y(value);
                ctx.strokeStyle = '#e4e9f0';
                ctx.beginPath(); ctx.moveTo(left, axis); ctx.lineTo(right, axis); ctx.stroke();
                ctx.textAlign = 'right'; ctx.fillStyle = '#475569';
                ctx.fillText(number.format(Math.round(value)), left - 7, axis + 4);
            }
            if (selected >= 0) {
                ctx.strokeStyle = '#9aa8ba';
                ctx.beginPath(); ctx.moveTo(points[selected], top); ctx.lineTo(points[selected], bottom); ctx.stroke();
            }
            for (let s = 0; s < series; s++) {
                const key = s === 0 ? 'first' : 'second';
                ctx.strokeStyle = colors[s]; ctx.fillStyle = colors[s]; ctx.lineWidth = 2.5;
                ctx.beginPath();
                values.forEach((item, i) => i === 0 ? ctx.moveTo(points[i], y(item[key])) : ctx.lineTo(points[i], y(item[key])));
                ctx.stroke();
                values.forEach((item, i) => {
                    if (values.length > 16 && i !== selected) return;
                    ctx.beginPath(); ctx.arc(points[i], y(item[key]), i === selected ? 4 : 2.5, 0, Math.PI * 2); ctx.fill();
                });
            }
            ctx.textAlign = 'center'; ctx.fillStyle = '#475569';
            const step = Math.max(1, Math.ceil(values.length / Math.max(2, Math.floor(width / 95))));
            values.forEach((item, i) => { if (i % step === 0) ctx.fillText(item.label, points[i], height - 8); });
            caption.textContent = selected < 0 ? '날짜에 마우스를 올리거나 방향키로 이동해 수치를 확인하세요.'
                : values[selected].label + ' · ' + channelLabels[0] + ' ' + number.format(values[selected].first) + '원'
                    + (series === 2 ? ' · ' + channelLabels[1] + ' ' + number.format(values[selected].second) + '원' : '');
        }

        canvas.addEventListener('pointermove', event => {
            const x = event.clientX - canvas.getBoundingClientRect().left;
            selected = points.reduce((best, point, index) => Math.abs(point - x) < Math.abs(points[best] - x) ? index : best, 0);
            draw();
        });
        canvas.addEventListener('pointerleave', () => { if (document.activeElement !== canvas) { selected = -1; draw(); } });
        canvas.addEventListener('keydown', event => {
            if (!['ArrowLeft', 'ArrowRight'].includes(event.key)) return;
            event.preventDefault();
            selected = Math.max(0, Math.min(values.length - 1, selected + (event.key === 'ArrowLeft' ? -1 : 1)));
            draw();
        });
        new ResizeObserver(draw).observe(canvas);
        draw();
    }

    for (const block of page.querySelectorAll('[data-store-line]')) {
        lineChart(block, [...block.querySelectorAll('[data-point]')].map(row => ({
            label: row.dataset.point, first: Number(row.dataset.first), second: Number(row.dataset.second)
        })));
    }

    page.addEventListener('click', async event => {
        const bulk = event.target.closest('[data-hours-bulk]');
        if (bulk) {
            const form = bulk.form;
            const rows = [...form.querySelectorAll('[data-weekday]')].filter(row =>
                bulk.dataset.hoursBulk === 'all' || row.querySelector('[data-day-selected]').checked);
            for (const row of rows) {
                row.querySelector('[data-day-state]').value = form.querySelector('[data-bulk-state]').value;
                row.querySelector('[data-day-open]').value = form.querySelector('[data-bulk-open]').value;
                row.querySelector('[data-day-close]').value = form.querySelector('[data-bulk-close]').value;
            }
            form.querySelector('[data-hours-message]').textContent = rows.length
                ? rows.length + '개 요일에 입력했습니다. 운영 정보 저장을 눌러 반영하세요.'
                : '적용할 요일을 선택하세요.';
        }
        const donut = event.target.closest('[data-stock-donut]');
        if (donut && event.target === donut) {
            const size = donut.getBoundingClientRect();
            const angle = (Math.atan2(event.clientX - size.left - size.width / 2,
                -(event.clientY - size.top - size.height / 2)) * 180 / Math.PI + 360) % 360 / 3.6;
            const type = angle < Number(donut.dataset.normal) ? 'normal' : angle < Number(donut.dataset.low) ? 'low' : 'out';
            const link = donut.parentElement.querySelector('.ops-legend [data-color="' + type + '"]');
            if (link) location.assign(link.href);
        }
        const opener = event.target.closest('[data-ops-open]');
        const dialog = opener && document.getElementById(opener.dataset.opsOpen);
        const chart = dialog && dialog.querySelector('[data-product-trend]');
        if (!chart || chart.dataset.loaded) return;
        chart.dataset.loaded = 'pending';
        const caption = chart.querySelector('.ops-chart-tip');
        caption.textContent = '판매 추이를 조회하는 중입니다.';
        try {
            const response = await fetch(chart.dataset.productTrend, { credentials: 'same-origin' });
            if (!response.ok) throw new Error();
            const rows = await response.json();
            chart.dataset.loaded = 'true';
            if (!rows.length) { caption.textContent = '기간 내 판매 기록이 없습니다.'; return; }
            lineChart(chart, rows.map(row => ({ label: row.label, first: row.total, second: row.secondary })));
        } catch {
            delete chart.dataset.loaded;
            caption.textContent = '판매 추이를 불러오지 못했습니다. 창을 다시 열어 주세요.';
        }
    });
})();
