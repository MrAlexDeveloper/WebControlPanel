let refreshStatusInterval = null;
let refreshTelemetryInterval = null;
let refreshProtocolInterval = null;
let refreshBPOSInterval = null;

function message_close()
{
    ['message-container-center', 'message-container-right-top'].forEach(id => {
        const container = document.getElementById(id);
        if (container) container.innerHTML = '';
    });
}

function message_no_answer(err)
{
    const msg = "Нет ответа";
    message(msg + "\n" + (err?.message || err), 'error', 15000);
}

function message_action(text, type = 'info', timeout = 5000, style = '')
{
    message(text, type, 10000, style, 'center');
}

function message(text, type = 'info', timeout = 5000, style = '', position = 'right-top')
{
    const containerId = (position === 'center') ? 'message-container-center' : 'message-container-right-top';
    const container = document.getElementById(containerId);
    if (!container) return;

    container.innerHTML = '';

    const oldTimerId = container.getAttribute('data-message-timer');
    if (oldTimerId) {
        clearTimeout(parseInt(oldTimerId, 10));
    }

    const el = document.createElement('div');
    el.className = `custom-message ${type}`;

    const htmlText = text.replace(/\r?\n/g, '<br>');
    el.innerHTML = `
        <span class="custom-message-text">${htmlText}</span>
        <span class="custom-message-close" onclick="this.parentElement.remove();">&times;</span>`;

    if (style !== '') {
        el.style.cssText += "; " + style;
    }

    container.appendChild(el);

    setTimeout(() => {
        if (el.parentNode) el.classList.add('show');
    }, 10);

    const newTimerId = setTimeout(() => {
        if (el.parentNode) {
            el.classList.remove('show');
            el.addEventListener('transitionend', () => el.remove());
        }
    }, timeout);

    container.setAttribute('data-message-timer', newTimerId);
}

function check_500_status(status)
{
    if (!status) return 0;
    const arr = status.trim().split(/\s+/);
    const code = arr[0];
    if (code === 'ERR_500') {
        const mess = arr.slice(1).join(' ') || code;
        message("Системная ошибка\n\n[" + mess + "]", 'error');
        console.error(mess);
        return 0;
    }
    return code;
}

function settings_updated(result)
{
    const code = check_500_status(result);
    if (code === 0) {
        return 0;
    }

    if (code === 'SUCCESS') {
        message("Настройки обновлены", "info");
        return 1;
    }

    const trimmed = result.trim();

    if (trimmed.startsWith('{')) {
        try {
            const parsed = JSON.parse(trimmed);
            if (parsed.status === 'OK') {
                message("Настройки обновлены", "info");
                return 1;
            }
            const errText = parsed.msg ? String(parsed.msg) : trimmed;
            message("Ошибка при сохранении настроек\n\n[" + errText + "]", 'error');
            return 0;
        } catch (e) {
            ;
        }
    }

    if (trimmed.startsWith('status=')) {
        const parsed = Object.fromEntries(
            trimmed.split(/\s+/).map(pair => {
                const [key, ...val] = pair.split('=');
                return [key, val.join('=')];
            })
        );

        if (parsed.status === 'OK') {
            message("Настройки обновлены", "info");
            return 1;
        }

        const errText = parsed.msg ? parsed.msg.replace(/_/g, ' ') : trimmed;
        message("Ошибка при сохранении настроек\n\n[" + errText + "]", 'error');
        return 0;
    }

    message("Ошибка при сохранении настроек\n\n[" + result + "]", 'error');
    return 0;
}


function switchView(viewName)
{
    document.querySelectorAll('.page-view').forEach(el => el.style.display = 'none');
    document.querySelectorAll('.sidebar a').forEach(el => el.classList.remove('active'));

    const viewEl = document.getElementById('view_' + viewName);
    if (viewEl) {
        viewEl.style.display = 'block';
    } else {
        console.warn("Ошибка: не найден блок страницы с ID: view_" + viewName);
    }

    const menuEl = document.getElementById('menu_' + viewName);
    if (menuEl) {
        menuEl.classList.add('active');
    } else {
        console.warn("Ошибка: не найден элемент меню с ID: menu_" + viewName);
    }

    clearInterval(refreshStatusInterval);
    clearInterval(refreshTelemetryInterval);
    clearInterval(refreshProtocolInterval);
    clearInterval(refreshBPOSInterval);

    if (typeof setBposEditMode === 'function' && isEditingBpos) {
        setBposEditMode(false);
    }

    if (viewName === 'status') {
        loadStatus();
        refreshStatusInterval = setInterval(loadStatus, 5000);
    } else if (viewName === 'atlascfg') {
        loadAtlasConfig();
    } else if (viewName === 'sara2cfg') {
        loadSara2Config();
    } else if (viewName === 'sara2setbpos') {
        Sara2LoadBPOS();
        refreshBPOSInterval = setInterval(Sara2LoadBPOS, 1000);
    } else if (viewName === 'siucfg') {
        loadSIUConfig();
    } else if (viewName === 'adccfg') {
        loadADCConfig();
    } else if (viewName === 'witscfg') {
        loadWitsConfig();
    } else if (viewName === 'network') {
        loadNetworkConfig();
    } else if (viewName === 'services') {
        loadSystemServices();
    } else if (viewName === 'misc') {
        loadMiscConfig();
    } else if (viewName === 'bbimode') {
        loadBBIMode();
    } else if (viewName === 'telemetry') {
        resetTelemetryView();
        loadTelemetry();
        refreshTelemetryInterval = setInterval(loadTelemetry, 1000);
    } else if (viewName === 'protocol') {
        loadProtocol();
        refreshProtocolInterval = setInterval(loadProtocol, 10000);
    } else if (viewName === 'updates') {
        loadVersions();
    } else if (viewName !== 'reboot') {
        console.info('505: unregistered view name: ' + viewName);
    }
}

function toggleMenuCollapse()
{
    const submenu = document.getElementById('syscfg_submenu');
    const arrow = document.getElementById('menu_arrow');

    if (submenu.style.display === 'none') {
        submenu.style.display = 'block';
        arrow.innerText = '▼';
    } else {
        submenu.style.display = 'none';
        arrow.innerText = '►';
    }
}

