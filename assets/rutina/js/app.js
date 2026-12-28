(function () {
  const { generatePlan, nutrition, recommendGoal, mealPlan, LABELS, WEEKDAYS } = window.GymLogic;
  const KEY = 'mirutina_v1';
  const APP_VERSION = 'Focus 28/12/2026'; // build.py pone aquí la fecha y hora de publicación

  // ---------- Estado ----------
  const defaults = () => ({ profile: null, swaps: {}, loads: {}, done: {}, history: [], weights: [], tab: 'perfil', day: 0, log: {}, session: null, measures: [], intake: null });
  let state;
  try { state = Object.assign(defaults(), JSON.parse(localStorage.getItem(KEY)) || {}); } catch { state = defaults(); }
  const save = () => localStorage.setItem(KEY, JSON.stringify(state));
  // Migración: ciclos de 4 semanas (versiones antiguas no tenían)
  if (state.profile && !state.cycle) {
    state.cycle = { startTs: Date.now(), shift: 0 };
    state.swaps = Object.fromEntries(Object.entries(state.swaps || {}).filter(([k]) => k.includes(':')));
  }

  const $ = (s, el = document) => el.querySelector(s);
  const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const fmt = (n, d = 0) => Number(n).toLocaleString('es', { maximumFractionDigits: d, minimumFractionDigits: d });
  const today = () => { const d = new Date(); return new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 10); };
  const tsIso = (ts) => { const d = new Date(ts); return new Date(ts - d.getTimezoneOffset() * 60000).toISOString().slice(0, 10); };
  const dayStart = () => { const d = new Date(); d.setHours(0, 0, 0, 0); return d.getTime(); };
  const daysSince = (ts) => Math.floor((dayStart() - new Date(ts).setHours(0, 0, 0, 0)) / 86400000);
  const fmtDate = (iso) => new Date(iso + 'T12:00:00').toLocaleDateString('es', { day: 'numeric', month: 'short', year: 'numeric' });

  function toast(msg) {
    const t = document.createElement('div');
    t.className = 'toast'; t.textContent = msg;
    document.querySelectorAll('.toast').forEach((o) => o.remove());
    document.body.appendChild(t);
    setTimeout(() => { t.classList.add('out'); setTimeout(() => t.remove(), 300); }, 2200);
  }

  // ---------- Navegación ----------
  function setTab(tab) {
    state.tab = tab; save();
    document.querySelectorAll('.tab').forEach((s) => s.classList.toggle('active', s.id === 'tab-' + tab));
    document.querySelectorAll('.bottomnav button').forEach((b) => b.classList.toggle('active', b.dataset.tab === tab));
    render();
    window.scrollTo(0, 0);
    // Entrada escalonada de los bloques de la pestaña
    const sec = $('#tab-' + tab);
    sec.classList.remove('enter'); void sec.offsetWidth; sec.classList.add('enter');
    clearTimeout(setTab.t); setTab.t = setTimeout(() => sec.classList.remove('enter'), 900);
  }
  const buzz = (ms = 12) => { try { navigator.vibrate && navigator.vibrate(ms); } catch { /* sin vibración */ } };

  function render() {
    const titles = { perfil: 'Tu perfil', rutina: 'Tu rutina', nutricion: 'Nutrición y cuerpo', progreso: 'Tu progreso' };
    $('#title').textContent = titles[state.tab];
    ({ perfil: renderPerfil, rutina: renderRutina, nutricion: renderNutricion, progreso: renderProgreso })[state.tab]();
    checkMedals();
    if (state.tab === 'nutricion') animateRings();
  }

  const needProfile = () => `<div class="card"><h3>Primero completa tu perfil</h3><p class="muted">Necesitamos tus datos para calcular tu plan.</p><button class="btn" data-goto="perfil">Ir al perfil</button></div>`;

  // ---------- Perfil ----------
  function seg(name, options, value) {
    return `<div class="seg">${options.map(([v, l]) => `<label><input type="radio" name="${name}" value="${v}" ${String(value) === String(v) ? 'checked' : ''} required>${l}</label>`).join('')}</div>`;
  }

  function renderPerfil() {
    const p = state.profile || { sexo: '', nivel: 'principiante', objetivo: '', dias: 3, inicio: 0, duracion: 60, lugar: 'gym', actividad: 'sedentaria', lesiones: [] };
    const les = p.lesiones || [];
    const places = placesOf(p);
    $('#tab-perfil').innerHTML = `
      ${state.profile ? '' : `<div class="card hero"><h3>¡Bienvenido! 💪</h3><p class="muted">Responde estas preguntas y te armamos una rutina, un plan de calorías y macros a tu medida. Todo es gratis y tus datos se guardan solo en tu teléfono.</p></div>`}
      <form id="profile-form" class="card" novalidate>
        <div class="field"><label for="nombre">Nombre (opcional)</label><input id="nombre" name="nombre" type="text" value="${esc(p.nombre)}" autocomplete="given-name"></div>
        <div class="field"><span class="label">Sexo</span>${seg('sexo', [['hombre', 'Hombre'], ['mujer', 'Mujer']], p.sexo)}</div>
        <div class="row3">
          <div class="field"><label for="edad">Edad</label><input id="edad" name="edad" type="number" inputmode="numeric" min="12" max="100" value="${p.edad ?? ''}" required></div>
          <div class="field"><label for="altura">Altura (cm)</label><input id="altura" name="altura" type="number" inputmode="decimal" min="120" max="230" value="${p.altura ?? ''}" required></div>
          <div class="field"><label for="peso">Peso (kg)</label><input id="peso" name="peso" type="number" inputmode="decimal" step="0.1" min="30" max="300" value="${p.peso ?? ''}" required></div>
        </div>
        <details class="opt" ${p.cintura ? 'open' : ''}>
          <summary>+ Medidas para estimar tu % de grasa (opcional)</summary>
          <p class="muted small">Mide con cinta métrica, sin apretar. Cintura: a la altura del ombligo. Cuello: justo debajo de la nuez. Cadera (solo mujeres): en la parte más ancha de los glúteos.</p>
          <div class="row3">
            <div class="field"><label for="cintura">Cintura (cm)</label><input id="cintura" name="cintura" type="number" inputmode="decimal" step="0.1" value="${p.cintura ?? ''}"></div>
            <div class="field"><label for="cuello">Cuello (cm)</label><input id="cuello" name="cuello" type="number" inputmode="decimal" step="0.1" value="${p.cuello ?? ''}"></div>
            <div class="field"><label for="cadera">Cadera (cm)</label><input id="cadera" name="cadera" type="number" inputmode="decimal" step="0.1" value="${p.cadera ?? ''}"></div>
          </div>
        </details>
        <div id="goal-rec"></div>
        <div class="field"><span class="label">Objetivo principal</span>${seg('objetivo', [['grasa', 'Perder grasa'], ['musculo', 'Ganar músculo'], ['fuerza', 'Ganar fuerza'], ['salud', 'Salud general']], p.objetivo)}</div>
        <div class="field"><span class="label">Experiencia entrenando</span>${seg('nivel', [['principiante', 'Menos de 6 meses'], ['intermedio', '6 meses – 2 años'], ['avanzado', 'Más de 2 años']], p.nivel)}</div>
        <div class="field"><span class="label">Días por semana</span>${seg('dias', [[2, '2'], [3, '3'], [4, '4'], [5, '5'], [6, '6']], p.dias)}</div>
        <div class="field"><span class="label">Empiezo la semana el</span>${seg('inicio', WEEKDAYS.map((d, i) => [i, d.slice(0, 3)]), p.inicio ?? 0)}
          <span class="muted small">Los demás días se acomodan dejando los descansos entre sesiones.</span></div>
        <div class="field"><span class="label">Tiempo por sesión</span>${seg('duracion', [[30, '30 min'], [45, '45 min'], [60, '60 min'], [75, '75+ min']], p.duracion)}</div>
        <div class="field"><span class="label">¿Con qué entrenas?</span>
          <div class="seg">${PLACES.map(([v, l]) => `<label><input type="checkbox" name="lugares" value="${v}" data-action="lugar" ${places.includes(v) ? 'checked' : ''}>${l}</label>`).join('')}</div>
          <span class="muted small">Puedes marcar varios. Con mancuernas y calistenia a la vez, la rutina alterna ejercicios con pesas y con barra o paralelas.</span></div>
        <div class="field seg" id="extra-bars" ${barsKnown(places) ? 'style="display:none"' : ''}><label><input type="checkbox" name="barra" ${p.barra ? 'checked' : ''}>Tengo barra de dominadas</label><label><input type="checkbox" name="paralelas" ${p.paralelas ? 'checked' : ''}>Tengo paralelas para fondos</label></div>
        <div class="field"><span class="label">Actividad fuera del gym</span>${seg('actividad', [['sedentaria', 'Sedentaria (oficina)'], ['ligera', 'Ligera (de pie, caminas)'], ['activa', 'Activa (trabajo físico)']], p.actividad)}</div>
        <div class="field"><span class="label">¿Molestias o lesiones? (marca las que apliquen)</span>
          <div class="seg">
            <label><input type="checkbox" name="lesiones" value="rodilla" ${les.includes('rodilla') ? 'checked' : ''}>Rodilla</label>
            <label><input type="checkbox" name="lesiones" value="espalda" ${les.includes('espalda') ? 'checked' : ''}>Espalda baja</label>
            <label><input type="checkbox" name="lesiones" value="hombro" ${les.includes('hombro') ? 'checked' : ''}>Hombro</label>
          </div>
        </div>
        <p id="form-error" class="err hidden"></p>
        <button class="btn" type="submit">${state.profile ? 'Actualizar mi plan' : 'Crear mi plan'}</button>
      </form>
      <p class="disclaimer">Esta app da recomendaciones generales y no sustituye a un médico, nutricionista o entrenador. Si tienes una condición médica, consulta antes de empezar.<br><br>Versión ${APP_VERSION}</p>`;
    updateGoalRec();
  }

  function goalRecCard(r, objetivo, where) {
    if (!r) return '';
    const ok = objetivo === r.target || (!r.conflict && objetivo);
    const btn = where === 'form' ? `<button type="button" class="btn secondary" data-action="use-goal" data-goal="${r.target}">Elegir «${LABELS.objetivo[r.target]}»</button>`
      : `<button class="btn secondary" data-action="set-goal" data-goal="${r.target}">Cambiar mi objetivo a «${LABELS.objetivo[r.target]}»</button>`;
    return `<div class="card goal-rec ${r.goal} ${ok ? 'match' : ''}">
      <div class="k">🎯 Objetivo recomendado según tus medidas${r.sure ? '' : ' (orientativo)'}</div>
      <div class="v">${r.title}</div>
      <p class="small">${r.why}</p>
      ${r.goal === 'recomp' ? '<p class="small muted">En la app: elige <b>Ganar músculo</b> y te ajustamos las calorías a mantenimiento.</p>' : ''}
      ${ok ? `<p class="small ok-line">✓ ${objetivo === r.target ? 'Tu objetivo coincide con la recomendación.' : 'Tu objetivo es compatible con la recomendación.'}</p>` : objetivo ? `<p class="small warn-line">⚠️ Has elegido «${LABELS.objetivo[objetivo]}». Puedes mantenerlo, pero según tus medidas te iría mejor «${LABELS.objetivo[r.target]}».</p>${btn}` : btn}
    </div>`;
  }
  function updateGoalRec() {
    const form = $('#profile-form'), box = $('#goal-rec');
    if (!form || !box) return;
    const p = readProfile(form);
    box.innerHTML = goalRecCard(recommendGoal(p), p.objetivo, 'form');
  }

  // Equipo: se pueden combinar varios (p. ej. mancuernas y calistenia); «Sin equipo» va solo
  const PLACES = [['gym', 'Gimnasio'], ['mancuernas', 'Casa con mancuernas'], ['calistenia', 'Parque / calistenia'], ['corporal', 'Sin equipo']];
  const placesOf = (p) => (Array.isArray(p.lugares) && p.lugares.length ? p.lugares : [p.lugar || 'gym']);
  const barsKnown = (places) => places.includes('gym') || places.includes('calistenia');
  const placesText = (p) => placesOf(p).map((l) => LABELS.lugar[l]).join(' + ');
  function onPlaceChange(t) {
    const boxes = [...t.form.querySelectorAll('input[name=lugares]')];
    if (t.checked) boxes.forEach((b) => { if (b !== t && (t.value === 'corporal' || b.value === 'corporal')) b.checked = false; });
    else if (!boxes.some((b) => b.checked)) t.checked = true; // siempre queda al menos uno
    const extra = $('#extra-bars');
    if (extra) extra.style.display = barsKnown(boxes.filter((b) => b.checked).map((b) => b.value)) ? 'none' : '';
  }

  function readProfile(form) {
    const fd = new FormData(form);
    const num = (k) => { const v = parseFloat(String(fd.get(k) || '').replace(',', '.')); return isFinite(v) ? v : null; };
    const p = {
      nombre: (fd.get('nombre') || '').trim(),
      sexo: fd.get('sexo'), edad: num('edad'), altura: num('altura'), peso: num('peso'),
      cintura: num('cintura'), cuello: num('cuello'), cadera: num('cadera'),
      objetivo: fd.get('objetivo'), nivel: fd.get('nivel'),
      dias: Number(fd.get('dias')), inicio: Number(fd.get('inicio') || 0), duracion: Number(fd.get('duracion')),
      lugares: PLACES.map(([v]) => v).filter((v) => fd.getAll('lugares').includes(v)),
      barra: fd.get('barra') === 'on', paralelas: fd.get('paralelas') === 'on',
      actividad: fd.get('actividad'), lesiones: fd.getAll('lesiones'),
    };
    p.lugar = p.lugares[0]; // el principal, para lo que solo mira uno
    return p;
  }

  function validate(p) {
    if (!p.sexo) return 'Selecciona tu sexo (se usa para calcular tu metabolismo).';
    if (!p.edad || p.edad < 12 || p.edad > 100) return 'Introduce una edad entre 12 y 100 años.';
    if (!p.altura || p.altura < 120 || p.altura > 230) return 'Introduce tu altura en centímetros (por ejemplo 172).';
    if (!p.peso || p.peso < 30 || p.peso > 300) return 'Introduce tu peso en kilogramos (por ejemplo 75).';
    if (!p.objetivo) return 'Elige tu objetivo principal.';
    if (!p.nivel || !p.dias || !p.duracion || !p.lugar || !p.actividad) return 'Completa todas las opciones.';
    return null;
  }

  function onProfileSubmit(e) {
    e.preventDefault();
    const p = readProfile(e.target);
    const error = validate(p);
    const errEl = $('#form-error');
    if (error) { errEl.textContent = error; errEl.classList.remove('hidden'); errEl.scrollIntoView({ behavior: 'smooth', block: 'center' }); return; }
    const old = state.profile;
    const planChanged = !old || placesText(old) !== placesText(p) || ['objetivo', 'nivel', 'dias', 'duracion', 'barra', 'paralelas'].some((k) => (k === 'barra' || k === 'paralelas' ? !!old[k] !== !!p[k] : old[k] !== p[k])) || String(old.lesiones) !== String(p.lesiones);
    if (planChanged) { state.swaps = {}; state.done = {}; state.day = 0; state.cycle = { startTs: Date.now(), shift: 0 }; }
    state.profile = p;
    logWeight(p.peso, false);
    save();
    toast(old ? 'Plan actualizado' : '¡Tu plan está listo!');
    setTab('rutina');
  }

  // ---------- Ciclo de 4 semanas ----------
  // La semana avanza al completar tantas sesiones como días entrenas (así unas vacaciones no te hacen saltar semanas).
  function getCycle() {
    const c = state.cycle || (state.cycle = { startTs: Date.now(), shift: 0 });
    const perWeek = state.profile.dias;
    const sessions = state.history.filter((h) => h.ts && h.ts >= c.startTs).length;
    const idx = Math.floor(sessions / perWeek) + c.shift;
    return { idx, week: (idx % 4) + 1, block: Math.floor(idx / 4), doneThisWeek: sessions % perWeek, perWeek };
  }
  function jumpToWeek(idx) { state.cycle = { startTs: Date.now(), shift: idx }; state.done = {}; state.day = 0; save(); render(); }

  // ---------- Versión rápida y duración estimada ----------
  const COMPOUND = ['sentadilla', 'bisagra', 'empuje_h', 'empuje_v', 'tiron_h', 'tiron_v', 'zancada'];
  // Versión rápida: lo esencial del día (ejercicio principal y multiarticulares), máximo 4 ejercicios y 2–3 series.
  function quickDay(day) {
    const rank = (e) => (e.role === 'principal' ? 0 : COMPOUND.includes(e.pattern) ? 1 : e.pattern === 'metabolico' ? 3 : 2);
    const keep = new Set([...day.exercises].sort((a, b) => rank(a) - rank(b) || a.slot - b.slot).slice(0, 4).map((e) => e.slot));
    let ex = day.exercises.filter((e) => keep.has(e.slot)).map((e) => ({ ...e, sets: Math.min(e.sets, e.role === 'principal' ? 3 : 2) }));
    ex = ex.map((e) => {
      if (!e.group) return e;
      const partner = ex.find((o) => o !== e && o.group && o.group[0] === e.group[0]);
      return partner ? e : { ...e, group: null, rest: '60 s', restSec: 60 };
    });
    return { ...day, exercises: ex, quick: true };
  }
  function getPlan(cycle) {
    const plan = generatePlan(state.profile, state.swaps, cycle);
    if (state.quick) plan.days = plan.days.map(quickDay);
    return plan;
  }
  // Minutos aproximados: unos 45 s por serie + descansos + 8 min de calentamiento
  function estMinutes(day) {
    const sec = day.exercises.reduce((a, e) => {
      const work = e.pattern === 'metabolico' ? 60 : 45;
      const rest = e.group && e.group.endsWith('1') ? 10 : e.restSec || 45;
      return a + e.sets * (work + rest);
    }, 0);
    return Math.round(sec / 60 / 5) * 5 + 8;
  }

  // ---------- Sesiones sin registrar y vuelta tras una pausa ----------
  function pendingMarks() {
    const out = [], ts = state.doneTs || {};
    Object.entries(state.done || {}).forEach(([d, arr]) => { if (arr && arr.length && ts[d] && ts[d] < dayStart()) out.push({ day: Number(d), n: arr.length, ts: ts[d] }); });
    return out;
  }
  function pauseCards(plan) {
    let html = '';
    const s = state.session;
    if (s && (s.lastTs || s.startTs) < dayStart()) {
      const d = plan.days[s.day];
      html += `<div class="card notice">
        <h3>⏸️ Entrenamiento sin terminar</h3>
        <p class="small">Empezaste ${d ? `<b>${esc(d.name)}</b>` : 'un entrenamiento'} el ${fmtDate(tsIso(s.lastTs || s.startTs))} y no tocaste <b>Terminar</b>. ¿Lo registro con esa fecha?</p>
        <div class="row-btns"><button class="btn" data-action="old-finish">✅ Registrar sesión</button><button class="btn secondary" data-action="wk-discard">Descartar</button></div>
      </div>`;
    }
    pendingMarks().forEach((m) => {
      const d = plan.days[m.day];
      html += `<div class="card notice">
        <h3>📝 Sesión sin registrar</h3>
        <p class="small">El ${fmtDate(tsIso(m.ts))} marcaste <b>${m.n}</b> ${m.n === 1 ? 'ejercicio' : 'ejercicios'} de ${d ? `<b>${esc(d.name)}</b>` : `el Día ${m.day + 1}`} pero no tocaste <b>Terminar</b>. Si la registras, contará para avanzar de semana.</p>
        <div class="row-btns"><button class="btn" data-action="old-reg" data-pday="${m.day}">✅ Registrar sesión</button><button class="btn secondary" data-action="old-drop" data-pday="${m.day}">Descartar</button></div>
      </div>`;
    });
    const last = Math.max(0, ...state.history.map((h) => h.ts || 0));
    const gap = last ? daysSince(last) : 0;
    if (gap >= 10 && state.breakAck !== last && !html) {
      const c = getCycle(), long = gap >= 21;
      html += `<div class="card notice welcome">
        <h3>👋 ¡Bienvenido de vuelta!</h3>
        <p class="small">Llevas <b>${gap} días</b> sin entrenar. No pasa nada: tu plan te ha esperado y sigues en la semana ${c.week} del ciclo ${c.block + 1}.</p>
        <p class="small">${long ? 'Tras una pausa larga, lo mejor es volver a empezar el ciclo desde la semana 1 y usar algo menos de peso (≈20 % menos) la primera semana.' : 'Esta primera sesión usa algo menos de peso (≈10 % menos) y no llegues al fallo. En 1–2 sesiones estarás como antes.'} Los pesos sugeridos ya lo tienen en cuenta.</p>
        <div class="row-btns">${long && c.week > 1 ? '<button class="btn" data-action="break-reset">↺ Reiniciar semana 1</button>' : ''}<button class="btn ${long && c.week > 1 ? 'secondary' : ''}" data-action="break-ok">Entendido</button></div>
      </div>`;
    }
    return html;
  }
  function registerMarks(d) {
    const before = getCycle(), plan = getPlan(before), day = plan.days[d], ts = state.doneTs[d];
    state.history.push({ date: tsIso(ts), ts, name: day ? day.name : `Día ${d + 1}`, done: (state.done[d] || []).length, total: day ? day.exercises.length : 0, week: before.week, block: before.block });
    state.history.sort((a, b) => (a.ts || 0) - (b.ts || 0));
    state.done[d] = []; delete state.doneTs[d];
    if (state.day === d) state.day = (d + 1) % plan.days.length;
    save();
    const after = getCycle();
    toast(after.block !== before.block ? `🎉 ¡Ciclo ${before.block + 1} completado! Tus ejercicios han cambiado.` : after.week !== before.week ? `✅ ¡Semana ${before.week} completada!` : '¡Sesión registrada! 💪');
    render();
  }

  // ---------- Rutina ----------
  function renderRutina() {
    const p = state.profile;
    if (!p) { $('#tab-rutina').innerHTML = needProfile(); return; }
    const cycle = getCycle();
    const plan = getPlan(cycle);
    const ph = plan.phase;
    const sessionsLeftBlock = (4 - cycle.week) * cycle.perWeek + (cycle.perWeek - cycle.doneThisWeek);
    if (state.day >= plan.days.length) state.day = 0;
    const day = plan.days[state.day];
    const done = state.done[state.day] || [];
    // Ejercicios que cambiaron respecto al ciclo anterior (se marcan durante la primera semana)
    if (cycle.block > 0 && cycle.week === 1) {
      const prevDay = getPlan({ week: 1, block: cycle.block - 1 }).days[state.day];
      day.exercises.forEach((e) => { const pe = prevDay && prevDay.exercises.find((x) => x.slot === e.slot); e.isNew = !pe || pe.ex.id !== e.ex.id; });
    }
    const nextDay = getPlan({ week: 1, block: cycle.block + 1 }).days[state.day];
    const changes = nextDay ? nextDay.exercises.map((ne) => { const ce = day.exercises.find((x) => x.slot === ne.slot); return ce && ce.ex.id !== ne.ex.id ? [ce.ex.n, ne.ex.n] : null; }).filter(Boolean) : [];
    const wu = plan.warmup;

    $('#tab-rutina').innerHTML = `
      ${pauseCards(plan, cycle)}
      <div class="card hero">
        <h3>${p.nombre ? esc(p.nombre) + ', este' : 'Este'} es tu plan</h3>
        <p class="muted">${plan.split.name}</p>
        <div class="chips">
          <span class="chip">${plan.style.name}</span>
          <span class="chip">${LABELS.nivel[p.nivel]}</span>
          <span class="chip">${placesText(p)}</span>
          <span class="chip">${p.duracion >= 75 ? '75+' : p.duracion} min</span>
        </div>
      </div>

      <div class="card cycle ${ph.deload ? 'deload' : ''}">
        <div class="cycle-top">
          <span class="muted small">Ciclo ${cycle.block + 1} · Semana ${cycle.week} de 4</span>
          <span class="tag ${ph.deload ? 'warn' : 'ok'}">${ph.name}</span>
        </div>
        <div class="weeks">${[1, 2, 3, 4].map((w) => `<span class="${w < cycle.week ? 'past' : w === cycle.week ? 'now' : ''}">S${w}</span>`).join('')}</div>
        <p class="small" style="margin-top:10px">${ph.desc}</p>
        <p class="muted small">Sesiones esta semana: <b>${cycle.doneThisWeek}/${cycle.perWeek}</b> · Ejercicios nuevos en <b>${sessionsLeftBlock}</b> ${sessionsLeftBlock === 1 ? 'sesión' : 'sesiones'}.</p>
        <p class="muted small">Repites los mismos ejercicios 4 semanas para poder subir peso; cada semana cambian series, repeticiones e intensidad, y al terminar el ciclo cambian los ejercicios.${p.objetivo === 'fuerza' ? ' En fuerza, los ejercicios básicos (sentadilla, press, remo, peso muerto…) se mantienen 2 ciclos (8 semanas) para que puedas progresar en ellos; los demás cambian cada ciclo.' : ''}</p>
        ${changes.length ? `<details class="next-cycle">
          <summary>🔮 Qué cambia en el próximo ciclo (Día ${state.day + 1})</summary>
          <ul class="list small">${changes.map(([a, b]) => `<li><span class="muted">${esc(a)}</span><span>→ <b>${esc(b)}</b></span></li>`).join('')}</ul>
        </details>` : ''}
        <div class="ex-actions">
          <button data-action="next-week">⏭ Pasar a semana ${cycle.week === 4 ? '1 (ciclo nuevo)' : cycle.week + 1}</button>
          <button data-action="next-block">🔀 Cambiar ejercicios ya</button>
        </div>
      </div>

      <div class="daytabs" role="tablist">
        ${plan.days.map((d, i) => `<button role="tab" data-day="${i}" class="${i === state.day ? 'active' : ''}" aria-selected="${i === state.day}">Día ${i + 1}<small>${d.weekday}</small></button>`).join('')}
      </div>

      <h2>${esc(day.name)} <span class="muted">· ${day.weekday}</span></h2>

      ${(() => {
        const s = state.session, here = s && s.day === state.day, c = here ? sessionCount(day) : null;
        return `<div class="quick-row">
            <button class="qtoggle ${state.quick ? 'on' : ''}" data-action="quick" role="switch" aria-checked="${!!state.quick}"><i></i>⚡ Versión rápida</button>
            <span class="muted small">≈ ${estMinutes(day)} min</span>
          </div>
          ${state.quick ? '<p class="muted small" style="margin:-4px 0 10px">Solo lo esencial del día: menos ejercicios y series. Úsala cuando vayas con prisa; lo ideal es la versión completa.</p>' : ''}
          <button class="btn start" data-action="wk-start">▶ ${here ? `Continuar entrenamiento (${c.done}/${c.total} series)` : 'Empezar entrenamiento'}</button>
          <p class="muted small center" style="margin:6px 0 14px">${here ? '<button class="linkbtn" data-action="wk-discard">Descartar el entrenamiento en curso</button>' : 'Paso a paso: anota cada serie, descanso automático y peso sugerido.'}</p>`;
      })()}

      <div class="card">
        <details>
          <summary><strong>${wu.title}</strong></summary>
          ${routineSteps(wu, day.type)}
        </details>
      </div>

      ${day.exercises.map((e, i) => exerciseCard(e, i, done.includes(e.slot))).join('')}

      <div class="card">
        <details>
          <summary><strong>${plan.cooldown.title}</strong></summary>
          ${routineSteps(plan.cooldown, day.type)}
        </details>
      </div>

      <button class="btn" data-action="complete">✅ Terminar sesión (${done.length}/${day.exercises.length} hechos)</button>

      ${plan.notes.length ? `<h2>Ajustes según tu perfil</h2><div class="card note"><ul>${plan.notes.map((n) => `<li>${n}</li>`).join('')}</ul></div>` : ''}

      <h2>Cardio</h2>
      <div class="card"><ul>${plan.cardio.items.map((x) => `<li>${x}</li>`).join('')}</ul><p class="muted small" style="margin-top:8px">${plan.cardio.modes}</p></div>

      <h2>Cómo progresar</h2>
      <div class="card"><ul>${plan.progression.map((x) => `<li>${x}</li>`).join('')}</ul></div>

      <h2>¿Por qué esta rutina?</h2>
      <div class="card">
        <p><b>${plan.style.name}.</b> ${plan.style.why}</p>
        <p>${plan.split.why}</p>
        <p class="muted small">Semana tipo: ${plan.days.map((d) => `<b>${d.weekday}</b> ${esc(d.name)}`).join(' · ')}. Los demás días son de descanso o cardio suave. Puedes mover los días, pero intenta no entrenar el mismo grupo muscular dos días seguidos.</p>
      </div>
      <p class="disclaimer">Fotos de ejercicios: <a href="https://github.com/yuhonas/free-exercise-db" target="_blank" rel="noopener">free-exercise-db</a> (dominio público).</p>`;
  }

  // ---------- Imágenes de ejercicios ----------
  const PATTERN_ICON = { empuje_h: '🏋️', pecho_aisl: '🏋️', empuje_v: '🙌', tiron_h: '🚣', tiron_v: '🧗', sentadilla: '🦵', cuad_aisl: '🦵', femoral: '🦵', bisagra: '🍑', zancada: '🚶', gemelos: '🦶', hombro_lat: '💪', hombro_post: '💪', biceps: '💪', triceps: '💪', core: '🧘', metabolico: '🔥', acarreo: '🧳' };
  function exerciseMedia(x, pattern) {
    if (x.img) {
      return `<div class="ex-media" data-action="media" role="img" aria-label="${esc(x.n)}: posición inicial y final. Toca para pausar.">
          <img src="img/ex/${x.id}-0.webp" alt="" loading="lazy" decoding="async" width="560" height="374">
          <img class="b" src="img/ex/${x.id}-1.webp" alt="" loading="lazy" decoding="async" width="560" height="374">
          <span class="media-tag"><i class="d0"></i>Inicio<i class="d1"></i>Final</span>
        </div>`;
    }
    if (window.FIGURES && FIGURES.has(x.id)) {
      return `<div class="ex-media fig" data-action="media" role="img" aria-label="${esc(x.n)}: ${esc(FIGURES.label(x.id))}. Toca para pausar.">
          ${FIGURES.render(x.id)}
          <span class="media-tag">${esc(FIGURES.label(x.id))}</span>
        </div>`;
    }
    return `<div class="ex-media ph"><span class="ph-ic" aria-hidden="true">${PATTERN_ICON[pattern] || '🏋️'}</span><span class="media-tag">Toca ▶ Video para ver la técnica</span></div>`;
  }
  // Calentamiento: cada movimiento con su foto o animación
  const EX_BY_ID = {};
  Object.values(window.EXERCISES || {}).flat().forEach((e) => { EX_BY_ID[e.id] = e; });
  // Calentamiento o vuelta a la calma en pasos numerados, cada uno con su tiempo
  function routineSteps(r, type) {
    const steps = [r.before, { t: r.middle, d: '', moves: r[type] }, r.after].filter(Boolean);
    return `<p class="muted small" style="margin-top:8px">${r.general}</p>${steps.map((st) => `<div class="wu-step">
        <div class="wu-step-t">${esc(st.t)}</div>
        ${st.d ? `<p class="muted small">${esc(st.d)}</p>` : ''}
        ${st.moves.length ? `<div class="wu-list">${st.moves.map(warmupItem).join('')}</div>` : ''}
      </div>`).join('')}`;
  }
  function warmupItem(w) {
    const x = w.id && (EX_BY_ID[w.id] || (window.FIGURES && FIGURES.has(w.id) ? { id: w.id, n: w.n } : null));
    const media = x ? exerciseMedia(x, '') : `<div class="ex-media ph"><span class="ph-ic" aria-hidden="true">🏋️</span></div>`;
    return `<div class="wu-item">${media}
        <div class="wu-text"><strong>${esc(w.n)}</strong><span class="muted small">${esc(w.d)}</span>
          ${x ? `<a class="wu-video" href="${videoUrl({ n: w.n })}" target="_blank" rel="noopener">▶ Video</a>` : ''}</div>
      </div>`;
  }
  const videoUrl = (x) => `https://www.youtube.com/results?search_query=${encodeURIComponent(x.n + ' técnica correcta')}`;

  function exerciseCard(e, i, isDone) {
    const x = e.ex;
    const load = state.loads[x.id] ?? '';
    const showLoad = !['corporal'].includes(x.eq) && e.pattern !== 'metabolico';
    return `
      <div class="ex ${isDone ? 'done' : ''} ${e.group && e.group.endsWith('1') ? 'ss-first' : ''} ${e.group && e.group.endsWith('2') ? 'ss-second' : ''}">
        <div class="ex-head">
          <div class="ex-num">${i + 1}</div>
          <div>
            ${e.isNew ? '<span class="badge new">🆕 Nuevo</span>' : ''}${e.role === 'principal' ? '<span class="badge star">⭐ Ejercicio principal</span>' : ''}${e.group ? `<span class="badge ss">Superserie ${e.group}</span>` : ''}
            <div class="ex-name">${esc(x.n)}</div>
            <div class="mchips">${x.m.split(', ').map((m) => `<span class="mchip">${esc(m.charAt(0).toUpperCase() + m.slice(1))}</span>`).join('')}</div>
          </div>
          <label class="check" aria-label="Marcar como hecho"><input type="checkbox" data-action="done" data-slot="${e.slot}" ${isDone ? 'checked' : ''}></label>
        </div>
        ${exerciseMedia(x, e.pattern)}
        <div class="scheme">
          <span><b>${e.sets}</b> ${e.unit}</span>
          <span>${x.time || e.pattern === 'metabolico' ? `<b>${e.reps}</b>` : e.reps.endsWith(' por lado') ? `<b>${e.reps.replace(' por lado', '')}</b> reps por lado` : `<b>${e.reps}</b> reps`}</span>
          ${e.rest === '—' ? '' : e.rest.startsWith('sin descanso') ? `<span><b>Sin descanso</b> → pasa a ${e.group.replace('1', '2')}</span>` : `<span>Descanso <b>${e.rest}</b></span>`}
          ${e.rir != null ? `<span>RIR <b>${e.rir}</b></span>` : ''}
        </div>
        ${lastLine(x)}
        ${showLoad ? `<div class="load"><label for="load-${x.id}">${x.eq === 'barra' || x.eq === 'paralelas' ? 'Lastre extra (kg, opcional)' : `Peso usado (${x.eq === 'mancuernas' ? 'kg por mancuerna' : 'kg en total'})`}</label><input id="load-${x.id}" type="number" inputmode="decimal" step="0.5" min="0" data-action="load" data-id="${x.id}" value="${esc(load)}" placeholder="—"></div>` : ''}
        <details>
          <summary>Cómo hacerlo</summary>
          <ol>${x.how.map((s) => `<li>${esc(s)}</li>`).join('')}</ol>
          <p class="err">⚠️ <b>Error común:</b> ${esc(x.err)}</p>
        </details>
        <div class="ex-actions">
          <button data-action="swap" data-slot="${e.slot}" ${e.alternatives < 2 ? 'disabled' : ''}>🔄 Cambiar</button>
          <a class="btn-link" href="${videoUrl(x)}" target="_blank" rel="noopener">▶ Video</a>
          <button data-action="timer" data-sec="${e.restSec}">⏱ Descanso</button>
        </div>
      </div>`;
  }

  // ---------- Temporizador de descanso ----------
  let timerEnd = 0, timerInt = null, timerTotal = 1;
  function startTimer(sec) {
    timerEnd = Date.now() + sec * 1000; timerTotal = sec * 1000;
    $('#timer').classList.remove('hidden', 'finished');
    $('#timer-label').textContent = 'Descanso';
    clearInterval(timerInt);
    tick();
    timerInt = setInterval(tick, 250);
  }
  function tick() {
    const left = Math.max(0, Math.round((timerEnd - Date.now()) / 1000));
    $('#timer-time').textContent = `${Math.floor(left / 60)}:${String(left % 60).padStart(2, '0')}`;
    const frac = Math.min(1, Math.max(0, (timerEnd - Date.now()) / timerTotal));
    $('#timer-ring').style.strokeDashoffset = String(119.4 * (1 - frac));
    if (left <= 0) {
      clearInterval(timerInt);
      $('#timer-label').textContent = '¡Siguiente serie!';
      $('#timer').classList.add('finished');
      if (navigator.vibrate) navigator.vibrate([300, 150, 300]);
      beep();
      setTimeout(() => { if (Date.now() >= timerEnd) $('#timer').classList.add('hidden'); }, 4000);
    }
  }
  function beep() {
    try {
      const ctx = new (window.AudioContext || window.webkitAudioContext)();
      [0, 0.25].forEach((t) => {
        const o = ctx.createOscillator(), g = ctx.createGain();
        o.frequency.value = 880; o.connect(g); g.connect(ctx.destination);
        g.gain.setValueAtTime(0.2, ctx.currentTime + t);
        g.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + t + 0.2);
        o.start(ctx.currentTime + t); o.stop(ctx.currentTime + t + 0.2);
      });
    } catch { /* sin audio */ }
  }

  // ---------- Nutrición ----------
  function renderNutricion() {
    const p = state.profile;
    if (!p) { $('#tab-nutricion').innerHTML = needProfile(); return; }
    const n = nutrition(p);
    const pinPos = Math.min(100, Math.max(0, ((n.bmi - 15) / (40 - 15)) * 100));
    const pct = (g, kcal) => Math.round((g * kcal / n.target) * 100);
    const adjText = n.adj < 0 ? `un déficit del ${Math.round(-n.adj * 100)}%` : n.adj > 0 ? `un superávit del ${Math.round(n.adj * 100)}%` : 'mantenimiento';

    const rec = recommendGoal(p);
    $('#tab-nutricion').innerHTML = `
      ${rec && rec.conflict ? goalRecCard(rec, p.objetivo, 'nutri') : ''}
      ${n.warnings.length ? `<div class="card note"><ul>${n.warnings.map((w) => `<li>${w}</li>`).join('')}</ul></div>` : ''}

      ${intakeCard(n)}

      <div class="stats">
        <div class="stat big">
          <div class="k">Calorías diarias objetivo</div>
          <div class="v">${fmt(Math.round(n.target / 10) * 10)} <small>kcal</small></div>
          <p class="muted small" style="margin:4px 0 0">Tu gasto estimado es ${fmt(Math.round(n.tdee / 10) * 10)} kcal; aplicamos ${adjText} para ${LABELS.objetivo[p.objetivo].toLowerCase()}. Ritmo esperado: ${n.weeklyChange}.</p>
        </div>
      </div>

      <div class="card">
        <h3>Macronutrientes al día</h3>
        <div class="macros">
          <div class="macro p"><div class="v">${fmt(n.protein)} g</div><div class="k">Proteína · ${pct(n.protein, 4)}%</div></div>
          <div class="macro c"><div class="v">${fmt(n.carbs)} g</div><div class="k">Carbohidratos · ${pct(n.carbs, 4)}%</div></div>
          <div class="macro f"><div class="v">${fmt(n.fat)} g</div><div class="k">Grasas · ${pct(n.fat, 9)}%</div></div>
        </div>
        <p class="muted small" style="margin-top:12px">Proteína: ${n.protPerKg} g por kg${n.refWeight !== p.peso ? ` de tu peso de referencia (${fmt(n.refWeight, 1)} kg, el correspondiente a un IMC de 25)` : ' de peso corporal'}. Repártela en 3–5 comidas de 25–40 g.</p>
        <details class="opt" style="margin:8px 0 0">
          <summary>Ejemplos de alimentos</summary>
          <ul class="small">
            <li><b>Proteína:</b> pollo, pavo, huevos, atún, pescado, carne magra, yogur griego, queso fresco, lentejas, frijoles, tofu, proteína en polvo.</li>
            <li><b>Carbohidratos:</b> arroz, avena, papa, camote/batata, pasta, pan integral, arepa, tortilla, frutas, legumbres.</li>
            <li><b>Grasas:</b> aguacate, aceite de oliva, frutos secos, mantequilla de maní, semillas, yema de huevo.</li>
            <li><b>Siempre:</b> verduras en 2 comidas al día como mínimo (fibra y saciedad).</li>
          </ul>
        </details>
      </div>

      <h2>🍽️ Ideas de comidas</h2>
      ${menuCard(n)}

      <div class="stats">
        <div class="stat"><div class="k">Agua al día</div><div class="v">${fmt(n.water / 1000, 1)} <small>L</small></div><div class="k">Más si hace calor o sudas mucho</div></div>
        <div class="stat"><div class="k">Metabolismo basal</div><div class="v">${fmt(Math.round(n.bmr))} <small>kcal</small></div><div class="k">Lo que gastas en reposo</div></div>
      </div>

      <div class="card">
        <h3>Índice de masa corporal (IMC)</h3>
        <div class="v" style="font-size:28px;font-weight:800">${fmt(n.bmi, 1)} <span class="tag ${n.cat.cls}">${n.cat.label}</span></div>
        <div class="bmi-bar"><div class="pin" style="left:${pinPos}%"></div></div>
        <div class="bmi-scale"><span>15</span><span>18,5</span><span>25</span><span>30</span><span>35</span><span>40</span></div>
        <p class="muted small" style="margin-top:10px">Para tu altura (${fmt(p.altura)} cm), el rango de peso "normal" según el IMC es <b>${fmt(n.healthyMin, 1)} – ${fmt(n.healthyMax, 1)} kg</b>. Ojo: el IMC no distingue músculo de grasa; si entrenas fuerza desde hace tiempo, puede darte "sobrepeso" estando en forma. Por eso conviene mirar también la cintura.</p>
      </div>

      ${n.bf || n.whtr ? `<div class="stats">
        ${n.bf ? `<div class="stat"><div class="k">Grasa corporal estimada</div><div class="v">${fmt(n.bf.value, 1)} <small>%</small></div><span class="tag ${n.bf.label === 'Elevado' ? 'bad' : 'ok'}">${n.bf.label}</span></div>` : ''}
        ${n.whtr ? `<div class="stat"><div class="k">Cintura / altura</div><div class="v">${fmt(n.whtr, 2)}</div><span class="tag ${n.whtr < 0.5 ? 'ok' : n.whtr < 0.6 ? 'warn' : 'bad'}">${n.whtr < 0.5 ? 'Saludable' : n.whtr < 0.6 ? 'Riesgo aumentado' : 'Riesgo alto'}</span></div>` : ''}
      </div>
      <p class="muted small">La grasa corporal se estima con el método de la Marina de EE. UU. (margen de error de ±3–4%). Un índice cintura/altura por debajo de 0,5 se asocia a menor riesgo cardiovascular.</p>`
      : `<div class="card"><p class="muted small">💡 Añade tu cintura y cuello en el perfil para estimar tu % de grasa corporal y tu índice cintura/altura, que son mejores indicadores que el IMC.</p><button class="btn secondary" data-goto="perfil">Añadir medidas</button></div>`}

      <div class="card">
        <h3>Cómo se calcula</h3>
        <ul class="small muted">
          <li>Metabolismo basal con la fórmula de Mifflin-St Jeor, la más precisa para la población general.</li>
          <li>Gasto total = basal × ${fmt(n.factor, 2)} (según tu actividad diaria y ${p.dias} días de entrenamiento).</li>
          <li>Son estimaciones: pésate 2–3 veces por semana en ayunas. Si en 2–3 semanas tu peso no va en la dirección esperada, ajusta ±150–200 kcal.</li>
        </ul>
      </div>
      <p class="disclaimer">Proteína de los alimentos: valores aproximados.<br>Si tienes diabetes, enfermedad renal, estás embarazada o tienes antecedentes de trastornos alimentarios, consulta con un profesional antes de seguir un plan de calorías.</p>`;
  }

  // ---------- Ideas de comidas ----------
  function menuCard(n) {
    const dayIdx = Math.floor((Date.now() - new Date().getTimezoneOffset() * 60000) / 86400000);
    const m = mealPlan(n.target, n.protein, { veg: !!state.veg, seed: dayIdx + (state.menuShift || 0) });
    const dk = m.k - n.target, dp = m.p - n.protein;
    const tip = dk < -n.target * 0.06 ? `Te faltan unas ${fmt(Math.round(-dk / 10) * 10)} kcal: añade un puñado de frutos secos, un plátano o algo más de arroz.`
      : dk > n.target * 0.06 ? `Se pasa unas ${fmt(Math.round(dk / 10) * 10)} kcal: reduce un poco el pan, el arroz o el aceite.` : '';
    const ptip = dp < -n.protein * 0.1 ? `Te faltan unos ${Math.round(-dp)} g de proteína: añade un yogur griego o un batido de proteína.` : '';
    return `<div class="card menu">
      <div class="quick-row">
        <button class="qtoggle ${state.veg ? 'on' : ''}" data-action="veg" role="switch" aria-checked="${!!state.veg}"><i></i>🌱 Vegetariano</button>
        <button class="linkbtn" data-action="menu-next">🔄 Otro menú</button>
      </div>
      <p class="muted small" style="margin:2px 0 10px">Un ejemplo de día que cuadra con tus <b>${fmt(Math.round(n.target / 10) * 10)} kcal</b> y <b>${fmt(n.protein)} g de proteína</b>. Cambia cada día; puedes repetir el que más te guste.</p>
      ${m.meals.map((x) => `<details class="meal">
        <summary><span class="meal-ic">${x.icon}</span><span class="meal-t"><small>${x.label}</small>${esc(x.name)}</span><span class="meal-k">${fmt(Math.round(x.k / 10) * 10)} kcal<small>${Math.round(x.p)} g prot.</small></span></summary>
        <ul class="list small">${x.items.map((i) => `<li><span>${esc(i.name)}</span><span><b>${i.text}</b></span></li>`).join('')}</ul>
      </details>`).join('')}
      <div class="menu-tot"><span>Total del día</span><b>${fmt(Math.round(m.k / 10) * 10)} kcal · ${Math.round(m.p)} g prot. · ${Math.round(m.c)} g hidr. · ${Math.round(m.f)} g grasa</b></div>
      ${tip || ptip ? `<p class="small warn-line">💡 ${[tip, ptip].filter(Boolean).join(' ')}</p>` : ''}
      <p class="muted small">Pesos de arroz, pasta, legumbres y carnes: ya cocinados. Puedes cambiar un alimento por otro parecido (pollo por pavo, arroz por papa…). Verduras: todas las que quieras.</p>
    </div>`;
  }

  // ---------- Fotos de progreso (se guardan en el teléfono, en IndexedDB) ----------
  const PhotoDB = {
    open() {
      if (!this.p) this.p = new Promise((res, rej) => { const r = indexedDB.open('mirutina_fotos', 1); r.onupgradeneeded = () => r.result.createObjectStore('fotos', { keyPath: 'id' }); r.onsuccess = () => res(r.result); r.onerror = () => rej(r.error); });
      return this.p;
    },
    async run(mode, fn) { const db = await this.open(); return new Promise((res, rej) => { const tx = db.transaction('fotos', mode); const req = fn(tx.objectStore('fotos')); tx.oncomplete = () => res(req && req.result); tx.onerror = () => rej(tx.error); }); },
    all() { return this.run('readonly', (st) => st.getAll()); },
    put(x) { return this.run('readwrite', (st) => st.put(x)); },
    del(id) { return this.run('readwrite', (st) => st.delete(id)); },
    clear() { return this.run('readwrite', (st) => st.clear()); },
  };
  let photos = [];
  const loadPhotos = () => PhotoDB.all().then((list) => { photos = (list || []).sort((a, b) => a.date.localeCompare(b.date) || a.id - b.id); if (state.tab === 'progreso') render(); }).catch(() => {});
  loadPhotos();
  const POSES = [['frente', 'Frente'], ['lado', 'Lado'], ['espalda', 'Espalda']];
  const weightAt = (date) => { let w = null; state.weights.forEach((x) => { if (x.date <= date) w = x.kg; }); return w; };

  function shrinkImage(file) {
    return new Promise((res, rej) => {
      const url = URL.createObjectURL(file), img = new Image();
      img.onload = () => {
        const max = 1080, sc = Math.min(1, max / Math.max(img.naturalWidth, img.naturalHeight));
        const c = document.createElement('canvas'); c.width = Math.round(img.naturalWidth * sc); c.height = Math.round(img.naturalHeight * sc);
        c.getContext('2d').drawImage(img, 0, 0, c.width, c.height);
        URL.revokeObjectURL(url); res(c.toDataURL('image/jpeg', 0.8));
      };
      img.onerror = () => { URL.revokeObjectURL(url); rej(new Error('img')); };
      img.src = url;
    });
  }

  function photosCard() {
    const pose = state.photoPose || 'frente';
    const list = photos.filter((x) => x.pose === pose);
    const cmp = state.photoCmp && state.photoCmp[pose] ? state.photoCmp[pose] : [];
    const a = list.find((x) => x.id === cmp[0]) || list[0], b = list.find((x) => x.id === cmp[1]) || list[list.length - 1];
    const opt = (sel) => list.map((x) => `<option value="${x.id}" ${x === sel ? 'selected' : ''}>${fmtDate(x.date)}</option>`).join('');
    const side = (x, which) => { const w = weightAt(x.date); return `<figure><img src="${x.data}" alt="Foto del ${fmtDate(x.date)}" data-action="photo-open" data-id="${x.id}"><figcaption><select data-action="photo-cmp" data-which="${which}" aria-label="${which ? 'Después' : 'Antes'}">${opt(x)}</select>${w ? `<small>${fmt(w, 1)} kg</small>` : ''}</figcaption></figure>`; };
    let cmpHtml = '';
    if (list.length >= 2 && a && b) {
      const days = Math.round((new Date(b.date) - new Date(a.date)) / 86400000), wa = weightAt(a.date), wb = weightAt(b.date);
      cmpHtml = `<div class="ph-cmp">${side(a, 0)}${side(b, 1)}</div>
        <p class="small center muted">${days > 0 ? `${days} días de diferencia` : 'Mismo día'}${wa && wb && wa !== wb ? ` · ${wb > wa ? '+' : ''}${fmt(wb - wa, 1)} kg` : ''}</p>`;
    }
    return `<div class="card photos">
      <div class="seg pose-seg">${POSES.map(([v, l]) => `<button class="${v === pose ? 'on' : ''}" data-action="photo-pose" data-pose="${v}">${l}${photos.some((x) => x.pose === v) ? ` <small>${photos.filter((x) => x.pose === v).length}</small>` : ''}</button>`).join('')}</div>
      ${cmpHtml || (list.length === 1 ? `<div class="ph-cmp one">${side(list[0], 0)}</div><p class="small center muted">Añade otra foto dentro de 2–4 semanas para compararlas.</p>` : '<p class="muted small" style="margin:6px 0 10px">Aún no tienes fotos de este ángulo. Una foto cada 2–4 semanas muestra cambios que la báscula no ve.</p>')}
      <label class="btn">📷 Añadir foto (${POSES.find((x) => x[0] === pose)[1].toLowerCase()})<input type="file" accept="image/*" data-action="photo-add" hidden></label>
      ${list.length > 2 ? `<div class="ph-grid">${[...list].reverse().map((x) => `<img src="${x.data}" alt="Foto del ${fmtDate(x.date)}" data-action="photo-open" data-id="${x.id}" loading="lazy">`).join('')}</div>` : ''}
      <p class="muted small" style="margin-top:10px">Consejo: misma luz, misma hora (por la mañana), misma ropa y misma distancia. Las fotos se quedan solo en tu teléfono y se incluyen en la copia de seguridad.</p>
    </div>`;
  }
  function openPhoto(id) {
    const x = photos.find((p) => p.id === id); if (!x) return;
    const w = weightAt(x.date), v = document.createElement('div');
    v.className = 'photo-view'; v.innerHTML = `<img src="${x.data}" alt=""><div class="pv-bar"><span>${fmtDate(x.date)} · ${POSES.find((q) => q[0] === x.pose)[1]}${w ? ` · ${fmt(w, 1)} kg` : ''}</span><button class="linkbtn" data-action="photo-del" data-id="${x.id}">🗑️ Borrar</button><button class="btn" data-action="photo-close">Cerrar</button></div>`;
    document.body.appendChild(v);
  }

  // ---------- Copia de seguridad ----------
  function backupCard() {
    const lb = state.lastBackup;
    return `<div class="card backup">
      <h3>💾 Copia de seguridad</h3>
      <p class="small">Tus datos (perfil, entrenamientos, pesos, medidas y fotos) se guardan <b>solo en este teléfono</b>. Si lo cambias o se borran los datos del navegador, se pierden.</p>
      <p class="small">Guarda una copia en <b>Google Drive</b>, en tu correo o envíatela por <b>WhatsApp</b>. Para recuperarla, abre la app en el teléfono nuevo y toca <b>Restaurar copia</b>.</p>
      <p class="small ${lb ? 'ok-line' : 'warn-line'}">${lb ? `✓ Última copia: ${fmtDate(tsIso(lb))}` : '⚠️ Aún no has hecho ninguna copia.'}</p>
      <button class="btn" data-action="export">💾 Guardar copia</button>
      <label class="btn secondary" style="text-align:center">📂 Restaurar copia<input type="file" accept=".json,application/json,text/plain" data-action="import" hidden></label>
    </div>`;
  }
  function backupReminder() {
    const lb = state.lastBackup || 0, days = lb ? daysSince(lb) : null;
    if (state.history.length < 3 || (days !== null && days < 30) || (state.backupSnooze && daysSince(state.backupSnooze) < 14)) return '';
    return `<div class="card notice">
      <h3>💾 Haz una copia de seguridad</h3>
      <p class="small">${lb ? `Tu última copia es de hace ${days} días.` : `Llevas ${state.history.length} entrenamientos registrados y aún no tienes copia.`} Si cambias de teléfono o se borran los datos, la necesitarás para no perder tu progreso.</p>
      <div class="row-btns"><button class="btn" data-action="export">💾 Guardar copia</button><button class="btn secondary" data-action="backup-later">Más tarde</button></div>
    </div>`;
  }
  async function exportBackup() {
    const data = { app: 'mi-rutina', version: 2, created: new Date().toISOString(), state, photos };
    const name = `mi-rutina-copia-${today()}.json`, json = JSON.stringify(data);
    const file = new File([json], name, { type: 'application/json' });
    let ok = false;
    if (navigator.canShare && navigator.canShare({ files: [file] })) {
      try { await navigator.share({ files: [file], title: 'Copia de Mi Rutina' }); ok = true; } catch (err) { if (err && err.name === 'AbortError') return; }
    }
    if (!ok) {
      const url = URL.createObjectURL(file);
      const link = Object.assign(document.createElement('a'), { href: url, download: name });
      document.body.appendChild(link); link.click(); link.remove(); setTimeout(() => URL.revokeObjectURL(url), 2000);
    }
    state.lastBackup = Date.now(); state.backupSnooze = null; save();
    toast('💾 Copia guardada'); render();
  }
  async function importBackup(file) {
    let data;
    try { data = JSON.parse(await file.text()); } catch { return toast('El archivo no es una copia válida'); }
    const st = data && data.app === 'mi-rutina' ? data.state : data;
    if (!st || typeof st !== 'object' || !('profile' in st)) return toast('El archivo no es una copia válida');
    const ph = (data.app === 'mi-rutina' && Array.isArray(data.photos)) ? data.photos : null;
    const when = data.created ? fmtDate(data.created.slice(0, 10)) : null;
    if (!confirm(`¿Restaurar esta copia${when ? ` del ${when}` : ''}? Tiene ${(st.history || []).length} entrenamientos${ph ? ` y ${ph.length} fotos` : ''}. Reemplazará los datos actuales de este teléfono.`)) return;
    state = Object.assign(defaults(), st); state.lastBackup = state.lastBackup || Date.now(); save();
    if (ph) { try { await PhotoDB.clear(); for (const x of ph) await PhotoDB.put(x); } catch { toast('No se pudieron restaurar las fotos'); } }
    await loadPhotos();
    toast('✅ Copia restaurada'); setTab(state.profile ? 'rutina' : 'perfil');
  }
  if (navigator.storage && navigator.storage.persist) navigator.storage.persist().catch(() => {});

  // ---------- Progreso ----------
  function logWeight(kg, notify = true) {
    if (!kg) return;
    const d = today();
    const existing = state.weights.find((w) => w.date === d);
    if (existing) existing.kg = kg; else state.weights.push({ date: d, kg });
    state.weights.sort((a, b) => a.date.localeCompare(b.date));
    if (state.profile) state.profile.peso = kg;
    save();
    if (notify) toast('Peso registrado. Tus calorías se han recalculado.');
  }

  function renderProgreso() {
    const w = state.weights;
    const first = w[0], last = w[w.length - 1];
    const diff = first && last ? last.kg - first.kg : 0;
    const since = (days) => state.history.filter((h) => (Date.now() - new Date(h.date + 'T12:00:00')) / 86400000 <= days).length;
    const perWeek = state.profile ? state.profile.dias : 0;

    $('#tab-progreso').innerHTML = `
      ${backupReminder()}
      ${calendarCard()}
      ${weekCard()}

      <div class="card">
        <h3>Registrar peso de hoy</h3>
        <form id="weight-form" class="inline">
          <input type="number" inputmode="decimal" step="0.1" min="30" max="300" name="kg" placeholder="kg" value="${last ? last.kg : ''}" required aria-label="Peso en kg">
          <button class="btn" type="submit">Guardar</button>
        </form>
        <p class="muted small" style="margin-top:8px">Pésate en ayunas, después de ir al baño. Fíjate en la tendencia de varias semanas, no en un día suelto: el peso varía 1–2 kg por agua y comida.</p>
      </div>

      <div class="stats">
        <div class="stat"><div class="k">Sesiones (7 días)</div><div class="v">${since(7)}<small> / ${perWeek}</small></div></div>
        <div class="stat"><div class="k">Sesiones (30 días)</div><div class="v">${since(30)}</div></div>
        <div class="stat"><div class="k">Peso actual</div><div class="v">${last ? fmt(last.kg, 1) : '—'} <small>kg</small></div></div>
        <div class="stat"><div class="k">Cambio total</div><div class="v ${diff > 0 ? 'up' : diff < 0 ? 'down' : ''}">${w.length > 1 ? (diff > 0 ? '+' : '') + fmt(diff, 1) : '—'} <small>kg</small></div></div>
      </div>

      <h2>💪 Tu fuerza</h2>
      ${strengthSection()}

      ${w.length > 1 ? `<h2>Peso corporal</h2><div class="card">${lineChart(w.map((x) => ({ x: new Date(x.date + 'T12:00:00').getTime(), y: x.kg })), 'kg', 'Peso corporal')}</div>` : ''}

      <h2>📏 Medidas</h2>
      ${measuresCard()}

      <h2>📸 Fotos de progreso</h2>
      ${photosCard()}

      <h2>🏅 Medallas</h2>
      ${medalsCard()}

      <h2>Historial de peso</h2>
      <div class="card">${w.length ? `<ul class="list">${[...w].reverse().slice(0, 20).map((x, i, arr) => {
        const prev = arr[i + 1]; const d = prev ? x.kg - prev.kg : null;
        return `<li><span>${fmtDate(x.date)}</span><span>${fmt(x.kg, 1)} kg ${d != null && d !== 0 ? `<small class="${d > 0 ? 'up' : 'down'}">(${d > 0 ? '+' : ''}${fmt(d, 1)})</small>` : ''}</span></li>`;
      }).join('')}</ul>` : '<p class="muted">Aún no hay registros.</p>'}</div>

      <h2>Sesiones completadas</h2>
      <div class="card">${state.history.length ? `<ul class="list">${[...state.history].reverse().slice(0, 15).map((h) => `<li><span>${fmtDate(h.date)}</span><span class="muted">${esc(h.name)} · ${h.sets ? `${h.sets} series${h.min ? ` · ${h.min} min` : ''}` : `${h.done}/${h.total}`}${h.week ? ` · C${h.block + 1}S${h.week}` : ''}</span></li>`).join('')}</ul>` : '<p class="muted">Cuando termines tu primera sesión aparecerá aquí.</p>'}</div>

      <h2>Tus datos</h2>
      ${backupCard()}
      <div class="card"><button class="btn danger" data-action="reset">Borrar todos mis datos</button></div>`;
  }

  // ---------- Registro de series, sugerencias y modo "Entrenar" ----------
  // state.log[ejercicio] = [{ ts, date, sets: [{ kg, reps }] }]   (solo series hechas)
  // state.session = { day, startTs, idx, sets: { hueco: [{ kg, reps, done }] } }  (entrenamiento en curso)
  // Cómo se anota el peso: mancuernas = peso de cada una; barra o máquina = total
  const loadHint = (x) => (x.eq === 'mancuernas' ? 'Anota el peso de <b>cada mancuerna</b> (si usas dos de 10 kg, pon 10).'
    : x.eq === 'barra' || x.eq === 'paralelas' ? 'Solo si llevas <b>peso extra</b> (cinturón o mochila con lastre). Con tu peso corporal, déjalo vacío.'
    : 'Anota el peso <b>total</b>: barra + discos, o lo que marque la máquina.');
  const kindOf = (e) => (e.pattern === 'metabolico' ? 'rounds' : / s$/.test(e.reps) ? 'time' : 'reps');
  const hasLoad = (e) => e.ex.eq !== 'corporal' && kindOf(e) !== 'rounds';
  const repRange = (reps) => { const m = String(reps).match(/(\d+)(?:–(\d+))?/); return m ? [Number(m[1]), Number(m[2] || m[1])] : [0, 0]; };
  const e1rm = (kg, reps) => (kg > 0 && reps > 0 ? kg * (1 + (reps > 1 ? Math.min(reps, 12) / 30 : 0)) : 0);
  const kgFmt = (n) => fmt(n, n % 1 ? 1 : 0);
  const roundTo = (v, step) => Math.max(step, Math.round(v / step) * step);
  const setsText = (s, kind) => s.map((x) => (x.kg ? `${kgFmt(x.kg)}×${x.reps}` : `${x.reps}${kind === 'time' ? ' s' : ''}`)).join(' · ');

  function increment(e, kg) {
    if (e.ex.eq === 'mancuernas') return kg < 10 ? 1 : 2;
    if (['sentadilla', 'bisagra'].includes(e.pattern) && kg >= 60) return 5;
    return 2.5;
  }

  // Doble progresión: primero más repeticiones, cuando llegas al tope del rango en todas las series, más peso.
  function suggest(e, deload) {
    const kind = kindOf(e), load = hasLoad(e);
    const [lo, hi] = repRange(e.reps);
    const hist = state.log[e.ex.id] || [];
    const last = hist[hist.length - 1];
    const goal = kind === 'reps' ? hi : lo;
    if (kind === 'rounds') return { kg: '', reps: '', text: `Haz ${e.sets} rondas de ${e.reps}. Marca cada ronda al terminarla.` };
    if (!last) {
      const kg = state.loads[e.ex.id] ?? '';
      return {
        kg, reps: goal,
        text: load
          ? `${kg ? `Último peso anotado: ${kgFmt(kg)} kg. ` : 'Primera vez: '}elige un peso con el que hagas ${e.reps}${kind === 'time' ? '' : ' repeticiones'} y te queden unas ${e.rir ?? 2} en reserva.`
          : `Primera vez: anota ${kind === 'time' ? 'cuántos segundos aguantas' : 'cuántas repeticiones haces'} en cada serie.`,
      };
    }
    const lastTxt = `La última vez (${fmtDate(last.date)}): ${setsText(last.sets, kind)}.`;
    if (!load) {
      const total = last.sets.reduce((a, s) => a + s.reps, 0);
      return { kg: '', reps: Math.max(goal, Math.round(total / last.sets.length)), text: `${lastTxt} ${kind === 'time' ? 'Intenta aguantar un poco más' : `Intenta superar el total de ${total} repeticiones`}.` };
    }
    const work = Math.max(...last.sets.map((s) => s.kg || 0));
    if (!work) return { kg: '', reps: goal, text: `${lastTxt} Anota el peso que uses hoy.` };
    const atWork = last.sets.filter((s) => s.kg === work);
    const step = e.ex.eq === 'mancuernas' ? 1 : 2.5;
    const gap = last.ts ? daysSince(last.ts) : 0;
    if (gap > 14) {
      const kg = roundTo(work * (gap > 28 ? 0.8 : 0.9), step);
      return { kg, reps: lo, text: `${lastTxt} Llevas <b>${gap} días</b> sin hacer este ejercicio: <b>empieza con ${kgFmt(kg)} kg</b> y sube en las próximas sesiones si te sientes bien.` };
    }
    if (deload) {
      const kg = roundTo(work * 0.9, step);
      return { kg, reps: lo, text: `${lastTxt} Semana de descarga: baja a unos ${kgFmt(kg)} kg y termina cada serie con energía de sobra.` };
    }
    if (kind === 'reps' && atWork.length >= Math.min(e.sets, last.sets.length) && atWork.every((s) => s.reps >= hi)) {
      const kg = work + increment(e, work);
      return { kg, reps: lo, text: `${lastTxt} Llegaste a ${hi} en todas las series: <b>sube a ${kgFmt(kg)} kg</b> (empieza por ${lo} repeticiones).`, up: true };
    }
    if (kind === 'reps' && atWork.filter((s) => s.reps < lo).length > atWork.length / 2) {
      const prev = hist[hist.length - 2];
      const prevLow = prev && Math.max(...prev.sets.map((s) => s.kg || 0)) === work && prev.sets.filter((s) => s.reps < lo).length > prev.sets.length / 2;
      if (prevLow) {
        const kg = roundTo(work * 0.9, step);
        return { kg, reps: lo, text: `${lastTxt} Dos sesiones sin llegar a ${lo}: <b>baja a ${kgFmt(kg)} kg</b> y vuelve a subir poco a poco.` };
      }
      return { kg: work, reps: lo, text: `${lastTxt} Mantén ${kgFmt(work)} kg e intenta llegar a ${lo} repeticiones en cada serie.` };
    }
    const best = Math.max(...atWork.map((s) => s.reps));
    return { kg: work, reps: Math.min(hi, best + (kind === 'reps' ? 1 : 0)), text: `${lastTxt} Mantén <b>${kgFmt(work)} kg</b> y suma una repetición por serie hasta llegar a ${hi}${kind === 'time' ? ' s' : ''}.` };
  }

  // ---------- Calculadora de discos (ejercicios con barra) ----------
  const isBarbell = (x) => x.eq === 'gym' && /\bbarra\b/.test(x.n) && !/barra baja|dominad/i.test(x.n);
  const PLATES = [25, 20, 15, 10, 5, 2.5, 1.25];
  function platesHtml(kg) {
    const bar = state.barKg || 20;
    const barBtn = `<button class="bar-btn" data-action="bar-kg">barra de ${bar} kg ▾</button>`;
    kg = Number(kg);
    if (!(kg > 0)) return `<span>🏋️ Anota el peso total y te digo qué discos poner en cada lado.</span> ${barBtn}`;
    if (kg <= bar) return `<span>🏋️ ${kgFmt(kg)} kg: ${kg === bar ? 'solo la barra, sin discos' : 'menos que la barra sola'}.</span> ${barBtn}`;
    let side = (kg - bar) / 2; const out = [];
    PLATES.forEach((pl) => { while (side >= pl - 1e-9) { out.push(pl); side -= pl; } });
    const rest = Math.round(side * 2 * 100) / 100;
    const chips = out.map((pl) => `<i class="pl p${String(pl).replace('.', '_')}">${String(pl).replace('.', ',')}</i>`).join('');
    return `<span>🏋️ Para <b>${kgFmt(kg)} kg</b>, en <b>cada lado</b>:</span><div class="pl-row">${chips}</div>${rest > 0 ? `<span class="muted small">Sobran ${kgFmt(rest)} kg que no salen con discos normales: usa ${kgFmt(kg - rest)} kg.</span>` : ''} ${barBtn}`;
  }

  function lastLine(x) {
    const h = state.log[x.id];
    if (!h || !h.length) return '';
    const l = h[h.length - 1];
    return `<p class="last-line">🕘 Última vez: ${setsText(l.sets, '')}</p>`;
  }

  // --- Sesión guiada ---
  let wkClock = null, wakeLock = null;
  const sessionPlan = () => getPlan(getCycle());
  function sessionSets(e) {
    const s = state.session;
    if (!s.sets[e.slot]) {
      const sug = suggest(e, sessionPlan().phase.deload);
      s.sets[e.slot] = Array.from({ length: e.sets }, () => ({ kg: sug.kg, reps: sug.reps, done: false }));
    }
    return s.sets[e.slot];
  }
  function sessionCount(day) {
    const s = state.session;
    let done = 0, total = 0;
    day.exercises.forEach((e) => { total += e.sets; done += (s && s.sets[e.slot] ? s.sets[e.slot].filter((x) => x.done).length : 0); });
    return { done, total };
  }

  async function keepAwake(on) {
    try {
      if (on && 'wakeLock' in navigator && document.visibilityState === 'visible') wakeLock = await navigator.wakeLock.request('screen');
      if (!on && wakeLock) { wakeLock.release(); wakeLock = null; }
    } catch { /* no disponible */ }
  }
  document.addEventListener('visibilitychange', () => { if (state.session && document.body.classList.contains('in-workout')) keepAwake(true); });

  function openWorkout() {
    let root = $('#workout');
    if (!root) { root = document.createElement('section'); root.id = 'workout'; root.className = 'workout'; document.body.appendChild(root); }
    document.body.classList.add('in-workout');
    keepAwake(true);
    clearInterval(wkClock);
    wkClock = setInterval(() => { const c = $('#wk-clock'); if (c && state.session) c.textContent = clockText(Date.now() - state.session.startTs); }, 1000);
    renderWorkout();
  }
  function closeWorkout() {
    document.body.classList.remove('in-workout');
    const root = $('#workout'); if (root) root.remove();
    clearInterval(wkClock); keepAwake(false);
    render();
  }
  const clockText = (ms) => { const m = Math.floor(ms / 60000); return m >= 60 ? `${Math.floor(m / 60)} h ${m % 60} min` : `${m}:${String(Math.floor(ms / 1000) % 60).padStart(2, '0')}`; };

  function renderWorkout(scrollTop = true) {
    const s = state.session, plan = sessionPlan(), day = plan.days[s.day];
    if (!day) { state.session = null; save(); return closeWorkout(); }
    s.idx = Math.min(Math.max(0, s.idx), day.exercises.length - 1);
    const e = day.exercises[s.idx], x = e.ex, kind = kindOf(e), load = hasLoad(e);
    const sets = sessionSets(e), sug = suggest(e, plan.phase.deload);
    const cnt = sessionCount(day);
    const partner = e.group ? day.exercises.find((o) => o !== e && o.group && o.group[0] === e.group[0]) : null;
    const last = s.idx === day.exercises.length - 1;
    const unit = kind === 'time' ? 'seg' : 'reps';
    $('#workout').innerHTML = `
      <div class="wk-top">
        <button class="wk-x" data-action="wk-exit" aria-label="Salir (se guarda el progreso)">✕</button>
        <div class="wk-prog">
          <div class="small"><b>Ejercicio ${s.idx + 1} de ${day.exercises.length}</b> · ${cnt.done}/${cnt.total} series</div>
          <div class="wk-bar"><i style="width:${Math.round((cnt.done / cnt.total) * 100)}%"></i></div>
        </div>
        <span class="wk-clock" id="wk-clock">${clockText(Date.now() - s.startTs)}</span>
      </div>
      <div class="wk-body">
        ${e.role === 'principal' ? '<span class="badge star">⭐ Ejercicio principal</span>' : ''}${e.group ? `<span class="badge ss">Superserie ${e.group}</span>` : ''}
        <h2 class="wk-name">${esc(x.n)}</h2>
        <div class="mchips">${x.m.split(', ').map((m) => `<span class="mchip">${esc(m.charAt(0).toUpperCase() + m.slice(1))}</span>`).join('')}</div>
        ${exerciseMedia(x, e.pattern)}
        <div class="scheme">
          <span><b>${e.sets}</b> ${e.unit}</span><span><b>${esc(e.reps)}</b>${kind === 'reps' ? ' reps' : ''}</span>
          ${e.rest === '—' || e.rest.startsWith('sin') ? '' : `<span>Descanso <b>${e.rest}</b></span>`}${e.rir != null ? `<span>RIR <b>${e.rir}</b></span>` : ''}
        </div>
        ${partner ? `<p class="note-ss">🔁 Superserie: haz una serie de este y pasa a <b>${esc(partner.ex.n)}</b> sin descansar; descansa después de los dos.</p>` : ''}
        <div class="sug ${sug.up ? 'up' : ''}">💡 ${sug.text}</div>
        ${load ? `<p class="muted small load-hint">⚖️ ${loadHint(x)}</p>` : ''}
        <div class="sets">
          ${sets.map((st, i) => `
            <div class="set-row ${st.done ? 'done' : ''}">
              <span class="set-n">${kind === 'rounds' ? 'Ronda' : 'Serie'} ${i + 1}</span>
              ${load ? `<label class="set-in"><input type="number" inputmode="decimal" step="0.5" min="0" data-wk="kg" data-i="${i}" value="${st.kg === '' ? '' : st.kg}" placeholder="—" aria-label="Kilos serie ${i + 1}${x.eq === 'mancuernas' ? ' (cada mancuerna)' : ''}"><small>${x.eq === 'mancuernas' ? 'kg c/u' : 'kg'}</small></label>` : ''}
              ${kind === 'rounds' ? `<span class="muted small set-fill">${esc(e.reps)}</span>` : `<label class="set-in"><input type="number" inputmode="numeric" step="1" min="0" data-wk="reps" data-i="${i}" value="${st.reps === '' ? '' : st.reps}" placeholder="—" aria-label="${unit} serie ${i + 1}"><small>${unit}</small></label>`}
              <button class="set-ok" data-action="wk-set" data-i="${i}" aria-label="${st.done ? 'Desmarcar' : 'Marcar'} serie ${i + 1}">${st.done ? '✓' : '○'}</button>
            </div>`).join('')}
          <button class="wk-add" data-action="wk-addset">+ Añadir serie</button>
        </div>
        ${isBarbell(x) ? `<div class="plates" id="plates">${platesHtml((sets.find((q) => !q.done) || sets[sets.length - 1] || {}).kg)}</div>` : ''}
        <details>
          <summary>Cómo hacerlo</summary>
          <ol>${x.how.map((t) => `<li>${esc(t)}</li>`).join('')}</ol>
          <p class="err">⚠️ <b>Error común:</b> ${esc(x.err)}</p>
        </details>
      </div>
      <div class="wk-nav">
        <button data-action="wk-prev" ${s.idx === 0 ? 'disabled' : ''}>◀ Anterior</button>
        ${last ? '<button class="primary" data-action="wk-finish">🏁 Terminar</button>' : `<button class="primary" data-action="wk-next">Siguiente ▶</button>`}
      </div>`;
    if (scrollTop) $('#workout').scrollTop = 0;
  }

  function startWorkout() {
    const s = state.session;
    if (s && s.day !== state.day) {
      if (!confirm(`Tienes un entrenamiento sin terminar del Día ${s.day + 1}. ¿Descartarlo y empezar el Día ${state.day + 1}?`)) { state.day = s.day; save(); return openWorkout(); }
      state.session = null;
    }
    if (!state.session) state.session = { day: state.day, startTs: Date.now(), idx: 0, sets: {} };
    save(); openWorkout();
  }

  function onSetToggle(i) {
    const s = state.session, plan = sessionPlan(), day = plan.days[s.day];
    const e = day.exercises[s.idx], sets = sessionSets(e), st = sets[i];
    const kind = kindOf(e);
    if (st.done) { st.done = false; save(); return renderWorkout(false); }
    if (kind !== 'rounds' && !(Number(st.reps) > 0)) return toast(kind === 'time' ? 'Anota los segundos' : 'Anota las repeticiones');
    if (hasLoad(e) && st.kg === '') return toast('Anota el peso (pon 0 si fue sin peso)');
    st.done = true; s.lastTs = Date.now(); buzz(18);
    if (hasLoad(e) && Number(st.kg) > 0) state.loads[e.ex.id] = Number(st.kg);
    const allDone = sets.every((x) => x.done);
    if (allDone) { const d = new Set(state.done[s.day] || []); d.add(e.slot); state.done[s.day] = [...d]; }
    const partnerIdx = e.group ? day.exercises.findIndex((o) => o !== e && o.group && o.group[0] === e.group[0]) : -1;
    const pending = (idx) => idx >= 0 && sessionSets(day.exercises[idx]).some((x) => !x.done);
    if (e.group && e.group.endsWith('1') && pending(partnerIdx)) {
      s.idx = partnerIdx; toast(`Sin descanso → ${day.exercises[partnerIdx].ex.n}`);
    } else {
      if (e.restSec && !(allDone && s.idx === day.exercises.length - 1)) startTimer(e.restSec);
      if (e.group && e.group.endsWith('2') && pending(partnerIdx)) s.idx = partnerIdx;
      else if (allDone) {
        const next = day.exercises.findIndex((o, k) => k > s.idx && sessionSets(o).some((x) => !x.done));
        if (next >= 0) { s.idx = next; toast(`Siguiente: ${day.exercises[next].ex.n}`); } else toast('¡Última serie hecha! Toca 🏁 Terminar');
      }
    }
    save(); renderWorkout(allDone || s.idx !== day.exercises.indexOf(e));
  }

  function finishWorkout() {
    const s = state.session, before = getCycle(), plan = getPlan(before), day = plan.days[s.day];
    const cnt = sessionCount(day);
    if (cnt.done === 0 && !confirm('No has marcado ninguna serie. ¿Terminar igualmente?')) return;
    const old = (s.lastTs || s.startTs) < dayStart();
    const ts = old ? Math.max(s.lastTs || 0, s.startTs) : Date.now(), date = tsIso(ts), prs = [];
    let volume = 0;
    day.exercises.forEach((e) => {
      const done = (s.sets[e.slot] || []).filter((x) => x.done).map((x) => ({ kg: hasLoad(e) ? Number(x.kg) || 0 : 0, reps: Number(x.reps) || 0 }));
      if (!done.length) return;
      const hist = state.log[e.ex.id] || (state.log[e.ex.id] = []);
      if (kindOf(e) === 'reps' && hasLoad(e) && hist.length) {
        const prevKg = Math.max(...hist.flatMap((h) => h.sets.map((x) => x.kg || 0)));
        const prev1 = Math.max(...hist.flatMap((h) => h.sets.map((x) => e1rm(x.kg, x.reps))));
        const kg = Math.max(...done.map((x) => x.kg)), r1 = Math.max(...done.map((x) => e1rm(x.kg, x.reps)));
        if (kg > prevKg) prs.push(`${e.ex.n}: nuevo peso máximo, ${kgFmt(kg)} kg`);
        else if (r1 > prev1 + 0.01) prs.push(`${e.ex.n}: mejor marca (1RM estimado ${kgFmt(Math.round(r1 * 2) / 2)} kg)`);
      }
      hist.push({ ts, date, sets: done });
      volume += done.reduce((a, x) => a + x.kg * x.reps, 0);
    });
    const doneSlots = day.exercises.filter((e) => (s.sets[e.slot] || []).some((x) => x.done)).length;
    state.history.push({ date, ts, name: day.name, done: doneSlots, total: day.exercises.length, week: before.week, block: before.block, sets: cnt.done, volume: Math.round(volume), min: Math.round((ts - s.startTs) / 60000) });
    state.done[s.day] = [];
    state.day = (s.day + 1) % plan.days.length;
    state.session = null;
    save();
    const after = getCycle();
    const cycleMsg = after.block !== before.block ? `🎉 ¡Ciclo ${before.block + 1} completado! Tus ejercicios han cambiado.` : after.week !== before.week ? `✅ ¡Semana ${before.week} completada!` : '';
    $('#timer').classList.add('hidden'); clearInterval(timerInt);
    $('#workout').innerHTML = `
      <div class="wk-done">
        <div class="wk-trophy">🏆</div>
        <h2>¡Entrenamiento terminado!</h2>
        <p class="muted">${esc(day.name)}</p>
        <div class="stats">
          <div class="stat"><div class="k">Duración</div><div class="v">${Math.max(1, Math.round((ts - s.startTs) / 60000))} <small>min</small></div></div>
          <div class="stat"><div class="k">Series</div><div class="v">${cnt.done}<small> / ${cnt.total}</small></div></div>
          ${volume ? `<div class="stat big"><div class="k">Peso total movido</div><div class="v">${fmt(Math.round(volume))} <small>kg</small></div><div class="k">Suma de kilos × repeticiones de todas las series</div></div>` : ''}
        </div>
        ${prs.length ? `<div class="card prs"><h3>🔥 Récords de hoy</h3><ul>${prs.map((p) => `<li>${esc(p)}</li>`).join('')}</ul></div>` : ''}
        ${cycleMsg ? `<p class="center">${cycleMsg}</p>` : ''}
        <div class="card" style="text-align:left">
          <details>
            <summary><strong>🧘 Ahora, la vuelta a la calma · unos 5 min</strong></summary>
            ${routineSteps(plan.cooldown, day.type)}
          </details>
        </div>
        <button class="btn" data-action="wk-close">Listo</button>
        <button class="btn secondary" data-action="wk-progress">📈 Ver mi progreso</button>
      </div>`;
    $('#workout').scrollTop = 0;
    keepAwake(false);
    confetti(prs.length ? 90 : 50); buzz([30, 60, 30]);
  }

  function confetti(n) {
    if (matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    const box = document.createElement('div'); box.className = 'confetti';
    const cols = ['#0f766e', '#14b8a6', '#22d3ee', '#34d399', '#fbbf24', '#fb7185'];
    for (let i = 0; i < n; i++) {
      const c = document.createElement('i');
      c.style.cssText = `left:${Math.random() * 100}%;background:${cols[i % cols.length]};--dx:${(Math.random() - 0.5) * 160}px;--r:${Math.random() * 720 - 360}deg;animation-duration:${1.8 + Math.random() * 1.6}s;animation-delay:${Math.random() * 0.4}s;width:${6 + Math.random() * 5}px`;
      box.appendChild(c);
    }
    document.body.appendChild(box);
    setTimeout(() => box.remove(), 4200);
  }

  // ---------- Gráficas ----------
  // Una sola serie: línea de 2 px en el color principal, puntos con borde del fondo, cuadrícula suave
  // y el último valor rotulado. Al tocar se muestra el valor del punto más cercano.
  function lineChart(pts, unit, label) {
    if (pts.length < 2) return `<p class="muted small">Necesitas al menos 2 registros para ver la gráfica.</p>`;
    const W = 340, H = 180, L = 38, R = 14, T = 16, B = 26;
    const ys = pts.map((p) => p.y);
    let y0 = Math.min(...ys), y1 = Math.max(...ys);
    const pad = (y1 - y0) * 0.15 || Math.max(1, y1 * 0.05);
    y0 -= pad; y1 += pad;
    const stepRaw = (y1 - y0) / 3, mag = 10 ** Math.floor(Math.log10(stepRaw));
    const step = [1, 2, 2.5, 5, 10].map((k) => k * mag).find((k) => k >= stepRaw);
    y0 = Math.floor(y0 / step) * step; y1 = Math.ceil(y1 / step) * step;
    const x0 = pts[0].x, x1 = pts[pts.length - 1].x || x0 + 1;
    const X = (v) => L + ((v - x0) / (x1 - x0 || 1)) * (W - L - R);
    const Y = (v) => T + (1 - (v - y0) / (y1 - y0)) * (H - T - B);
    const ticks = []; for (let v = y0; v <= y1 + step / 2; v += step) ticks.push(v);
    const d = pts.map((p, i) => `${i ? 'L' : 'M'}${X(p.x).toFixed(1)},${Y(p.y).toFixed(1)}`).join('');
    const lp = pts[pts.length - 1];
    const short = (ts) => new Date(ts).toLocaleDateString('es', { day: 'numeric', month: 'short' });
    const data = pts.map((p) => [Number(X(p.x).toFixed(1)), Number(Y(p.y).toFixed(1)), `${kgFmt(Math.round(p.y * 10) / 10)} ${unit} · ${short(p.x)}`]);
    return `<div class="chart" data-pts='${esc(JSON.stringify(data))}'>
      <svg viewBox="0 0 ${W} ${H}" role="img" aria-label="${esc(label)}: de ${kgFmt(Math.round(pts[0].y * 10) / 10)} a ${kgFmt(Math.round(lp.y * 10) / 10)} ${unit} en ${pts.length} registros">
        ${ticks.map((v) => `<line x1="${L}" x2="${W - R}" y1="${Y(v).toFixed(1)}" y2="${Y(v).toFixed(1)}" class="grid"/><text x="${L - 6}" y="${(Y(v) + 4).toFixed(1)}" class="axis" text-anchor="end">${kgFmt(Math.round(v * 10) / 10)}</text>`).join('')}
        <text x="${L}" y="${H - 6}" class="axis">${short(x0)}</text>
        <text x="${W - R}" y="${H - 6}" class="axis" text-anchor="end">${short(lp.x)}</text>
        <defs>
          <linearGradient id="cgrad" x1="0" x2="1" y1="0" y2="0"><stop offset="0" stop-color="#0f766e"/><stop offset=".55" stop-color="#14b8a6"/><stop offset="1" stop-color="#22d3ee"/></linearGradient>
          <linearGradient id="cfill" x1="0" x2="0" y1="0" y2="1"><stop offset="0" stop-color="#14b8a6" stop-opacity=".35"/><stop offset="1" stop-color="#14b8a6" stop-opacity="0"/></linearGradient>
        </defs>
        <path d="${d}L${X(lp.x).toFixed(1)},${H - B}L${X(x0).toFixed(1)},${H - B}Z" class="area"/>
        <path d="${d}" class="line" pathLength="1"/>
        ${pts.length <= 40 ? pts.map((p) => `<circle cx="${X(p.x).toFixed(1)}" cy="${Y(p.y).toFixed(1)}" r="4" class="dot"/>`).join('') : ''}
        <text x="${Math.min(X(lp.x), W - R).toFixed(1)}" y="${(Y(lp.y) - 10).toFixed(1)}" class="val" text-anchor="end">${kgFmt(Math.round(lp.y * 10) / 10)} ${unit}</text>
        <g class="hover hidden"><line class="cross" y1="${T}" y2="${H - B}"/><circle r="6" class="hdot"/></g>
      </svg>
      <div class="tip hidden"></div>
    </div>`;
  }
  function chartHover(el, clientX) {
    const pts = JSON.parse(el.dataset.pts), svg = el.querySelector('svg'), r = svg.getBoundingClientRect();
    const vx = ((clientX - r.left) / r.width) * 340;
    const p = pts.reduce((a, b) => (Math.abs(b[0] - vx) < Math.abs(a[0] - vx) ? b : a));
    const g = svg.querySelector('.hover'); g.classList.remove('hidden');
    g.querySelector('.cross').setAttribute('x1', p[0]); g.querySelector('.cross').setAttribute('x2', p[0]);
    g.querySelector('.hdot').setAttribute('cx', p[0]); g.querySelector('.hdot').setAttribute('cy', p[1]);
    const tip = el.querySelector('.tip'); tip.textContent = p[2]; tip.classList.remove('hidden');
    tip.style.left = `${Math.min(Math.max((p[0] / 340) * 100, 18), 82)}%`;
  }
  document.addEventListener('pointerdown', (ev) => { const c = ev.target.closest('.chart'); if (c) chartHover(c, ev.clientX); });
  document.addEventListener('pointermove', (ev) => { const c = ev.target.closest('.chart'); if (c && (ev.buttons || ev.pointerType === 'mouse')) chartHover(c, ev.clientX); });

  function strengthSection() {
    const ids = Object.keys(state.log).filter((k) => state.log[k].length);
    if (!ids.length) return `<div class="card"><p class="muted small">Entrena con <b>▶ Empezar entrenamiento</b> en la pestaña Rutina y anota tus series: aquí verás tus gráficas de fuerza y tus récords.</p></div>`;
    ids.sort((a, b) => state.log[b][state.log[b].length - 1].ts - state.log[a][state.log[a].length - 1].ts);
    const id = ids.includes(state.progEx) ? state.progEx : ids[0];
    const ex = EX_BY_ID[id] || { n: id, eq: 'gym' };
    const h = state.log[id];
    const loaded = h.some((s) => s.sets.some((x) => x.kg > 0));
    const timeLike = ex.time;
    let pts, unit, what;
    if (loaded) { pts = h.map((s) => ({ x: s.ts, y: Math.max(...s.sets.map((x) => e1rm(x.kg, x.reps))) })); unit = 'kg'; what = '1RM estimado'; }
    else if (timeLike) { pts = h.map((s) => ({ x: s.ts, y: Math.max(...s.sets.map((x) => x.reps)) })); unit = 's'; what = 'Mejor serie (segundos)'; }
    else { pts = h.map((s) => ({ x: s.ts, y: s.sets.reduce((a, x) => a + x.reps, 0) })); unit = 'reps'; what = 'Repeticiones totales'; }
    let best = null;
    h.forEach((s) => s.sets.forEach((x) => { if (!best || x.kg > best.kg || (x.kg === best.kg && x.reps > best.reps)) best = { ...x, date: s.date }; }));
    const top1 = Math.max(...pts.map((p) => p.y));
    return `
      <div class="card">
        <label class="small muted" for="prog-ex">Ejercicio</label>
        <select id="prog-ex" data-action="prog-ex">${ids.map((k) => `<option value="${k}" ${k === id ? 'selected' : ''}>${esc((EX_BY_ID[k] || { n: k }).n)}</option>`).join('')}</select>
        <div class="stats" style="margin-top:12px">
          ${loaded ? `<div class="stat"><div class="k">Peso máximo</div><div class="v">${kgFmt(best.kg)} <small>kg × ${best.reps}</small></div><div class="k">${fmtDate(best.date)}</div></div>
          <div class="stat"><div class="k">1RM estimado</div><div class="v">${kgFmt(Math.round(top1 * 2) / 2)} <small>kg</small></div><div class="k">Lo máximo para 1 repetición</div></div>`
          : `<div class="stat"><div class="k">Mejor marca</div><div class="v">${kgFmt(top1)} <small>${unit}</small></div></div><div class="stat"><div class="k">Sesiones</div><div class="v">${h.length}</div></div>`}
        </div>
        <h3 class="chart-title">${what}</h3>
        ${lineChart(pts, unit, `${what} en ${ex.n}`)}
        <ul class="list small" style="margin-top:8px">${[...h].reverse().slice(0, 6).map((s) => `<li><span>${fmtDate(s.date)}</span><span class="muted">${setsText(s.sets, timeLike ? 'time' : '')}</span></li>`).join('')}</ul>
        ${loaded ? '<p class="muted small" style="margin-top:8px">El 1RM estimado (fórmula de Epley) resume cada sesión en un número: sube si levantas más peso o más repeticiones con el mismo peso.</p>' : ''}
      </div>`;
  }

  // ---------- Calendario y racha ----------
  const isoOf = (d) => new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 10);
  const mondayOf = (d) => { const x = new Date(d.getFullYear(), d.getMonth(), d.getDate()); x.setDate(x.getDate() - ((x.getDay() + 6) % 7)); return x; };
  let calOffset = 0;
  function streakInfo() {
    const goal = state.profile ? state.profile.dias : 3;
    const perWeek = {};
    state.history.forEach((h) => { const k = isoOf(mondayOf(new Date(h.date + 'T12:00:00'))); perWeek[k] = (perWeek[k] || 0) + 1; });
    const thisMon = mondayOf(new Date());
    const thisWeek = perWeek[isoOf(thisMon)] || 0;
    let streak = thisWeek >= goal ? 1 : 0;
    const d = new Date(thisMon);
    for (;;) { d.setDate(d.getDate() - 7); if ((perWeek[isoOf(d)] || 0) >= goal) streak++; else break; }
    let best = 0, run = 0;
    const keys = Object.keys(perWeek).sort();
    if (keys.length) {
      const w = new Date(keys[0] + 'T12:00:00');
      while (w <= thisMon) { if ((perWeek[isoOf(w)] || 0) >= goal) { run++; best = Math.max(best, run); } else if (isoOf(w) !== isoOf(thisMon)) run = 0; w.setDate(w.getDate() + 7); }
    }
    return { streak, best: Math.max(best, streak), thisWeek, goal };
  }
  // Resumen de una semana (lunes a domingo)
  function weekStats(mon) {
    const a = mon.getTime(), b = a + 7 * 86400000, inW = (d) => { const t = new Date(d + 'T12:00:00').getTime(); return t >= a && t < b; };
    const hs = state.history.filter((h) => inW(h.date));
    let prs = 0;
    Object.values(state.log || {}).forEach((hist) => {
      let best = 0;
      hist.forEach((h) => { const m = Math.max(0, ...h.sets.map((x) => x.kg || 0)); if (inW(h.date) && best > 0 && m > best) prs++; best = Math.max(best, m); });
    });
    const ws = state.weights.filter((w) => w.date < isoOf(new Date(b)));
    const wEnd = ws.length ? ws[ws.length - 1] : null, wStart = [...ws].reverse().find((w) => new Date(w.date + 'T12:00:00').getTime() < a);
    return { n: hs.length, sets: hs.reduce((x, h) => x + (h.sets || 0), 0), vol: hs.reduce((x, h) => x + (h.volume || 0), 0), min: hs.reduce((x, h) => x + (h.min || 0), 0), prs, dw: wEnd && wStart && inW(wEnd.date) ? wEnd.kg - wStart.kg : null };
  }
  function weekCard() {
    if (!state.history.length) return '';
    const goal = state.profile ? state.profile.dias : 3, mon = mondayOf(new Date()), prev = new Date(mon); prev.setDate(prev.getDate() - 7);
    const cur = weekStats(mon), last = weekStats(prev);
    const col = (w, title) => `<div class="wk-col"><div class="k">${title}</div>
      <div class="wk-big">${w.n}<small> / ${goal} sesiones</small></div>
      <ul>
        <li><span>Series</span><b>${w.sets || '—'}</b></li>
        <li><span>Peso movido</span><b>${w.vol ? (w.vol >= 1000 ? fmt(w.vol / 1000, 1) + ' t' : fmt(w.vol) + ' kg') : '—'}</b></li>
        <li><span>Tiempo</span><b>${w.min ? (w.min >= 60 ? `${Math.floor(w.min / 60)} h ${w.min % 60} min` : `${w.min} min`) : '—'}</b></li>
        <li><span>Récords</span><b>${w.prs ? '🔥 ' + w.prs : '—'}</b></li>
        <li><span>Peso corporal</span><b>${w.dw == null ? '—' : (w.dw > 0 ? '+' : '') + fmt(w.dw, 1) + ' kg'}</b></li>
      </ul></div>`;
    const msg = last.n >= goal ? '✅ La semana pasada cumpliste todas tus sesiones. ¡Sigue así!' : last.n ? `La semana pasada hiciste ${last.n} de ${goal} sesiones. Esta semana puedes completarlas.` : '';
    return `<div class="card week-sum"><h3>📊 Resumen semanal</h3><div class="wk-cols">${col(last, 'Semana pasada')}${col(cur, 'Esta semana')}</div>${msg ? `<p class="small muted" style="margin-top:8px">${msg}</p>` : ''}</div>`;
  }

  // Medallas: se calculan con tus datos; las nuevas se celebran una vez
  function medalList() {
    const sessions = state.history.length, best = streakInfo().best;
    const vol = state.history.reduce((x, h) => x + (h.volume || 0), 0) / 1000;
    const ups = Object.values(state.log || {}).filter((h) => h.length > 1 && Math.max(...h[h.length - 1].sets.map((x) => x.kg || 0)) > Math.max(...h[0].sets.map((x) => x.kg || 0))).length;
    const cycles = state.profile ? Math.floor(getCycle().idx / 4) : 0;
    return [
      ['s1', '🎯', 'Primer entrenamiento', sessions, 1], ['s10', '💪', '10 entrenamientos', sessions, 10], ['s25', '🔥', '25 entrenamientos', sessions, 25], ['s50', '⚡', '50 entrenamientos', sessions, 50], ['s100', '👑', '100 entrenamientos', sessions, 100],
      ['w2', '📅', '2 semanas cumpliendo', best, 2], ['w4', '🗓️', '4 semanas seguidas', best, 4], ['w8', '🏆', '8 semanas seguidas', best, 8], ['w12', '💎', '12 semanas seguidas', best, 12],
      ['c1', '🔄', 'Primer ciclo completo', cycles, 1], ['c3', '🌀', '3 ciclos completos', cycles, 3],
      ['u5', '📈', 'Subiste peso en 5 ejercicios', ups, 5], ['u15', '🚀', 'Subiste peso en 15 ejercicios', ups, 15],
      ['t10', '🏋️', '10 toneladas movidas', vol, 10], ['t50', '🦾', '50 toneladas movidas', vol, 50], ['t100', '🐘', '100 toneladas movidas', vol, 100],
      ['ph', '📸', 'Primera foto de progreso', photos.length, 1], ['me', '📏', 'Primeras medidas', (state.measures || []).length, 1], ['bk', '💾', 'Primera copia de seguridad', state.lastBackup ? 1 : 0, 1],
    ].map(([id, ic, name, cur, goal]) => ({ id, ic, name, cur, goal, ok: cur >= goal }));
  }
  function checkMedals() {
    if (!state.profile) return;
    const got = medalList().filter((m) => m.ok);
    if (!state.medals) { state.medals = got.map((m) => m.id); save(); return; } // primera vez: sin celebrar las ya conseguidas
    const fresh = got.filter((m) => !state.medals.includes(m.id));
    if (!fresh.length) return;
    state.medals.push(...fresh.map((m) => m.id)); save();
    setTimeout(() => { toast(`🏅 ¡Nueva medalla! ${fresh.map((m) => m.ic + ' ' + m.name).join(' · ')}`); confetti(60); buzz(30); }, 600);
  }
  function medalsCard() {
    const list = medalList(), n = list.filter((m) => m.ok).length;
    return `<div class="card medals">
      <p class="muted small" style="margin:0 0 10px">${n} de ${list.length} conseguidas</p>
      <div class="md-grid">${list.map((m) => `<div class="md ${m.ok ? 'ok' : ''}" title="${m.name}">
        <span class="md-ic">${m.ic}</span><span class="md-n">${m.name}</span>
        ${m.ok ? '' : `<span class="md-bar"><i style="width:${Math.min(100, Math.round((m.cur / m.goal) * 100))}%"></i></span>`}
      </div>`).join('')}</div>
    </div>`;
  }

  function calendarCard() {
    const s = streakInfo();
    const now = new Date(), base = new Date(now.getFullYear(), now.getMonth() + calOffset, 1);
    const y = base.getFullYear(), m = base.getMonth(), days = new Date(y, m + 1, 0).getDate();
    const lead = (base.getDay() + 6) % 7;
    const byDate = {};
    state.history.forEach((h) => { (byDate[h.date] = byDate[h.date] || []).push(h); });
    const monthKey = `${y}-${String(m + 1).padStart(2, '0')}`;
    const monthSessions = state.history.filter((h) => h.date.startsWith(monthKey));
    const mins = monthSessions.reduce((a, h) => a + (h.min || 0), 0);
    const todayIso = today();
    const cells = [];
    for (let i = 0; i < lead; i++) cells.push('<span></span>');
    for (let d = 1; d <= days; d++) {
      const iso = `${monthKey}-${String(d).padStart(2, '0')}`;
      const n = (byDate[iso] || []).length;
      cells.push(`<span class="cd ${n ? 'on' : ''} ${iso === todayIso ? 'today' : ''}" ${n ? `title="${esc(byDate[iso].map((h) => h.name).join(', '))}"` : ''}>${d}</span>`);
    }
    const flames = Math.min(s.streak, 8);
    return `
      <div class="card streak">
        <div class="streak-top">
          <div class="flame ${s.streak ? 'lit' : ''}">🔥</div>
          <div>
            <div class="streak-n">${s.streak} ${s.streak === 1 ? 'semana' : 'semanas'}</div>
            <div class="muted small">${s.streak ? 'seguidas cumpliendo tu meta' : 'Cumple tu meta esta semana para empezar tu racha'} · récord: ${s.best}</div>
          </div>
        </div>
        <div class="week-goal">
          <div class="small"><b>Esta semana:</b> ${s.thisWeek} de ${s.goal} sesiones ${s.thisWeek >= s.goal ? '✅' : ''}</div>
          <div class="goal-dots">${Array.from({ length: s.goal }, (_, i) => `<i class="${i < s.thisWeek ? 'on' : ''}"></i>`).join('')}</div>
        </div>
        ${flames ? `<div class="flames" aria-hidden="true">${'🔥'.repeat(flames)}</div>` : ''}
        <div class="cal-head">
          <button class="cal-nav" data-action="cal-prev" aria-label="Mes anterior">‹</button>
          <b>${(() => { const t = base.toLocaleDateString('es', { month: 'long', year: 'numeric' }); return t.charAt(0).toUpperCase() + t.slice(1); })()}</b>
          <button class="cal-nav" data-action="cal-next" aria-label="Mes siguiente" ${calOffset >= 0 ? 'disabled' : ''}>›</button>
        </div>
        <div class="cal">${['L', 'M', 'X', 'J', 'V', 'S', 'D'].map((d) => `<span class="dow">${d}</span>`).join('')}${cells.join('')}</div>
        <p class="muted small center" style="margin:10px 0 0">${monthSessions.length} ${monthSessions.length === 1 ? 'sesión' : 'sesiones'} este mes${mins ? ` · ${mins} min entrenando` : ''}</p>
      </div>`;
  }

  // ---------- Medidas corporales ----------
  const MEASURES = [['cintura', 'Cintura'], ['cadera', 'Cadera'], ['pecho', 'Pecho'], ['brazo', 'Brazo'], ['muslo', 'Muslo'], ['cuello', 'Cuello']];
  function measuresCard() {
    const ms = state.measures;
    const last = ms[ms.length - 1] || {}, first = ms[0] || {};
    const p = state.profile || {};
    const val = (k) => last[k] ?? p[k] ?? '';
    const avail = MEASURES.filter(([k]) => ms.filter((x) => x[k]).length >= 2);
    const sel = avail.find(([k]) => k === state.measSel) || avail[0];
    return `
      <div class="card">
        <form id="measure-form">
          <div class="row3">${MEASURES.map(([k, l]) => `<div class="field"><label for="m-${k}">${l} (cm)</label><input id="m-${k}" name="${k}" type="number" inputmode="decimal" step="0.1" min="10" max="250" placeholder="${val(k) === '' ? '—' : fmt(val(k), 1)}"></div>`).join('')}</div>
          <p class="muted small" style="margin:-4px 0 12px">En gris, tu última medida. Anota solo las que midas hoy.</p>
          <button class="btn" type="submit">Guardar medidas de hoy</button>
        </form>
        <p class="muted small" style="margin-top:10px">Mide cada 2–4 semanas, por la mañana y siempre en el mismo sitio. Brazo y muslo: en la parte más ancha. Cintura, cadera y cuello también actualizan tu % de grasa.</p>
        ${ms.length ? `
          <ul class="list small" style="margin-top:6px">${MEASURES.filter(([k]) => last[k]).map(([k, l]) => {
            const d = first[k] && ms.length > 1 ? last[k] - first[k] : null;
            return `<li><span>${l}</span><span>${fmt(last[k], 1)} cm ${d ? `<small class="${d > 0 ? 'up' : 'down'}">(${d > 0 ? '+' : ''}${fmt(d, 1)} desde ${fmtDate(ms.find((x) => x[k]).date)})</small>` : ''}</span></li>`;
          }).join('')}</ul>` : ''}
        ${sel ? `
          <label class="small muted" for="meas-sel" style="display:block;margin-top:12px">Gráfica</label>
          <select id="meas-sel" data-action="meas-sel">${avail.map(([k, l]) => `<option value="${k}" ${k === sel[0] ? 'selected' : ''}>${l}</option>`).join('')}</select>
          <div style="margin-top:10px">${lineChart(ms.filter((x) => x[sel[0]]).map((x) => ({ x: new Date(x.date + 'T12:00:00').getTime(), y: x[sel[0]] })), 'cm', sel[1])}</div>` : ''}
      </div>`;
  }

  // ---------- Contador diario de agua y proteína ----------
  const FOODS = [['🥚', 'Huevo', 6], ['🍗', 'Pechuga 100 g', 31], ['🐟', 'Atún (lata)', 25], ['🥛', 'Vaso de leche', 8], ['🥣', 'Yogur griego', 10], ['🫘', 'Lentejas (taza)', 18], ['🧀', 'Queso 30 g', 7], ['🥤', 'Batido de proteína', 24]];
  function intakeToday() {
    if (!state.intake || state.intake.date !== today()) state.intake = { date: today(), water: 0, protein: 0 };
    return state.intake;
  }
  const prevRing = {};
  function animateRings() {
    requestAnimationFrame(() => requestAnimationFrame(() => document.querySelectorAll('.rf[data-to]').forEach((c) => { c.style.strokeDashoffset = c.dataset.to; prevRing[c.dataset.k] = Number(c.dataset.to); })));
  }
  const ring = (frac, big, small, label, cls) => {
    const C = 2 * Math.PI * 42, f = Math.min(1, frac);
    return `<div class="ring-box ${cls} ${frac >= 1 ? 'full' : ''}">
      <svg viewBox="0 0 100 100" aria-hidden="true"><circle cx="50" cy="50" r="42" class="rb"/><circle cx="50" cy="50" r="42" class="rf" data-k="${cls}" data-to="${(C * (1 - f)).toFixed(1)}" style="stroke-dasharray:${C.toFixed(1)};stroke-dashoffset:${(prevRing[cls] ?? C).toFixed ? (prevRing[cls] ?? C).toFixed(1) : C}"/></svg>
      <div class="ring-txt"><b>${big}</b><small>${small}</small></div>
      <div class="ring-label">${label}</div>
    </div>`;
  };
  function intakeCard(n) {
    const it = intakeToday();
    const wGoal = Math.round(n.water / 250) * 250, pGoal = Math.round(n.protein);
    return `
      <div class="card intake">
        <div class="cycle-top"><h3 style="margin:0">Hoy</h3><span class="muted small">Se reinicia cada día</span></div>
        <div class="rings">
          ${ring(it.water / wGoal, fmt(it.water / 1000, it.water % 1000 ? 2 : 0) + ' L', `de ${fmt(wGoal / 1000, 1)} L`, '💧 Agua', 'w')}
          ${ring(it.protein / pGoal, `${fmt(it.protein)} g`, `de ${pGoal} g`, '🥩 Proteína', 'p')}
        </div>
        <div class="quick">
          <button data-action="water" data-v="250">+ Vaso <small>250 ml</small></button>
          <button data-action="water" data-v="500">+ Botella <small>500 ml</small></button>
          <button data-action="water" data-v="-250" aria-label="Quitar 250 ml" class="minus">−</button>
        </div>
        <p class="small muted" style="margin:12px 0 6px">Suma proteína tocando lo que comiste:</p>
        <div class="foods">${FOODS.map(([e, l, g]) => `<button data-action="prot" data-v="${g}"><span>${e}</span>${l}<small>+${g} g</small></button>`).join('')}</div>
        <div class="quick" style="margin-top:8px">
          <button data-action="prot" data-v="5">+5 g</button><button data-action="prot" data-v="20">+20 g</button>
          <button data-action="prot" data-v="-5" aria-label="Quitar 5 g" class="minus">−</button>
        </div>
      </div>`;
  }

  // ---------- Eventos ----------
  document.addEventListener('click', (e) => {
    const t = e.target.closest('[data-tab],[data-goto],[data-day],[data-action]');
    if (!t) return;
    if (t.dataset.tab) return setTab(t.dataset.tab);
    if (t.dataset.goto) return setTab(t.dataset.goto);
    if (t.dataset.day != null) { state.day = Number(t.dataset.day); save(); render(); return; }
    const a = t.dataset.action;
    if (a === 'swap') {
      const k = `${getCycle().block}:${state.day}-${t.dataset.slot}`;
      state.swaps[k] = (state.swaps[k] || 0) + 1; save(); render();
    } else if (a === 'media') t.classList.toggle('paused'); // fotos y animaciones se pausan con la clase
    else if (a === 'timer') startTimer(Number(t.dataset.sec));
    else if (a === 'timer-add') { timerEnd = Math.max(timerEnd, Date.now()) + 15000; timerTotal = Math.max(timerTotal, timerEnd - Date.now()); $('#timer').classList.remove('finished'); clearInterval(timerInt); timerInt = setInterval(tick, 250); tick(); }
    else if (a === 'timer-stop') { clearInterval(timerInt); $('#timer').classList.add('hidden'); }
    else if (a === 'complete') {
      const before = getCycle();
      const plan = getPlan(before);
      const day = plan.days[state.day];
      const done = (state.done[state.day] || []).length;
      if (done === 0 && !confirm('No has marcado ningún ejercicio. ¿Registrar la sesión igualmente?')) return;
      state.history.push({ date: today(), ts: Date.now(), name: day.name, done, total: day.exercises.length, week: before.week, block: before.block });
      state.done[state.day] = [];
      if (state.doneTs) delete state.doneTs[state.day];
      state.day = (state.day + 1) % plan.days.length;
      save();
      const after = getCycle();
      if (after.block !== before.block) toast(`🎉 ¡Ciclo ${before.block + 1} completado! Tus ejercicios han cambiado.`);
      else if (after.week !== before.week) toast(`✅ ¡Semana ${before.week} completada! Empieza: ${generatePlan(state.profile, state.swaps, after).phase.name}`);
      else toast('¡Sesión registrada! Buen trabajo 💪');
      render(); window.scrollTo(0, 0);
    } else if (a === 'cal-prev' || a === 'cal-next') { calOffset = Math.min(0, calOffset + (a === 'cal-next' ? 1 : -1)); render(); }
    else if (a === 'water' || a === 'prot') {
      const it = intakeToday(), v = Number(t.dataset.v), k = a === 'water' ? 'water' : 'protein';
      it[k] = Math.max(0, it[k] + v); save(); buzz(v > 0 ? 12 : 6); render();
      const n = nutrition(state.profile);
      if (v > 0 && a === 'water' && it.water >= Math.round(n.water / 250) * 250 && it.water - v < Math.round(n.water / 250) * 250) { toast('💧 ¡Meta de agua cumplida!'); confetti(40); }
      if (v > 0 && a === 'prot' && it.protein >= Math.round(n.protein) && it.protein - v < Math.round(n.protein)) { toast('🥩 ¡Meta de proteína cumplida!'); confetti(40); }
    } else if (a === 'quick') { state.quick = !state.quick; save(); buzz(10); render(); toast(state.quick ? '⚡ Versión rápida activada' : 'Versión completa'); }
    else if (a === 'wk-start') startWorkout();
    else if (a === 'use-goal') { const r = document.querySelector(`#profile-form input[name=objetivo][value="${t.dataset.goal}"]`); if (r) { r.checked = true; updateGoalRec(); } }
    else if (a === 'set-goal') {
      if (confirm(`¿Cambiar tu objetivo a «${LABELS.objetivo[t.dataset.goal]}»? Tu rutina y tus calorías se adaptarán y el ciclo empezará de nuevo en la semana 1.`)) {
        state.profile.objetivo = t.dataset.goal; state.swaps = {}; state.done = {}; state.day = 0; state.cycle = { startTs: Date.now(), shift: 0 };
        save(); toast(`🎯 Objetivo cambiado: ${LABELS.objetivo[t.dataset.goal]}`); render(); window.scrollTo(0, 0);
      }
    }
    else if (a === 'old-finish') { openWorkout(); finishWorkout(); checkMedals(); }
    else if (a === 'old-reg') registerMarks(Number(t.dataset.pday));
    else if (a === 'old-drop') { if (confirm('¿Descartar las marcas de esa sesión? No contará como entrenada.')) { const d = Number(t.dataset.pday); state.done[d] = []; delete state.doneTs[d]; save(); render(); } }
    else if (a === 'break-ok') { state.breakAck = Math.max(0, ...state.history.map((h) => h.ts || 0)); save(); render(); }
    else if (a === 'break-reset') { if (confirm('¿Volver a la semana 1 de este ciclo? Mantienes los mismos ejercicios.')) { state.breakAck = Math.max(0, ...state.history.map((h) => h.ts || 0)); const c = getCycle(); jumpToWeek(c.block * 4); toast('↺ De vuelta a la semana 1. ¡Con calma!'); } }
    else if (a === 'wk-discard') { if (confirm('¿Descartar el entrenamiento en curso? Se perderán las series anotadas.')) { state.session = null; save(); render(); } }
    else if (a === 'wk-exit') { save(); closeWorkout(); toast('Progreso guardado. Puedes continuar cuando quieras.'); }
    else if (a === 'wk-set') onSetToggle(Number(t.dataset.i));
    else if (a === 'wk-prev') { state.session.idx--; save(); renderWorkout(); }
    else if (a === 'wk-next') { state.session.idx++; save(); renderWorkout(); }
    else if (a === 'wk-addset') {
      const e = sessionPlan().days[state.session.day].exercises[state.session.idx], sets = sessionSets(e), l = sets[sets.length - 1];
      sets.push({ kg: l ? l.kg : '', reps: l ? l.reps : '', done: false }); save(); renderWorkout(false);
    } else if (a === 'wk-finish') { finishWorkout(); checkMedals(); }
    else if (a === 'wk-close') { closeWorkout(); window.scrollTo(0, 0); }
    else if (a === 'wk-progress') { closeWorkout(); setTab('progreso'); }
    else if (a === 'next-week') {
      const c = getCycle();
      if (confirm(c.week === 4 ? '¿Empezar un ciclo nuevo? Cambiarán los ejercicios.' : `¿Pasar a la semana ${c.week + 1} sin completar las sesiones de esta?`)) jumpToWeek(c.idx + 1);
    } else if (a === 'next-block') {
      const c = getCycle();
      if (confirm('¿Empezar un ciclo nuevo ahora? Cambiarán los ejercicios y volverás a la semana 1.')) { jumpToWeek((c.block + 1) * 4); toast('🔀 Ejercicios nuevos. ¡A por ello!'); }
    } else if (a === 'export') exportBackup();
    else if (a === 'backup-later') { state.backupSnooze = Date.now(); save(); render(); }
    else if (a === 'bar-kg') {
      state.barKg = { 20: 15, 15: 10, 10: 20 }[state.barKg || 20]; save();
      const s2 = state.session, pl = $('#plates');
      if (s2 && pl) { const e2 = sessionPlan().days[s2.day].exercises[s2.idx], ss = sessionSets(e2); pl.innerHTML = platesHtml((ss.find((q) => !q.done) || ss[ss.length - 1] || {}).kg); }
    } else if (a === 'veg') { state.veg = !state.veg; save(); render(); }
    else if (a === 'menu-next') { state.menuShift = (state.menuShift || 0) + 1; save(); render(); }
    else if (a === 'photo-pose') { state.photoPose = t.dataset.pose; save(); render(); }
    else if (a === 'photo-open') openPhoto(Number(t.dataset.id));
    else if (a === 'photo-close') { const v = $('.photo-view'); if (v) v.remove(); }
    else if (a === 'photo-del') {
      if (confirm('¿Borrar esta foto?')) { const id = Number(t.dataset.id); PhotoDB.del(id).then(() => { photos = photos.filter((x) => x.id !== id); const v = $('.photo-view'); if (v) v.remove(); toast('Foto borrada'); render(); }); }
    } else if (a === 'reset') {
      if (confirm('¿Seguro? Se borrará tu perfil, historial, pesos y fotos. No se puede deshacer.')) {
        localStorage.removeItem(KEY); state = defaults(); photos = []; PhotoDB.clear().catch(() => {}); setTab('perfil');
      }
    }
  });

  document.addEventListener('change', (e) => {
    const t = e.target;
    if (t.dataset.action === 'done') {
      const slot = Number(t.dataset.slot);
      const arr = new Set(state.done[state.day] || []);
      t.checked ? arr.add(slot) : arr.delete(slot);
      if (t.checked) { buzz(15); (state.doneTs || (state.doneTs = {}))[state.day] = Date.now(); }
      state.done[state.day] = [...arr]; save(); render();
    } else if (t.dataset.action === 'lugar') { onPlaceChange(t); updateGoalRec();
    } else if (t.dataset.action === 'meas-sel') { state.measSel = t.value; save(); render(); } else if (t.dataset.action === 'prog-ex') { state.progEx = t.value; save(); render(); } else if (t.dataset.action === 'load') {
      const v = parseFloat(t.value);
      if (isFinite(v) && v >= 0) state.loads[t.dataset.id] = v; else delete state.loads[t.dataset.id];
      save();
    } else if (t.dataset.action === 'import' && t.files[0]) {
      importBackup(t.files[0]); t.value = '';
    } else if (t.dataset.action === 'photo-add' && t.files[0]) {
      const file = t.files[0]; t.value = '';
      shrinkImage(file).then((data) => {
        const x = { id: Date.now(), date: today(), pose: state.photoPose || 'frente', data };
        return PhotoDB.put(x).then(() => { photos.push(x); state.photoCmp = { ...(state.photoCmp || {}), [x.pose]: null }; save(); buzz(15); toast('📸 Foto guardada'); render(); });
      }).catch(() => toast('No se pudo guardar la foto'));
    } else if (t.dataset.action === 'photo-cmp') {
      const pose = state.photoPose || 'frente', list = photos.filter((x) => x.pose === pose);
      const cur = (state.photoCmp && state.photoCmp[pose]) || [list[0].id, list[list.length - 1].id];
      cur[Number(t.dataset.which)] = Number(t.value);
      state.photoCmp = { ...(state.photoCmp || {}), [pose]: cur }; save(); render();
    }
  });

  // Series del modo Entrenar: se guardan al escribir (sin redibujar, para no perder el toque en ✓)
  document.addEventListener('input', (ev) => {
    const t = ev.target;
    if (t.form && t.form.id === 'profile-form') updateGoalRec();
    if (!t.dataset.wk || !state.session) return;
    const e = sessionPlan().days[state.session.day].exercises[state.session.idx], sets = sessionSets(e), i = Number(t.dataset.i);
    const v = t.value === '' ? '' : Number(t.value);
    sets[i][t.dataset.wk] = v;
    // Un peso nuevo se copia a las series siguientes aún no hechas
    if (t.dataset.wk === 'kg') sets.forEach((st, j) => { if (j > i && !st.done) { st.kg = v; const inp = document.querySelector(`[data-wk="kg"][data-i="${j}"]`); if (inp) inp.value = v; } });
    const pl = $('#plates'); if (pl && t.dataset.wk === 'kg') pl.innerHTML = platesHtml(v);
    save();
  });

  document.addEventListener('submit', (e) => {
    if (e.target.id === 'measure-form') {
      e.preventDefault();
      const fd = new FormData(e.target), entry = { date: today() };
      MEASURES.forEach(([k]) => { const v = parseFloat(String(fd.get(k) || '').replace(',', '.')); if (v >= 10 && v <= 250) entry[k] = v; });
      if (Object.keys(entry).length === 1) return toast('Anota al menos una medida');
      const i = state.measures.findIndex((x) => x.date === entry.date);
      if (i >= 0) state.measures[i] = { ...state.measures[i], ...entry }; else state.measures.push(entry);
      state.measures.sort((a, b) => a.date.localeCompare(b.date));
      if (state.profile) ['cintura', 'cadera', 'cuello'].forEach((k) => { if (entry[k]) state.profile[k] = entry[k]; });
      save(); buzz(15); toast('📏 Medidas guardadas'); render();
      return;
    }
    if (e.target.id === 'profile-form') onProfileSubmit(e);
    else if (e.target.id === 'weight-form') {
      e.preventDefault();
      const kg = parseFloat(String(new FormData(e.target).get('kg')).replace(',', '.'));
      if (!(kg >= 30 && kg <= 300)) return toast('Introduce un peso válido');
      logWeight(kg); render();
    }
  });

  setTab(state.profile ? state.tab : 'perfil');
})();