function triggerAction(actionUrl)
{
    if (actionUrl === 'api_action_reboot' && !confirm("Перезагрузить устройство?")) {
        return;
    }

    if (actionUrl) {
        const el = document.getElementById('lbl_status');
        el.style.backgroundColor = '#fff3cd';
        el.style.color = '#856404';
        el.style.borderColor = '#ffeeba';

        const labels = {
            api_action_restart: 'Перезапуск...',
            api_action_start:   'Запуск...',
            api_action_stop:    'Остановка...',
            api_action_reboot:  'Перезагрузка...'
        };
        el.innerText = labels[actionUrl] || 'WAIT';

        const el2 = document.getElementById('lbl_status2');
        if (el2) {
            el2.innerText = el.innerText;
        }
    }

    const err2 = document.getElementById('lbl_error2');
    if (err2) err2.style.display = 'none';

    if (actionUrl !== 'api_action_reboot') {
        message_action("Действие выполняется...", "info", 3000);
    }

    fetch('?' + actionUrl)
        .then(response => response.text())
        .then(result => {
            const ok = check_500_status(result);
            if (!ok) return;
            if (ok === 'REBOOTING') {
                const waiting_sec = 30;
                const waiting_ms = waiting_sec * 1000;
                //const style = "background: #fff3cd; color: #856404; border: 1px solid #ffeeba;";
                const style = "border: 20px solid #000000;";
                message("Система уходит в перезагрузку\n\nСтраница обновится автоматически\nчерез " +
                    waiting_sec + " секунд", 'reboot', waiting_ms, style, 'center'); 
                setTimeout(() => window.location.reload(), waiting_ms);
            } else {
                loadStatus();
            }
        })
        .catch(err => message_no_answer(err));
}

function loadStatus()
{
    fetch('?api_get_status')
        .then(response => {
            if (!response.ok) {
                throw new Error("Системная ошибка\n\nServer error: " + response.status);
            }
            return response.json();
        })
        .then(data => {
            message_close();
            document.getElementById('lbl_time'     ).innerHTML = data.time;
            document.getElementById('lbl_sysuptime').innerText = data.sysuptime;
            document.getElementById('lbl_serial'   ).innerText = data.serial;
            document.getElementById('lbl_ip'       ).innerText = data.ipadr;
            document.getElementById('lbl_system'   ).innerHTML = data.system + '<br>' + data.osname;
            document.getElementById('lbl_fmwver'   ).innerHTML = data.fmwver;
            document.getElementById('lbl_tasks'    ).innerHTML = data.tasks || "Нет активных процессов";
            document.getElementById('lbl_systemip' ).innerText = 'IP: ' + data.ipadr;

            const allver = [data.app1ver, data.app2ver, data.app3ver].filter(Boolean).join("<br>");
            document.getElementById('lbl_app').innerHTML = allver;

            const btnStartRestart = document.getElementById('btn_start_restart');
            const el = document.getElementById('lbl_status');
            el.innerText = (data.status || 'STOP').trim()
            if (data.status === 'RUN') {
                el.style.backgroundColor = '#e2f0d9';
                el.style.color = '#155724';
                el.style.borderColor = '#c3e6cb';
                btnStartRestart.innerText = 'Перезапустить';
                btnStartRestart.setAttribute('onclick', "triggerAction('api_action_restart')");
                btnStartRestart.style.backgroundColor = '#17a2b8';
                btnStartRestart.style.borderColor = '#117a8b';
            } else {
                el.style.backgroundColor = '#f8d7da';
                el.style.color = '#721c24';
                el.style.borderColor = '#f5c6cb';
                btnStartRestart.innerText = 'Запустить';
                btnStartRestart.setAttribute('onclick', "triggerAction('api_action_start')");
                btnStartRestart.style.backgroundColor = '#007bff';
                btnStartRestart.style.borderColor = '#0069d9';
            }

            const status = data.status ? ' ' + data.status.trim() : '';
            document.title = document.title.replace(/^\[(\d+)[^\]]*\]/, `[$1${status}]`);

            const el2 = document.getElementById('lbl_status2');
            if (el2) {
                el2.innerText = el.innerText;
                el2.style.backgroundColor = el.style.backgroundColor;
                el2.style.color = el.style.color;
                el2.style.borderColor = el.style.borderColor;
            }

            let send_error = false;
            for (let i = 1; i <= 3; i++) {
                const raw = data['sendstatus' + i] ? data['sendstatus' + i].replace(/[\r\n]+/g, '') : '';
                if (!raw) continue;

                const arr = raw.split(';');
                const ip_addr = (arr[0] || '').trim();
                if (!ip_addr) continue;

                const port1 = arr[1] ? arr[1].trim() : '0';
                if (port1 && port1 != 0 && arr[2]?.trim()) {
                    send_error = true;
                    break;
                }
                const port2 = arr[3] ? arr[3].trim() : '0';
                if (port2 && port2 != 0 && arr[4]?.trim()) {
                    send_error = true;
                    break;
                }
            }
            document.getElementById('lbl_error2').style.display = send_error ? 'block' : 'none';
        })
        .catch(err => message_no_answer(err));
}

function loadVersions()
{
    const app = document.getElementById('version_app');
    const wcp = document.getElementById('version_wcp');
    const fmw = document.getElementById('version_fmw');
    if (!app || !wcp || !fmw) return;

    app.classList.add('version-loading');
    wcp.classList.add('version-loading');
    fmw.classList.add('version-loading');

    fetch("?api_get_versions")
        .then(response => {
            if (!response.ok) {
                throw new Error("Системная ошибка\n\n" + response.status);
            }
            return response.json();
        })
        .then(data => {
            message_close();
            app.innerHTML = data.app_ver || "-";
            wcp.innerHTML = data.wcp_ver || "-";
            fmw.innerHTML = data.fmw_ver || "-";
        })
        .catch(err => {
            console.error("Не удалось определить версии: ", err);
            const errMsg = "<span style='color: red;'>[ошибка: " + err + "]</span>";
            app.innerHTML = errMsg;
            wcp.innerHTML = errMsg;
            fmw.innerHTML = errMsg;
        })
        .finally(() => {
            app.classList.remove('version-loading');
            wcp.classList.remove('version-loading');
            fmw.classList.remove('version-loading');
        });
}

function loadNetworkConfig()
{
    fetch('?api_get_network')
        .then(response => {
            if (!response.ok) {
                throw new Error("Системная ошибка\n\n" + response.status);
            }
            return response.json();
        })
        .then(data => {
            message_close();
            const MAC_PREFIX = "00:0a:35:";
            const mac = (data.mac || "").toLowerCase().trim();
            if (mac.startsWith(MAC_PREFIX)) {
                document.getElementById('input_net_mac').value = mac.slice(MAC_PREFIX.length);
            } else {
                message("Некорректный MAC-адрес устройства\nРазрешены только устройства Xilinx (префикс 00:0a:35)\n", 'error', 10000);
                document.getElementById('input_net_mac').value = "";
            }

            document.getElementById('input_net_ip').value = data.ip || "";
            document.getElementById('input_net_mask').value = data.msk || "";
            document.getElementById('input_net_gateway').value = data.gw || "";
        })
        .catch(err => message_no_answer(err));
}

function saveNetworkConfig(event)
{
    event.preventDefault();

    const mac_field = document.getElementById('input_net_mac').value.trim();
    if (mac_field.length < 8) {
        message("MAC-адрес не заполнен полностью", 'error', 5000);
        return;
    }
    document.getElementById('input_net_mac_full').value = "00:0a:35:" + mac_field;

    submitConfigForm(event, 'configFormNetwork', '?api_save_network', 'btn_network_cancel');
}

function loadSystemServices()
{
    fetch('?api_get_services')
        .then(response => {
            if (!response.ok) {
                throw new Error("Системная ошибка\n\nServer error: " + response.status);
            }
            return response.json();
        })
        .then(data => {
            message_close();
            document.getElementById('input_ssh').value  = data.ssh  || '—';
            document.getElementById('input_ftp').value  = data.ftp  || '—';
            document.getElementById('input_http').value = data.http || '—';
        })
        .catch(err => message_no_answer(err));
}

function saveSystemServices(event)
{
    submitConfigForm(event, 'configFormSysServices', '?api_save_services', 'btn_services_cancel');
}

function loadMiscConfig()
{
    fetch('?api_get_misc_config')
        .then(response => {
            if (!response.ok) {
                throw new Error("Системная ошибка\n\nServer error: " + response.status);
            }
            return response.json();
        })
        .then(data => {
            message_close();
            document.getElementById('input_serno').value = data.serno || '—';
            document.getElementById('input_lang').value  = data.lang  || '—';
        })
        .catch(err => message_no_answer(err));
}

function saveMiscConfig(event)
{
    submitConfigForm(event, 'configFormSerialNo', '?api_save_misc_config', 'btn_misc_cancel');
}

function getMetricsParts(rawVal, opts, isDiff = false)
{
    const adcScale = parseFloat(opts.adcScale) || 0;
    const slope    = parseFloat(opts.slope)    || 0;
    const offset   = parseFloat(opts.offset)   || 0;
    const zeroVolt = parseFloat(opts.zeroVolt) || 0;
    const unit     = opts.unit || 'Pa';

    const intVal = Math.round(rawVal);
    const hexStr = (intVal < 0 ? '-' : '') + Math.abs(intVal).toString(16).toUpperCase().padStart(6, '0');
    const volts  = rawVal * adcScale;
    const voltStr = volts.toFixed(6) + ' V';

    const phys = isDiff ? (volts * slope) : ((volts - zeroVolt) * slope + offset);
    const physStr = `${phys.toFixed(0)} ${unit}`;

    return { hexStr, voltStr, physStr };
}

function formatAlignedPair(maxParts, minParts)
{
    const hexW  = Math.max(maxParts.hexStr.length,  minParts.hexStr.length);
    const voltW = Math.max(maxParts.voltStr.length, minParts.voltStr.length);
    const physW = Math.max(maxParts.physStr.length, minParts.physStr.length);

    const maxText = `${maxParts.hexStr.padStart(hexW, ' ')} | ${maxParts.voltStr.padStart(voltW, ' ')} | ${maxParts.physStr.padStart(physW, ' ')}`;
    const minText = `${minParts.hexStr.padStart(hexW, ' ')} | ${minParts.voltStr.padStart(voltW, ' ')} | ${minParts.physStr.padStart(physW, ' ')}`;

    return { maxText, minText };
}

function onChartScaleChange(selectEl)
{
    localStorage.setItem(CHART_SCALE_STORAGE_KEY, selectEl.value);

    Object.keys(lastChartData).forEach(canvasId => {
        const canvas = document.getElementById(canvasId);
        if (canvas && canvas.style.display !== 'none') {
            const item = lastChartData[canvasId];
            drawChart(canvasId, item.data, item.title, item.color, item.opts);
        }
    });
}

function applySingleChartVisibility(canvasId, isVisible)
{
    const canvas = document.getElementById(canvasId);
    if (!canvas) return;

    canvas.style.display = isVisible ? 'block' : 'none';

    if (isVisible && lastChartData[canvasId]) {
        const item = lastChartData[canvasId];
        drawChart(canvasId, item.data, item.title, item.color, item.opts);
    }
}

function onSingleChartToggle(checkbox)
{
    const targetId = checkbox.getAttribute('data-target');
    if (!targetId) return;

    localStorage.setItem('vis_' + targetId, checkbox.checked ? '1' : '0');
    applySingleChartVisibility(targetId, checkbox.checked);
}

function drawChart(canvasId, data, title = '', color = '#007bff', opts = {})
{
    const canvas = document.getElementById(canvasId);
    if (!canvas || !Array.isArray(data) || data.length === 0) return;

    lastChartData[canvasId] = { data, title, color, opts };

    const adcScale = parseFloat(opts.adcScale) || 0;

    const rect = canvas.getBoundingClientRect();
    const dpr = window.devicePixelRatio || 1;
    const w = Math.round(rect.width);
    const h = Math.round(rect.height);
    if (w === 0 || h === 0) return;

    if (canvas.width !== w * dpr || canvas.height !== h * dpr) {
        canvas.width = w * dpr;
        canvas.height = h * dpr;
    }

    const ctx = canvas.getContext('2d');
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);

    const padLeft   = 74;
    const padRight  = 12;
    const padTop    = 40;
    const padBottom = 24;

    const plotW = w - padLeft - padRight;
    const plotH = h - padTop - padBottom;
    if (plotW <= 0 || plotH <= 0) return;

    ctx.clearRect(0, 0, w, h);

    const dataMin = Math.min(...data);
    const dataMax = Math.max(...data);
    const peakToPeak = dataMax - dataMin;

    const ADC_POS_FS = 8388607;  // +Vref ((1 << 23) - 1)
    const ADC_NEG_FS = -8388608; // -Vref

    const sel = document.getElementById('sel_chart_scale');
    const scaleMode = sel ? sel.value : (localStorage.getItem(CHART_SCALE_STORAGE_KEY) || 'auto');

    let min, max;
    if (scaleMode === 'bipolar') {
        min = ADC_NEG_FS;
        max = ADC_POS_FS;
    } else if (scaleMode === 'unipolar') {
        min = Math.min(0, dataMin);
        max = ADC_POS_FS;
    } else {
        min = dataMin;
        max = dataMax;
        if (max === min) {
            max += 1;
            min -= 1;
        } else {
            const margin = (max - min) * 0.06;
            max += margin;
            min -= margin;
        }
    }

    const stepX = plotW / (data.length - 1);
    const scaleY = plotH / (max - min);

    // 1. Горизонтальная сетка и ось Y
    const yTicks = 4;
    ctx.font = '10px monospace';
    ctx.textAlign = 'right';
    ctx.textBaseline = 'middle';

    for (let i = 0; i <= yTicks; i++) {
        const frac = i / yTicks;
        const y = padTop + plotH * (1 - frac);
        const rawVal = min + (max - min) * frac;
        const voltVal = rawVal * adcScale;

        ctx.strokeStyle = (i === 0) ? '#999' : '#eee';
        ctx.lineWidth = 1;
        ctx.beginPath();
        ctx.moveTo(padLeft, y);
        ctx.lineTo(w - padRight, y);
        ctx.stroke();

        ctx.fillStyle = '#555';
        ctx.fillText(voltVal.toFixed(6) + 'V', padLeft - 6, y);
    }

    // 2. Вертикальная сетка и ось X
    const xTicks = 5;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'top';

    for (let i = 0; i <= xTicks; i++) {
        const idx = Math.round((data.length - 1) * (i / xTicks));
        const x = padLeft + idx * stepX;

        ctx.strokeStyle = (i === 0) ? '#999' : '#eee';
        ctx.lineWidth = 1;
        ctx.beginPath();
        ctx.moveTo(x, padTop);
        ctx.lineTo(x, padTop + plotH);
        ctx.stroke();

        ctx.fillStyle = '#555';
        ctx.fillText(String(idx), x, padTop + plotH + 5);
    }

    // Нулевая пунктирная линия
    if (min < 0 && max > 0) {
        const zeroY = padTop + plotH - (0 - min) * scaleY;
        ctx.strokeStyle = '#bbb';
        ctx.setLineDash([4, 3]);
        ctx.beginPath();
        ctx.moveTo(padLeft, zeroY);
        ctx.lineTo(w - padRight, zeroY);
        ctx.stroke();
        ctx.setLineDash([]);
    }

    // 3. Линия сигнала
    ctx.save();
    ctx.beginPath();
    ctx.rect(padLeft, padTop, plotW, plotH);
    ctx.clip();

    ctx.strokeStyle = color;
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    for (let i = 0; i < data.length; i++) {
        const x = padLeft + i * stepX;
        const y = padTop + plotH - (data[i] - min) * scaleY;
        if (i === 0) ctx.moveTo(x, y);
        else ctx.lineTo(x, y);
    }
    ctx.stroke();
    ctx.restore();

    // 4. Компактная шапка
    ctx.textBaseline = 'alphabetic';
    ctx.textAlign = 'left';
    ctx.fillStyle = '#333';
    ctx.font = 'bold 13px sans-serif';
    ctx.fillText(title, padLeft, 16);

    const ppParts  = getMetricsParts(peakToPeak, opts, true);
    const maxParts = getMetricsParts(dataMax, opts, false);
    const minParts = getMetricsParts(dataMin, opts, false);

    const ppText = `${ppParts.hexStr} | ${ppParts.voltStr} | ${ppParts.physStr}`;
    const { maxText, minText } = formatAlignedPair(maxParts, minParts);

    ctx.fillStyle = '#444';
    ctx.font = '11px monospace';

    ctx.textAlign = 'right';
    ctx.fillText(`Max: [${maxText}]`, w - padRight, 16);

    ctx.textAlign = 'left';
    ctx.fillText(`P-P: [${ppText}]`, padLeft, 32);

    ctx.textAlign = 'right';
    ctx.fillText(`Min: [${minText}]`, w - padRight, 32);
    ctx.textAlign = 'left';
}

const lastChartData = {};
const CHART_SCALE_STORAGE_KEY = 'telemetry_chart_scale';

function initTelemetryControls() {
    const sel = document.getElementById('sel_chart_scale');
    if (sel) {
        sel.value = localStorage.getItem(CHART_SCALE_STORAGE_KEY) || 'auto';
    }

    document.querySelectorAll('.chk-chart-toggle').forEach(chk => {
        const targetId = chk.dataset.target;
        if (!targetId) return;

        const saved = localStorage.getItem('vis_' + targetId);
        const isVisible = (saved !== '0');
        chk.checked = isVisible;
        applySingleChartVisibility(targetId, isVisible);
    });
}

function resetTelemetryView() {
    const textIds = [
        'fld_appuptime',
        'fld_ps1_1', 'fld_ps1_2', 'fld_ps1_3',
        'fld_ps2_1', 'fld_ps2_2', 'fld_ps2_3',
        'fld_ps3_1', 'fld_ps3_2', 'fld_ps3_3',
        'fld_bpos',  'fld_enc1',  'fld_enc2'
    ];
    textIds.forEach(id => {
        const el = document.getElementById(id);
        if (el) el.innerHTML = '&nbsp;';
    });

    [1, 2, 3].forEach(i => {
        const canvasId = `telemetry_chart${i}`;
        delete lastChartData[canvasId];

        const canvas = document.getElementById(canvasId);
        if (canvas) {
            const ctx = canvas.getContext('2d');
            ctx.clearRect(0, 0, canvas.width, canvas.height);
        }
    });
}

function setTelemetryRowVisible(rowId, isVisible) {
    const row = document.getElementById(rowId);
    if (row) {
        row.style.display = isVisible ? 'contents' : 'none';
    }
}

function telemetry(data) {
    if (!data || typeof data !== 'object') {
        console.warn('[telemetry] Invalid or empty data:', data);
        message('[telemetry] Invalid or empty data\n', "error");
        return;
    }

    const block = document.getElementById('view_telemetry');
    if (!block || block.style.display === 'none') return;

    const setLabel = (id, text) => {
        const el = document.getElementById(id);
        if (el && text) el.textContent = String(text).replace(/_/g, ' ').trim();
    };

    const setVal = (id, html) => {
        const el = document.getElementById(id);
        if (el) el.innerHTML = html;
    };

    const channels = [
        { key: 'ps1',  row: 'row_ps1',  chk: 'ps1_checkbox',  chart: 'telemetry_chart1' },
        { key: 'ps2',  row: 'row_ps2',  chk: 'ps2_checkbox',  chart: 'telemetry_chart2' },
        { key: 'hkld', row: 'row_hkld', chk: 'hkld_checkbox', chart: 'telemetry_chart3' }
    ];

    const hasAny = channels.some(ch => Array.isArray(data[ch.key]));
    if (hasAny) {
        channels.forEach(ch => {
            const active = Array.isArray(data[ch.key]);
            setTelemetryRowVisible(ch.row, active);
            setTelemetryRowVisible(ch.chk, active);

            const chartEl = document.getElementById(ch.chart);
            if (chartEl) {
                const userVisible = localStorage.getItem('vis_' + ch.chart) !== '0';
                chartEl.style.display = (active && userVisible) ? 'block' : 'none';
            }
        });
    }
    setTelemetryRowVisible('row_bpos', data.bpos !== undefined);


    setLabel('fld_appuptime_label', data.appuptime_label);
    setVal('fld_appuptime', data.appuptime || '-');

    setLabel(`fld_ps1_label`, data.ps1_name);
    setVal(`fld_ps1_1`,    data.ps1_avg ?? '-');
    setVal(`fld_ps1_2`, `${data.ps1_avg_v ?? '-'} ${data.ps1_avg_v_u ?? ''}`.trim());
    setVal(`fld_ps1_3`, `${data.ps1_phys_avg ?? ''} ${data.ps1_phys_avg_u ?? ''}`.trim());

    setLabel(`fld_ps2_label`, data.ps2_name);
    setVal(`fld_ps2_1`,    data.ps2_avg ?? '-');
    setVal(`fld_ps2_2`, `${data.ps2_avg_v ?? '-'} ${data.ps2_avg_v_u ?? ''}`.trim());
    setVal(`fld_ps2_3`, `${data.ps2_phys_avg ?? ''} ${data.ps2_phys_avg_u ?? ''}`.trim());

    setLabel(`fld_hkld_label`, data.hkld_name);
    setVal(`fld_hkld_1`,    data.hkld_avg ?? '-');
    setVal(`fld_hkld_2`, `${data.hkld_avg_v ?? '-'} ${data.hkld_avg_v_u ?? ''}`.trim());
    setVal(`fld_hkld_3`, `${data.hkld_phys_avg ?? ''} ${data.hkld_phys_avg_u ?? ''}`.trim());

    setLabel('fld_bpos_label', data.bpos_name ?? '\u00A0');
    setVal('fld_bpos', `${data.bpos ?? ''} ${data.bpos_u ?? ''}`.trim());

    setLabel('fld_enc1_label', data.enc1_name);
    setVal('fld_enc1', data.enc1 ?? '-');

    setLabel('fld_enc2_label', data.enc2_name);
    setVal('fld_enc2', data.enc2 ?? '-');

    const adcScale = parseFloat(data.adc_scale) || 0;
    const chartColors = { 1: '#007bff', 2: '#007bff', 3: '#28a745' };
    const defaultUnits = { 1: 'Pa', 2: 'Pa', 3: 'N' };

    if (Array.isArray(data.ps1)) {
        const title = data['ps1_chart_name'] ?? 'Chart №1';
        drawChart(`telemetry_chart1`, data.ps1, title.replace(/_/g,' '), chartColors[1], {
            adcScale,
            slope: data['ps1_slope'],
            offset: data['ps1_offset'],
            zeroVolt: data['ps1_zero_volt'],
            unit: data['ps1_phys_avg_u'] ?? ''
        });
    }

    if (Array.isArray(data.ps2)) {
        const title = data['ps2_chart_name'] ?? 'Chart №2';
        drawChart(`telemetry_chart2`, data.ps2, title.replace(/_/g,' '), chartColors[2], {
            adcScale,
            slope: data['ps2_slope'],
            offset: data['ps2_offset'],
            zeroVolt: data['ps2_zero_volt'],
            unit: data['ps2_phys_avg_u'] ?? ''
        });
    }

    if (Array.isArray(data.hkld)) {
        const title = data['hkld_chart_name'] ?? 'Chart №2';
        drawChart(`telemetry_chart3`, data.hkld, title.replace(/_/g,' '), chartColors[3], {
            adcScale,
            slope: data['hkld_slope'],
            offset: data['hkld_offset'],
            zeroVolt: data['hkld_zero_volt'],
            unit: data['hkld_phys_avg_u'] ?? ''
        });
    }
}

function loadTelemetry() {
    fetch('?api_get_telemetry')
        .then(async response => {
            if (!response.ok) {
                throw new Error("Системная ошибка\n\nServer error: " + response.status);
            }
            const text = await response.text();
            if (!text || text.trim() === '') {
                return null;
            }
            return JSON.parse(text);
        })
        .then(data => {
            if (!data || typeof data !== 'object') {
                resetTelemetryView();
                return;
            }
            message_close();
            telemetry(data);
        })
        .catch(err => {
            resetTelemetryView();
            message_no_answer(err);
        });
}

window.addEventListener('resize', () => {
    const view = document.getElementById('view_telemetry');
    if (!view || view.style.display === 'none') return;

    Object.keys(lastChartData).forEach(canvasId => {
        const canvas = document.getElementById(canvasId);
        if (canvas && canvas.style.display !== 'none') {
            const item = lastChartData[canvasId];
            drawChart(canvasId, item.data, item.title, item.color, item.opts);
        }
    });
});


function loadProtocol()
{
    fetch('?api_get_protocol')
        .then(response => {
            if (!response.ok) {
                throw new Error("Системная ошибка\n\n" + response.status);
            }
            return response.json();
        })
        .then(data => {
            message_close();
            document.getElementById('log_file_lines').innerText = data.lines;
            document.getElementById('log_file_content').innerText = data.content;
        })
        .catch(err => message_no_answer(err));
}

function parseKeyValueConfig(data, form, keyMap = null)
{
    data.split('\n').forEach(line => {
        const clean = line.trim();
        if (clean.startsWith('#') || !clean.includes('=')) return;

        const kv = clean.split('=');
        let key = kv[0].trim();
        const val = kv[1].split('#')[0].trim();

        if (keyMap) {
            if (!(key in keyMap)) {
                console.warn("Unknown key: ", key);
                return;
            }
            key = keyMap[key];
        }
        const input = form ? form.elements[key] : document.getElementById('input_' + key);
        if (input) input.value = val;
    });
}

function loadAtlasConfig()
{
    fetch('?api_get_atlas_config')
        .then(response => response.text())
        .then(data => {
            message_close();
            const form = document.getElementById('configFormAtlas');
            if (!form) return;

            const fields = ['host1','port11','port12','host2','port21','port22',
                            'host3','port31','port32','proto_ver',
                            'press1_chnum', 'press2_chnum', 'hkld_chnum'];
            fields.forEach(f => {
                if (form.elements[f]) form.elements[f].value = '';
            });
            parseKeyValueConfig(data, form);
        })
        .catch(err => message_no_answer(err));
}

function saveAtlasConfig(event)
{
    submitConfigForm(event, 'configFormAtlas', '?api_save_atlas_config', null, (result, form) => {
        setTimeout(() => {
            loadAtlasConfig();
        }, 100);
    });

}

function loadSara2Config()
{
    fetch('?api_get_sara2_config')
        .then(response => response.text())
        .then(data => {
            message_close();
            const form = document.getElementById('configFormSara2');
            if (!form) return;

            const fields = ['ServerPort', 'BroadcastPort'];
            fields.forEach(f => {
                if (form.elements[f]) form.elements[f].value = '';
            });
            parseKeyValueConfig(data, form);
        })
        .catch(err => message_no_answer(err));
}

function saveSara2Config(event)
{
    submitConfigForm(event, 'configFormSara2', '?api_save_sara2_config');
}

let isEditingBpos = false;

// Переключение между режимом просмотра (readonly) и редактирования
function setBposEditMode(editing) {
    isEditingBpos = editing;

    const input = document.getElementById('input_block_height');
    const submitBtn = document.getElementById('btn_sara2_bpos_submit');
    const cancelBtn = document.getElementById('btn_sara2_bpos_cancel');

    if (!input || !submitBtn) return;

    if (editing) {
        input.readOnly = false;
        input.style.backgroundColor = '#ffffff';
        input.style.color = '#212529';
        input.style.cursor = 'text';
        input.focus();
        input.select();

        submitBtn.textContent = 'Установить';
        if (cancelBtn) cancelBtn.style.display = 'inline-block';
    } else {
        input.readOnly = true;
        input.style.backgroundColor = '#e9ecef';
        input.style.color = '#495057';
        input.style.cursor = 'not-allowed';

        submitBtn.textContent = 'Изменить';
        if (cancelBtn) cancelBtn.style.display = 'none';
    }
}

// Нажатие на "Отмена" или клавишу Escape
function Sara2CancelBPOS() {
    setBposEditMode(false);
    Sara2LoadBPOS(); // Сразу возвращаем актуальное значение с устройства
}

// Загрузка данных (вызывается при открытии страницы и по таймеру)
function Sara2LoadBPOS() {
    fetch('?api_sara2_get_bpos')
        .then(response => response.json())
        .then(data => {
            const form = document.getElementById('Sara2SetBPOS');
            if (!form) return;

            const fields = ['enc1', 'block_height', 'block_height_u'];
            fields.forEach(f => {
                // Если пользователь вводит высоту, не перезаписываем поле block_height таймером
                if (f === 'block_height' && isEditingBpos) {
                    return;
                }
                const input = form.elements[f];
                if (input && data[f] !== undefined) {
                    input.value = data[f];
                }
            });
        })
        .catch(err => message_no_answer(err));
}

function Sara2SetBPOS(event) {
    event.preventDefault();

    // 1. Если сейчас режим просмотра — открываем поле для ввода
    if (!isEditingBpos) {
        setBposEditMode(true);
        return;
    }

    // 2. Если режим редактирования — отправляем форму через submitConfigForm
    submitConfigForm(event, 'Sara2SetBPOS', '?api_sara2_set_bpos', 'btn_sara2_bpos_cancel', (result, form) => {
        const data = JSON.parse(result);
        const fields = ['enc1', 'block_height', 'block_height_u'];

        fields.forEach(f => {
            const input = form.elements[f];
            if (input && data[f] !== undefined) {
                input.value = data[f];
            }
        });

        setTimeout(() => {
            setBposEditMode(false);
            Sara2LoadBPOS();

            const view = document.getElementById('view_sara2setbpos');
            if (view && view.style.display !== 'none') {
                clearInterval(refreshBPOSInterval);
                refreshBPOSInterval = setInterval(Sara2LoadBPOS, 1000);
            }
        }, 0);
    });
}

function loadSIUConfig()
{
    fetch('?api_get_siu_config')
        .then(response => response.text())
        .then(data => {
            message_close();
            const form = document.getElementById('configFormSIU');
            if (!form) return;

            const fields = ['ads_cmd_port', 'ads_data_port',
                            'ss_cmd_port',  'ss_dats_port',
                            'dtr_cmd_port', 'dtr_data_port',
                            'systemunits', 'decimal', 'channels'];
            fields.forEach(f => {
                if (form.elements[f]) form.elements[f].value = '';
            });
            parseKeyValueConfig(data, form);
        })
        .catch(err => message_no_answer(err));
}

function saveSIUConfig(event)
{
    submitConfigForm(event, 'configFormSIU', '?api_save_siu_config');
}

function loadADCConfig()
{
    fetch('?api_get_adc_config')
        .then(response => response.text())
        .then(data => {
            message_close();
            const form = document.getElementById('configFormADC');
            if (!form) return;

            ['ref', 'scale'].forEach(f => {
                if (form.elements[f]) form.elements[f].value = '';
            });
            parseKeyValueConfig(data, form);
        })
        .catch(err => message_no_answer(err));
}

function saveADCConfig(event)
{
    submitConfigForm(event, 'configFormADC', '?api_save_adc_config', null, (result, form) => {
        const scale = result.trim().split(/\s+/)[1];
        if (scale && form.elements['scale']) {
            form.elements['scale'].value = scale;
        }
    });
}

function loadWitsConfig()
{
    fetch('?api_get_wits_config')
        .then(response => response.text())
        .then(data => {
            message_close();
            const form = document.getElementById('configFormWits');
            if (!form) return;

            const fields = ['port', 'wellid', 'recid', 'ps1_code', 'ps2_code',
                            'hkld_code', 'enc1_code', 'enc2_code'];
            fields.forEach(f => {
                if (form.elements[f]) form.elements[f].value = '';
            });

            const keyMap = {
                'port'     : 'port',
                'rec01'    : 'wellid',
                'rec03'    : 'recid',
                'pressure1': 'ps1_code',
                'pressure2': 'ps2_code',
                'hookload' : 'hkld_code',
                'encoder1' : 'enc1_code',
                'encoder2' : 'enc2_code'
            };

            parseKeyValueConfig(data, form, keyMap);
        })
        .catch(err => message_no_answer(err));
}

function saveWitsConfig(event)
{
    submitConfigForm(event, 'configFormWits', '?api_save_wits_config');
}

// Общий помощник для отправки форм настроек
function submitConfigForm(event, formId, endpoint, cancelBtnId = null, onSuccessCallback = null)
{
    event.preventDefault();

    const form = document.getElementById(formId);
    if (!form) return;

    const submitBtn = form.querySelector('button[type="submit"]');
    const cancelBtn = cancelBtnId ? document.getElementById(cancelBtnId) : null;

    let originalBtnHtml = "";
    if (submitBtn) {
        const currentWidth = submitBtn.getBoundingClientRect().width;
        submitBtn.style.width = currentWidth + 'px';
        originalBtnHtml = submitBtn.innerHTML;
        submitBtn.disabled = true;
        submitBtn.innerHTML = '<span class="spinner"></span>Сохранение...';
        submitBtn.style.opacity = "0.74";
    }
    if (cancelBtn) cancelBtn.disabled = true;

    const formData = new URLSearchParams(new FormData(form));

    fetch(endpoint, {

        method: 'POST',
        headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
        body: formData.toString()
    })
    .then(response => response.text())
    .then(result => {
        const ok = settings_updated(result);
        if (ok && typeof onSuccessCallback === 'function') {
            onSuccessCallback(result, form);
        }
    })
    .catch(err => message_no_answer(err))
    .finally(() => {
        if (submitBtn) {
            submitBtn.disabled = false;
            submitBtn.innerHTML = originalBtnHtml || "Save";
            submitBtn.style.opacity = "1";
            submitBtn.style.width = '';
        }
        if (cancelBtn) cancelBtn.disabled = false;
    });
}

function syncTime(button)
{
    button.disabled = true;

    const now = new Date();
    const YYYY = now.getFullYear();
    const MM   = String(now.getMonth() + 1).padStart(2, '0');
    const DD   = String(now.getDate()).padStart(2, '0');
    const hh   = String(now.getHours()).padStart(2, '0');
    const mm   = String(now.getMinutes()).padStart(2, '0');
    const ss   = String(now.getSeconds()).padStart(2, '0');

    const hostTimeStr = `${YYYY}${MM}${DD}${hh}${mm}.${ss}`;

    fetch(`?set_time=${hostTimeStr}`)
        .then(response => response.text())
        .then(updatedTime => {
            if (updatedTime.includes("ERR")) {
                message("Ошибка установки времени на устройстве", "info");
            } else {
                document.getElementById('lbl_time').innerHTML = updatedTime.trim();
            }
        })
        .catch(err => message_no_answer(err))
        .finally(() => {
            button.disabled = false;
        });
}

function updateBrowserClock()
{
    const now = new Date();
    const dayNameRaw   = new Intl.DateTimeFormat('ru-RU', { weekday: 'long' }).format(now);
    const monthNameRaw = new Intl.DateTimeFormat('ru-RU', { month: 'short' }).format(now);
    const dayNum       = new Intl.DateTimeFormat('ru-RU', { day: 'numeric' }).format(now);
    const year         = new Intl.DateTimeFormat('ru-RU', { year: 'numeric' }).format(now);

    const hours   = String(now.getHours()).padStart(2, '0');
    const minutes = String(now.getMinutes()).padStart(2, '0');
    const seconds = String(now.getSeconds()).padStart(2, '0');

    const dayName   = (dayNameRaw.charAt(0).toUpperCase() + dayNameRaw.slice(1)).replace('.', '');
    const monthName = (monthNameRaw.charAt(0).toUpperCase() + monthNameRaw.slice(1)).replace('.', '');
    document.getElementById('lbl_date').innerHTML = `${dayName}, ${dayNum} ${monthName} ${year} &nbsp; ${hours}:${minutes}:${seconds}`;
}

function fileSelectionCancel(input, text)
{
    console.info(input.id + " - выбор файла отменен", text);
    if (!input) return;

    const button = input.parentNode.querySelector('.btn-updates');
    if (button) {
        button.innerHTML = text.trim();
        button.disabled = false;
    }
}

async function update_procedure(mode)
{
    const btn = document.getElementById('btn_' + mode);
    if (!btn) return;

    btn.disabled = true;
    const file_select = document.getElementById('input_file_' + mode);

    const currentWidth = btn.offsetWidth;
    btn.style.minWidth = currentWidth + 'px';
    const originalText = btn.innerText;

    try {
        btn.innerText = 'Проверка системы...';
        const statusResponse = await fetch('?api_app_status');
        const appStatus = await statusResponse.text();
        if (appStatus.trim() === "RUNNING") {
            message("Необходимо остановить систему перед обновлением прошивки", 'error');
            return;
        }
        btn.innerText = 'Select file...';
        if (file_select !== null) {
            file_select.click();
        }
    } catch (err) {
        const msg = "Ошибка в процедуре обновления";
        console.error(msg + ':', err);
        message(msg + "\n\n" + err, 'error');
    } finally {
        btn.disabled = false;
        btn.innerText = originalText;
    }
}

async function uploadFile(input)
{
    if (input.files.length === 0) return;
    const file = input.files[0];

    const btn = input.parentNode.querySelector('.btn-updates');
    if (!btn) return;

    const originalText = btn.innerText;
    const action = btn.id.replace('btn_', '');

    const allBtns = [
        document.getElementById('btn_update_app'),
        document.getElementById('btn_update_wcp'),
        document.getElementById('btn_update_firmware')
    ].filter(Boolean);

    const setButtonsDisabled = (state) => allBtns.forEach(b => b.disabled = state);

    setButtonsDisabled(true);
    btn.innerText = 'Подтверждение...';

    if (!confirm(`Файл: ${file.name}\nРазмер: ${(file.size / 1024 / 1024).toFixed(2)} МБ\n\nПродолжать?`)) {
        input.value = '';
        btn.innerText = originalText;
        setButtonsDisabled(false);
        return;
    }

    const reader = new FileReader();
    reader.onload = function(e) {
        try {
            btn.innerText = 'Расчет SHA-256...';
            const calculatedHash = sha256(e.target.result);
            console.info('calculatedHash: ', calculatedHash);

            btn.innerText = 'Загрузка...';
            btn.classList.add('btn-uploading');

            const formData = new FormData();
            formData.append('firmware', file);

            const api_url = `?action=${action.trim()}&fn=${encodeURIComponent(file.name)}&expected_hash=${calculatedHash}`;
            fetch(api_url, {
                method: 'POST',
                body: formData
            })
            .then(response => {
                if (!response.ok) {
                    throw new Error(`Ошибка: ${response.status}`);
                }
                return response.text();
            })
            .then(result => {
                message_close();
                const status = check_500_status(result);
                if (status === 0) return;

                console.info("Status: ", result);
                const code = result.split(/\s+/)[0];
                const note = "\n\nsee /var/log/" + action.trim() + ".log";

                const errorMessages = {
                    ERR_HASH_MISMATCH:        "Ошибка контрольной суммы",
                    ERR_BAD_EXPECTED_HASH:    "Неверный формат контрольной суммы",
                    ERR_EMPTY_CONTENT:        "Передан пустой блок данных",
                    ERR_CONTENT_TOO_MUCH_SIZE:"Слишком большой размер обновления",
                    ERR_UPDATE_CONTENT_WRONG: "Неверное содержимое обновления",
                    ERR_PARSE_MULTIPART:      "Передан некорректный блок данных",
                    ERR_FILE_NOT_SAVED:       "Ошибка сохранения принятых данных",
                    ERR_ARCH_FORMAT_WRONG:    "Неподдерживаемый тип сжатия",
                    ERR_ARCH_EXT_WRONG:       "Неверное расширение файла",
                    ERR_UNPACK_FAILED:        "Ошибка при распаковке обновления",
                    ERR_UPDATE_FAILED:        "Ошибка в процедуре обновления",
                    ERR_BACKUP_FAILED:        "Ошибка создания резервной копии текущей прошивки",
                    ERR_MOUNT_FAILED:         "Ошибка монтирования раздела загрузки",
                    ERR_UMOUNT_FAILED:        "Ошибка демонтирования раздела загрузки"
                };

                if (code === "SUCCESS") {
                    message("Обновлено успешно", "success", 30000);
                } else if (code === "SUCCESS_FIRMWARE") {
                    message("Обновлено успешно\n\nТребуется перезапуск устройства", "success", 30000);
                } else if (code === "ERR_APP_NOT_STOP") {
                    message("Необходимо остановить систему", "info");
                } else if (errorMessages[code]) {
                    message(errorMessages[code] + note, 'error');
                } else {
                    message("Ошибка при обновлении\n\n[" + result.trim() + "]", 'error', 30000);
                }
            })
            .catch(err => message_no_answer(err))
            .finally(() => {
                btn.innerText = originalText;
                btn.classList.remove('btn-uploading');
                input.value = '';
                setButtonsDisabled(false);
            });
        } catch (err) {
            const msg = "Ошибка при обработке";
            console.error(msg + ":", err);
            message(msg + "\n\n" + err.message, 'error');
            btn.innerText = originalText;
            input.value = '';
            setButtonsDisabled(false);
        }
    };

    reader.onerror = function(e) {
        const msg = "Не удалось прочитать файл";
        console.error(msg, e);
        message(msg + "\n[" + (e.target?.error?.message || 'ошибка чтения') + "]", 'error', 15000);
        btn.innerText = originalText;
        input.value = '';
        setButtonsDisabled(false);
    };

    console.info("file: ", file.name, "\nsize: ", file.size);
    reader.readAsArrayBuffer(file);
}

function setBBIMode(event)
{
    event.preventDefault();

    const form = document.getElementById('configFormBBIMode');
    if (!form) return;

    const submitBtn = form.querySelector('button[type="submit"]');
    let originalBtnHtml = "";
    if (submitBtn) {
        const currentWidth = submitBtn.getBoundingClientRect().width;
        submitBtn.style.width = currentWidth + 'px';
        originalBtnHtml = submitBtn.innerHTML;
        submitBtn.disabled = true;
        submitBtn.innerHTML = '<span class="spinner"></span>Сохранение...';
        submitBtn.style.opacity = "0.74";
    }

    const formData = new URLSearchParams(new FormData(form));
    fetch('?api_set_bbi_mode', {
        method: 'POST',
        headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
        body: formData.toString()
    })
    .then(response => response.text())
    .then(result => {
        message_close();
        if (check_500_status(result)) {
            window.location.reload(true);
        }
    })
    .catch(err => message_no_answer(err))
    .finally(() => {
        if (submitBtn) {
            submitBtn.disabled = false;
            submitBtn.innerHTML = originalBtnHtml || "Сохранить изменения";
            submitBtn.style.opacity = "1";
            submitBtn.style.width = '';
        }
    });
}

function loadBBIMode()
{
    fetch('?api_get_bbi_mode')
        .then(response => response.text())
        .then(data => {
            message_close();
            const el = document.getElementById('id_bbimode');
            const name = data.trim();
            switch (name) {
                case 'ATLAS':
                case 'SARA2':
                case 'SIU':
                    el.value = name;
                    break;
                default:
                    el.value = '---';
                    message('Ошибка определения типа системы\n\n' + name, 'error');
                    break;
            }
        })
        .catch(err => message_no_answer(err));
}

window.onload = function()
{
    const ip = window.location.hostname;
    const adr = ip.split('.').pop();
    document.title = `[${adr}] ` + DEV_NAME + ' ' + MODE_NAME;

    document.getElementById('dev_name').innerHTML = DEV_NAME;
    document.getElementById('mode_name').innerText = '[' + MODE_NAME + ']';
    document.getElementById('title_wcp_ver').innerText = WCPVER_TITLE;

    document.getElementById('menu_atlascfg').style.display = 'none';
    document.getElementById('menu_sara2cfg').style.display = 'none';
    document.getElementById('menu_sara2setbpos').style.display = 'none';
    document.getElementById('menu_siucfg'  ).style.display = 'none';
    document.getElementById('menu_witscfg' ).style.display = 'none';

    if (MODE === 'ATLAS') {
        document.getElementById('menu_atlascfg').style.display = 'block';
        document.getElementById('menu_witscfg').style.display  = 'block';

    } else if (MODE === 'SARA2') {
        document.getElementById('menu_sara2cfg').style.display = 'block';
        document.getElementById('menu_settings').style.display = 'block';
        document.getElementById('menu_sara2setbpos').style.display = 'block';

    } else if (MODE === 'SIU') {
        document.getElementById('menu_siucfg').style.display = 'block';
    }

    updateBrowserClock();
    setInterval(updateBrowserClock, 1000);
    initTelemetryControls();
    switchView('status');
};
