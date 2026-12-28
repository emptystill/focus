// Lógica pura: generación de rutinas y cálculos de nutrición/composición corporal.
(function (root) {
  const EX = typeof module !== 'undefined' && module.exports ? require('./exercises.js') : root.EXERCISES;

  const COMPOUND = ['sentadilla', 'bisagra', 'empuje_h', 'empuje_v', 'tiron_h', 'tiron_v', 'zancada'];
  const FALLBACK = { empuje_v: 'empuje_h', tiron_v: 'tiron_h', zancada: 'sentadilla', femoral: 'bisagra', hombro_post: 'tiron_h', tiron_h: 'hombro_post', triceps: 'empuje_h', biceps: 'tiron_h', empuje_h: 'triceps', pecho_aisl: 'empuje_h', cuad_aisl: 'sentadilla', acarreo: 'core' };
  const LEVEL_NUM = { principiante: 1, intermedio: 2, avanzado: 3 };

  const LABELS = {
    objetivo: { grasa: 'Perder grasa', musculo: 'Ganar músculo', fuerza: 'Ganar fuerza', salud: 'Salud y condición física' },
    nivel: { principiante: 'Principiante', intermedio: 'Intermedio', avanzado: 'Avanzado' },
    lugar: { gym: 'Gimnasio', mancuernas: 'Casa con mancuernas', calistenia: 'Parque / calistenia', corporal: 'Sin equipo' },
  };

  // Plantillas de días. "patron+N" = usar la variante N del patrón (para dar variedad).
  const T = {
    FB_A: { name: 'Cuerpo completo A', type: 'full', slots: ['sentadilla', 'empuje_h', 'tiron_h', 'bisagra+1', 'hombro_lat', 'core', 'triceps'] },
    FB_B: { name: 'Cuerpo completo B', type: 'full', slots: ['bisagra', 'empuje_v', 'tiron_v', 'zancada', 'hombro_post', 'core+1', 'biceps'] },
    FB_C: { name: 'Cuerpo completo C', type: 'full', slots: ['sentadilla+1', 'empuje_h+1', 'tiron_v+1', 'femoral', 'tiron_h+1', 'core+3', 'gemelos'] },
    UP_A: { name: 'Tren superior A', type: 'upper', slots: ['empuje_h', 'tiron_h', 'empuje_v', 'tiron_v', 'hombro_lat', 'biceps', 'triceps'] },
    LO_A: { name: 'Tren inferior A', type: 'lower', slots: ['sentadilla', 'bisagra+1', 'zancada', 'femoral', 'gemelos', 'core'] },
    UP_B: { name: 'Tren superior B', type: 'upper', slots: ['empuje_h+1', 'tiron_v+1', 'empuje_v+1', 'tiron_h+1', 'hombro_post', 'biceps+1', 'triceps+1'] },
    LO_B: { name: 'Tren inferior B', type: 'lower', slots: ['bisagra', 'sentadilla+1', 'zancada+1', 'femoral+1', 'gemelos', 'core+1'] },
    PUSH_A: { name: 'Empuje: pecho, hombro y tríceps', type: 'upper', slots: ['empuje_h', 'empuje_v', 'empuje_h+2', 'hombro_lat', 'triceps', 'triceps+1'] },
    PULL_A: { name: 'Tirón: espalda y bíceps', type: 'upper', slots: ['tiron_v', 'tiron_h', 'tiron_h+1', 'hombro_post', 'biceps', 'biceps+1', 'core'] },
    LEGS_A: { name: 'Piernas y glúteos', type: 'lower', slots: ['sentadilla', 'bisagra', 'zancada', 'femoral', 'gemelos', 'core+1'] },
    PUSH_B: { name: 'Empuje B: hombro y pecho', type: 'upper', slots: ['empuje_v+1', 'empuje_h+1', 'empuje_h+3', 'hombro_lat+1', 'triceps+2', 'core+2'] },
    PULL_B: { name: 'Tirón B: espalda', type: 'upper', slots: ['tiron_h+2', 'tiron_v+1', 'tiron_v+2', 'hombro_post+1', 'biceps+2', 'core+3'] },
    LEGS_B: { name: 'Piernas B: glúteo y femoral', type: 'lower', slots: ['bisagra+1', 'sentadilla+1', 'zancada+1', 'femoral+1', 'gemelos+1', 'core+4'] },
  };

  const SPLITS = {
    2: { days: ['FB_A', 'FB_B'], week: ['Lunes', 'Jueves'], name: 'Cuerpo completo (2 días)',
      why: 'Con 2 días, entrenar todo el cuerpo en cada sesión es lo más eficiente: cada músculo recibe estímulo 2 veces por semana, que es lo que la evidencia muestra que funciona mejor que 1 vez.' },
    3: { days: ['FB_A', 'FB_B', 'FB_C'], week: ['Lunes', 'Miércoles', 'Viernes'], name: 'Cuerpo completo (3 días)',
      why: 'Tres sesiones de cuerpo completo con un día de descanso entre ellas: cada músculo se trabaja 3 veces por semana con buena recuperación. Es la estructura más recomendada para principiantes y muy eficaz para cualquier nivel.' },
    4: { days: ['UP_A', 'LO_A', 'UP_B', 'LO_B'], week: ['Lunes', 'Martes', 'Jueves', 'Viernes'], name: 'Torso / Pierna (4 días)',
      why: 'Dividir en tren superior e inferior permite más volumen por sesión manteniendo una frecuencia de 2 veces por semana por músculo, con descanso suficiente entre sesiones similares.' },
    5: { days: ['UP_A', 'LO_A', 'PUSH_A', 'PULL_A', 'LEGS_A'], week: ['Lunes', 'Martes', 'Jueves', 'Viernes', 'Sábado'], name: 'Torso / Pierna + Empuje / Tirón / Pierna (5 días)',
      why: 'Combina un bloque torso/pierna con uno empuje/tirón/pierna: cada grupo muscular se entrena unas 2 veces por semana y el miércoles descansas para recuperar.' },
    6: { days: ['PUSH_A', 'PULL_A', 'LEGS_A', 'PUSH_B', 'PULL_B', 'LEGS_B'], week: ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado'], name: 'Empuje / Tirón / Pierna x2 (6 días)',
      why: 'La clásica división empuje/tirón/pierna repetida dos veces: alto volumen y frecuencia 2 por músculo. Exige buen descanso y alimentación; por eso es más adecuada para niveles intermedio/avanzado.' },
  };

  // Días de la semana. p.inicio (0 = lunes … 6 = domingo) mueve toda la semana
  // manteniendo los descansos entre sesiones: 3 días desde el viernes = vie, dom, mar.
  const WEEKDAYS = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];
  function weekdayOf(name, inicio) {
    const start = Number(inicio) || 0;
    return WEEKDAYS[(WEEKDAYS.indexOf(name) + start) % 7];
  }

  // ---------- Estilo de cada objetivo ----------
  // Ejercicios preferidos por objetivo: se eligen primero cuando están disponibles.
  const GOAL_PREF = {
    fuerza: ['press_banca', 'press_militar', 'sentadilla_barra', 'peso_muerto', 'peso_muerto_rumano', 'remo_barra', 'dominadas', 'dominadas_negativas', 'hip_thrust', 'sentadilla_goblet', 'press_mancuernas', 'press_hombro_mancuernas', 'flexiones', 'fondos_paralelas', 'curl_barra', 'bulgara', 'elevacion_piernas', 'plancha', 'remo_mancuerna'],
    musculo: ['press_inclinado_mancuernas', 'press_maquina', 'press_hombro_mancuernas', 'press_hombro_maquina', 'prensa', 'hip_thrust', 'remo_polea', 'remo_pecho_apoyado', 'jalon', 'dominadas_asistidas', 'pmr_mancuernas', 'bulgara', 'curl_femoral', 'elev_lateral_polea', 'elev_laterales', 'curl_polea', 'curl_martillo', 'ext_polea', 'press_frances', 'cruce_poleas', 'peck_deck', 'extension_cuad', 'flexiones_inclinadas', 'flexiones_pausa', 'curl_deslizante'],
    grasa: ['sentadilla_goblet', 'press_mancuernas', 'remo_mancuerna', 'zancada_caminando', 'zancada_inversa', 'step_up', 'pmr_mancuernas', 'flexiones', 'remo_invertido', 'press_hombro_mancuernas', 'kb_swing', 'mountain_climbers', 'bici_intervalos', 'dead_bug', 'plancha', 'hip_thrust_mancuerna', 'jalon'],
    salud: ['sentadilla_caja', 'sentadilla_goblet', 'step_up', 'press_maquina', 'flexiones_inclinadas', 'remo_polea', 'remo_toalla', 'remo_pecho_apoyado', 'jalon', 'puente_gluteo', 'hip_thrust_mancuerna', 'bird_dog', 'dead_bug', 'plancha_lateral', 'paseo_granjero', 'face_pull', 'pajaros', 'elevacion_talones', 'press_hombro_maquina', 'marcha_rodillas'],
  };

  const GOAL_STYLE = {
    fuerza: { name: 'Estilo fuerza', why: 'Pocos ejercicios centrados en los básicos (sentadilla, press, peso muerto, remo, dominadas). El primero de cada día es el ejercicio principal ⭐: pocas repeticiones, mucho peso y descansos largos. Los ejercicios principales se mantienen 2 ciclos seguidos para que puedas medir cuánto subes; los accesorios rotan cada ciclo.' },
    musculo: { name: 'Estilo hipertrofia', why: 'Más ejercicios y más series por músculo, con máquinas y ejercicios de aislamiento (aperturas, extensiones, curls) para trabajar cada músculo desde varios ángulos. Los ejercicios rotan cada ciclo de 4 semanas para dar estímulos nuevos.' },
    grasa: { name: 'Estilo quema de grasa', why: 'Superseries: haces dos ejercicios seguidos (A1 y A2) y descansas al terminar el par. Así haces más trabajo en menos tiempo y mantienes el pulso alto. Los descansos se acortan semana a semana y al final hay un finalizador de intervalos.' },
    salud: { name: 'Estilo salud y funcional', why: 'Movimientos útiles para la vida diaria (sentarse y levantarse, subir escalones, cargar peso), con trabajo de core y estabilidad y un volumen moderado que se tolera bien. Incluye un acarreo (paseo del granjero), uno de los ejercicios más completos para postura y agarre.' },
  };

  // Fases del ciclo de 4 semanas
  const PHASES = ['Adaptación', 'Acumulación', 'Intensificación', 'Descarga'];
  const PHASE_DESC = {
    fuerza: ['Pesos cómodos (deja 3 repeticiones en reserva) para afinar la técnica de los básicos.', 'Menos repeticiones y más peso en el ejercicio principal.', 'La semana más pesada: series de 3 repeticiones con muy buena técnica.', 'Descarga: menos series y peso ligero. Te recuperas y vuelves más fuerte al siguiente ciclo.'],
    musculo: ['Volumen moderado y lejos del fallo para preparar los músculos.', 'Subimos a 4 series en los ejercicios principales.', 'Más cerca del fallo (RIR 1) y más series en accesorios: la semana de mayor estímulo.', 'Descarga: la mitad de series. Aquí es donde el músculo se recupera y crece.'],
    grasa: ['Descansos de 90 s para coger el ritmo de las superseries.', 'Descansos más cortos: más trabajo en menos tiempo.', 'Máxima densidad: descansos cortos y finalizador más largo.', 'Descarga: menos series para recuperar energía. Mantén los pasos diarios.'],
    salud: ['Pocas series para empezar con buenas sensaciones.', 'Añadimos una serie a los ejercicios principales.', 'Más series y descansos algo más cortos.', 'Descarga: semana suave para recuperar.'],
  };
  const BEGINNER_W4 = 'Consolidación: repite las cargas de la semana pasada intentando hacer 1 repetición más. Los principiantes aún no necesitan descarga.';

  // [series, repeticiones, RIR, descanso, segundos] por semana (1, 2, 3, descarga)
  const W = {
    fuerza: {
      principal: [[5, '5', 3, '3 min', 180], [5, '4', 2, '3 min', 180], [5, '3', 1, '3–4 min', 210], [3, '3', 4, '2 min', 120]],
      comp: [[4, '6', 3, '2–3 min', 150], [4, '5', 2, '2–3 min', 150], [4, '4', 2, '2–3 min', 150], [2, '5', 4, '2 min', 120]],
      acc: [[3, '8–10', 2, '90 s', 90], [3, '8–10', 2, '90 s', 90], [3, '8–10', 1, '90 s', 90], [2, '8–10', 4, '90 s', 90]],
    },
    musculo: {
      comp: [[3, '8–10', 3, '2 min', 120], [4, '8–10', 2, '2 min', 120], [4, '6–8', 1, '2 min', 120], [2, '8–10', 4, '90 s', 90]],
      acc: [[3, '12–15', 2, '75 s', 75], [3, '10–12', 2, '75 s', 75], [4, '10–12', 1, '75 s', 75], [2, '12–15', 4, '60 s', 60]],
    },
    grasa: {
      comp: [[3, '10–12', 3, '90 s', 90], [3, '10–12', 2, '75 s', 75], [4, '10–12', 2, '60 s', 60], [2, '10–12', 4, '60 s', 60]],
      acc: [[3, '12–15', 2, '60 s', 60], [3, '12–15', 2, '45 s', 45], [3, '15', 1, '45 s', 45], [2, '12–15', 4, '45 s', 45]],
    },
    salud: {
      comp: [[2, '12', 3, '75 s', 75], [3, '10–12', 3, '75 s', 75], [3, '10–12', 2, '60 s', 60], [2, '10', 4, '60 s', 60]],
      acc: [[2, '12–15', 3, '60 s', 60], [2, '12–15', 2, '60 s', 60], [3, '12–15', 2, '60 s', 60], [2, '12', 4, '60 s', 60]],
    },
  };

  const UNILATERAL = ['zancada_caminando', 'bulgara', 'zancada_inversa', 'step_up', 'pmr_una_pierna', 'puente_una_pierna', 'remo_mancuerna'];
  const baseOf = (s) => s.split('+')[0];

  function slotsForDuration(min, level) {
    const n = min <= 30 ? 4 : min <= 45 ? 5 : min <= 60 ? 6 : 7;
    return level === 'principiante' ? Math.min(n, 5) : n;
  }

  const equipmentOf = (lugar) => lugar === 'gym' ? ['gym', 'mancuernas', 'corporal', 'barra', 'paralelas']
    : lugar === 'mancuernas' ? ['mancuernas', 'corporal']
    : lugar === 'calistenia' ? ['corporal', 'barra', 'paralelas']
    : ['corporal'];

  // Todo lo que tienes para entrenar: puede combinar varios (p. ej. mancuernas y calistenia)
  const placesOf = (p) => (Array.isArray(p.lugares) && p.lugares.length ? p.lugares : [p.lugar]);

  function allowedEquipment(p) {
    const eq = [];
    for (const l of placesOf(p)) for (const e of equipmentOf(l)) if (!eq.includes(e)) eq.push(e);
    if (p.barra && !eq.includes('barra')) eq.push('barra');
    if (p.paralelas && !eq.includes('paralelas')) eq.push('paralelas');
    return eq;
  }

  function avoidTags(p) {
    const tags = [...(p.lesiones || [])];
    const bmi = p.peso / Math.pow(p.altura / 100, 2);
    if (bmi >= 32 || tags.includes('rodilla') || p.edad >= 65) tags.push('impacto');
    return tags;
  }

  // Ejercicios de casa que no tienen sentido en un parque
  const HOME_ONLY = ['remo_toalla', 'remo_mochila', 'press_mochila', 'curl_mochila', 'sentadilla_mochila', 'pmr_mochila',
    'elev_laterales_botellas', 'elev_lateral_mochila', 'paseo_mochilas', 'curl_deslizante', 'fondos_banco'];

  function candidates(pattern, p) {
    const eq = allowedEquipment(p);
    const avoid = avoidTags(p);
    const lvl = LEVEL_NUM[p.nivel] || 1;
    const base = (EX[pattern] || []).filter((e) => eq.includes(e.eq) && !e.avoid.some((a) => avoid.includes(a)));
    const byLevel = base.filter((e) => e.lvl <= lvl);
    let list = byLevel.length ? byLevel : base; // si no hay de tu nivel, usa la más accesible disponible
    // Si tienes equipo, no te proponemos versiones sin peso cuando hay al menos 2 opciones con carga
    const places = placesOf(p);
    const calis = places.includes('calistenia');
    const withWeights = places.some((l) => l === 'gym' || l === 'mancuernas');
    if (calis && !withWeights) {
      // En el parque no hay puertas, mesas ni mochilas cargadas
      const outdoor = list.filter((e) => !HOME_ONLY.includes(e.id));
      if (outdoor.length) list = outdoor;
    } else if (!calis && p.lugar !== 'corporal' && !['core', 'metabolico', 'acarreo'].includes(pattern)) {
      const loaded = list.filter((e) => e.eq !== 'corporal');
      if (loaded.length >= 2) list = loaded;
    }
    // Los preferidos para tu objetivo van primero (manteniendo el orden de la base de datos)
    const pref = GOAL_PREF[p.objetivo] || [];
    const ordered = [...list.filter((e) => pref.includes(e.id)), ...list.filter((e) => !pref.includes(e.id))];
    if (!calis) return ordered;
    // En el parque, primero lo que usa las barras (dominadas, fondos); luego el peso corporal
    const bars = (e) => e.eq === 'barra' || e.eq === 'paralelas';
    if (!withWeights) return [...ordered.filter(bars), ...ordered.filter((e) => !bars(e))];
    // Pesas y calistenia a la vez: se alternan, así cada día y cada ciclo mezclan las dos cosas
    const weights = ordered.filter((e) => e.eq !== 'corporal' && !bars(e));
    let body = [...ordered.filter(bars), ...ordered.filter((e) => e.eq === 'corporal')];
    const real = body.filter((e) => !HOME_ONLY.includes(e.id)); // con pesas no hace falta la mochila ni la toalla
    if (real.length) body = real;
    // Con pesas a mano, las variantes fáciles sin peso aportan poco: primero las más exigentes
    body = [3, 2, 1].flatMap((l) => body.filter((e) => e.lvl === l)).concat(body.filter((e) => e.lvl < 1 || e.lvl > 3));
    const out = [];
    for (let i = 0; i < Math.max(weights.length, body.length); i++) {
      if (i < weights.length) out.push(weights[i]);
      if (i < body.length) out.push(body[i]);
    }
    return out;
  }

  // Construye la lista de huecos de un día según el objetivo
  function buildSlots(tpl, p, di, maxSlots) {
    const all = tpl.slots;
    const isComp = (s) => COMPOUND.includes(baseOf(s));
    const isCore = (s) => baseOf(s) === 'core';
    // Siempre hay abdomen; cada día de la semana usa una variante distinta
    const coreSlot = `core+${di}`;
    if (p.objetivo === 'fuerza') {
      const n = Math.max(3, maxSlots - 1); // menos ejercicios: los descansos son largos
      const main = [...all.filter(isComp), ...all.filter((s) => !isComp(s) && !isCore(s))].slice(0, n - 1);
      return [...main, coreSlot];
    }
    if (p.objetivo === 'musculo') {
      const iso = tpl.type === 'upper' ? 'pecho_aisl' : tpl.type === 'lower' ? 'cuad_aisl' : di % 2 ? 'cuad_aisl' : 'pecho_aisl';
      const comps = all.filter(isComp).slice(0, 3);
      const rest = all.filter((s) => !comps.includes(s) && !isCore(s));
      const n = Math.min(p.nivel === 'principiante' ? 6 : 8, maxSlots + (p.duracion >= 60 ? 1 : 0));
      return [...[...comps, iso, ...rest].slice(0, n - 1), coreSlot];
    }
    if (p.objetivo === 'grasa') {
      // Superseries: caben más ejercicios en el mismo tiempo
      const n = Math.min(7, maxSlots + 1);
      const slots = all.filter((s) => !isCore(s)).slice(0, n - 1);
      slots.push(coreSlot);
      if (p.duracion >= 45) slots.push('metabolico');
      return slots;
    }
    // salud: básicos + acarreo + core
    const main = all.filter((s) => !isCore(s)).slice(0, Math.max(2, maxSlots - 2));
    return [...main, 'acarreo', coreSlot];
  }

  function scheme(p, pattern, ex, role, cycle) {
    const beginner = p.nivel === 'principiante';
    // Los principiantes no hacen descarga: semana 4 = consolidación con la carga de la semana 3
    const wi = beginner ? [0, 1, 1, 2][cycle.week - 1] : cycle.week - 1;
    const deload = !beginner && cycle.week === 4;
    const adjRir = (r) => Math.min(4, Math.max(1, r + (beginner ? 1 : p.nivel === 'avanzado' ? -1 : 0)));

    if (pattern === 'metabolico') {
      const rounds = (beginner ? [4, 5, 6, 4] : [5, 6, 8, 4])[cycle.week - 1];
      const wr = ['20 s trabajo / 40 s suave', '30 s trabajo / 30 s suave', '40 s trabajo / 20 s suave', '20 s trabajo / 40 s suave'][deload ? 3 : wi];
      return { sets: rounds, unit: 'rondas', reps: wr, rest: '—', restSec: 30, rir: null };
    }
    if (pattern === 'acarreo') {
      return { sets: deload ? 2 : 3, unit: 'series', reps: ['30 s', '40 s', '45 s', '30 s'][deload ? 3 : wi], rest: '60 s', restSec: 60, rir: null };
    }
    if (pattern === 'core') {
      if (['elevacion_piernas', 'rueda', 'rodillas_paralelas', 'limpiaparabrisas'].includes(ex.id)) return { sets: deload ? 2 : 3, unit: 'series', reps: ['8', '10', '12', '8'][deload ? 3 : wi], rest: '60 s', restSec: 60, rir: adjRir(2) };
      const reps = ex.time
        ? (beginner ? ['20 s', '25 s', '30 s'] : ['30 s', '40 s', '45 s', '30 s'])[deload ? 3 : wi]
        : (beginner ? ['8 por lado', '10 por lado', '10 por lado'] : ['8 por lado', '10 por lado', '12 por lado', '8 por lado'])[deload ? 3 : wi];
      return { sets: deload ? 2 : 3, unit: 'series', reps, rest: '45 s', restSec: 45, rir: null };
    }
    const table = W[p.objetivo] || W.salud;
    const kind = role === 'principal' && table.principal ? 'principal' : COMPOUND.includes(pattern) ? 'comp' : 'acc';
    const [sets0, reps0, rir0, rest, restSec] = table[kind][deload ? 3 : wi];
    let sets = sets0;
    if (beginner && kind !== 'acc') sets = Math.max(2, sets - 1);
    if (p.nivel === 'avanzado' && !deload && kind !== 'acc' && (p.objetivo === 'fuerza' || p.objetivo === 'musculo') && wi >= 1) sets = Math.min(6, sets + 1);
    let reps = reps0;
    if (ex.time) reps = ['30 s', '40 s', '45 s', '30 s'][deload ? 3 : wi];
    else if (UNILATERAL.includes(ex.id) || pattern === 'zancada') reps += ' por lado';
    return { sets, unit: 'series', reps, rest, restSec, rir: adjRir(rir0) };
  }

  function parseSlot(s) {
    const [pat, v] = s.split('+');
    return { pattern: pat, variant: Number(v || 0) };
  }

  // cycle: { week: 1–4, block: 0,1,2... }   swaps: { "bloque:dia-hueco": desplazamiento } (botón "Cambiar")
  function generatePlan(p, swaps = {}, cycle = { week: 1, block: 0 }) {
    const split = SPLITS[p.dias] || SPLITS[3];
    const maxSlots = slotsForDuration(p.duracion, p.nivel);
    const beginner = p.nivel === 'principiante';
    const days = split.days.map((key, di) => {
      const tpl = T[key];
      const used = new Set();
      const slots = buildSlots(tpl, p, di, maxSlots);
      const exercises = [];
      slots.forEach((slotStr, si) => {
        const parsed = parseSlot(slotStr);
        const role = p.objetivo === 'fuerza' && si === 0 ? 'principal' : null;
        // Rotación por ciclos: en fuerza los básicos cambian cada 2 ciclos; el resto, cada ciclo
        const keepLonger = p.objetivo === 'fuerza' && COMPOUND.includes(parsed.pattern);
        const rotation = keepLonger ? Math.floor(cycle.block / 2) : cycle.block;
        const offset = (swaps[`${cycle.block}:${di}-${si}`] || 0) + rotation;
        let pattern = parsed.pattern, list = [], chosen = null;
        // Prueba el patrón original y, si no hay ejercicios disponibles o ya se usaron todos, su alternativa
        for (const pat of [parsed.pattern, FALLBACK[parsed.pattern]]) {
          if (!pat) continue;
          const l = candidates(pat, p);
          for (let k = 0; k < l.length; k++) {
            const cand = l[(parsed.variant + offset + k) % l.length];
            if (!used.has(cand.id)) { chosen = cand; break; }
          }
          if (chosen) { pattern = pat; list = l; break; }
        }
        if (!chosen) return;
        used.add(chosen.id);
        exercises.push({ slot: si, pattern, role, ex: chosen, alternatives: list.length, ...scheme(p, pattern, chosen, role, cycle) });
      });
      // Superseries para perder grasa: se emparejan los ejercicios de fuerza de dos en dos
      if (p.objetivo === 'grasa') {
        const lifts = exercises.filter((e) => e.pattern !== 'metabolico' && e.pattern !== 'core');
        for (let i = 0; i + 1 < lifts.length; i += 2) {
          const letter = String.fromCharCode(65 + i / 2);
          const a = lifts[i], b = lifts[i + 1];
          a.group = letter + '1'; b.group = letter + '2';
          a.sets = b.sets = Math.max(a.sets, b.sets);
          a.rest = `sin descanso → ${letter}2`; a.restSec = 15;
        }
      }
      return { key, name: tpl.name, type: tpl.type, weekday: weekdayOf(split.week[di], p.inicio), exercises };
    });
    const w = cycle.week - 1;
    const phase = {
      week: cycle.week, block: cycle.block,
      name: beginner && cycle.week === 4 ? 'Consolidación' : PHASES[w],
      desc: beginner && cycle.week === 4 ? BEGINNER_W4 : PHASE_DESC[p.objetivo][w],
      deload: !beginner && cycle.week === 4,
    };
    return { split, style: GOAL_STYLE[p.objetivo], phase, days, warmup: warmup(p), cooldown: cooldown(), cardio: cardio(p), progression: progression(p), notes: notes(p) };
  }

  // Calentamiento y vuelta a la calma: pasos con su tiempo, para que sumen lo que dice el título.
  // id: animación propia (figures.js) o foto de un ejercicio de la base de datos
  function warmup(p) {
    const lowImpact = avoidTags(p).includes('impacto');
    const before = placesOf(p).includes('gym')
      ? { t: '1 · Cardio suave · 4 min', d: 'Elige solo uno: bici estática, elíptica o caminar rápido en la cinta. Ritmo cómodo: puedes hablar sin ahogarte.', moves: [] }
      : {
        t: '1 · Cardio suave · 4 min',
        d: lowImpact
          ? 'Elige solo uno: marcha con rodillas altas o caminar rápido. Ritmo cómodo: puedes hablar sin ahogarte.'
          : 'Elige solo uno: marcha con rodillas altas, saltos de tijera suaves o trotar en el sitio. Ritmo cómodo: puedes hablar sin ahogarte.',
        moves: [
          { id: 'marcha_rodillas', n: 'Marcha con rodillas altas', d: 'Opción sin impacto' },
          ...(lowImpact ? [] : [{ id: 'saltos_tijera', n: 'Saltos de tijera suaves', d: 'Opción más activa' }]),
        ],
      };
    return {
      title: '🔥 Calentamiento · unos 10 min',
      general: 'Haz los 3 pasos seguidos, en este orden. Con eso basta: no hace falta alargarlo.',
      before,
      middle: '2 · Movilidad · unos 3 min (una sola vuelta)',
      upper: [
        { id: 'circulos_brazos', n: 'Círculos de brazos', d: '20 s hacia delante y 20 s hacia atrás' },
        { id: 'retraccion_escapulas', n: 'Retracciones de escápula', d: '10 repeticiones lentas' },
        { id: 'flexiones_inclinadas', n: 'Flexiones inclinadas suaves', d: '8 repeticiones' },
      ],
      lower: [
        { id: 'sentadilla_corporal', n: 'Sentadillas sin peso, lentas', d: '10 repeticiones' },
        { id: 'balanceo_pierna', n: 'Balanceos de pierna', d: '10 por lado' },
        { id: 'puente_gluteo', n: 'Puente de glúteo', d: '10 repeticiones' },
        { id: 'movilidad_tobillo', n: 'Movilidad de tobillo: rodilla a la pared', d: '8 por lado' },
      ],
      full: [
        { id: 'sentadilla_corporal', n: 'Sentadillas sin peso', d: '10 repeticiones' },
        { id: 'circulos_brazos', n: 'Círculos de brazos', d: '20 s' },
        { id: 'puente_gluteo', n: 'Puente de glúteo', d: '10 repeticiones' },
        { id: 'gato_vaca', n: 'Gato-vaca para la columna', d: '8 repeticiones' },
      ],
      after: {
        t: '3 · Series de aproximación · 2–3 min',
        d: '1–2 series del primer ejercicio con poco peso (o una variante más fácil si es sin peso), pocas repeticiones y sin cansarte. Luego empieza tu rutina.',
        moves: [],
      },
    };
  }

  function cooldown() {
    const nino = { id: 'postura_nino', n: 'Postura del niño', d: '30 s respirando lento' };
    return {
      title: '🧘 Vuelta a la calma · unos 5 min',
      general: 'Al terminar, 2 pasos seguidos. Estira sin rebotes: tensión suave, nunca dolor.',
      before: { t: '1 · Caminar suave · 1–2 min', d: 'Hasta que la respiración vuelva a la normalidad.', moves: [] },
      middle: '2 · Estiramientos · unos 3 min',
      upper: [
        { id: 'estiramiento_pecho', n: 'Pecho en la pared', d: '30 s por lado' },
        { id: 'estiramiento_lateral', n: 'Estiramiento lateral', d: '20 s por lado' },
        nino,
      ],
      lower: [
        { id: 'estiramiento_cuadriceps', n: 'Cuádriceps de pie', d: '30 s por pierna' },
        { id: 'estiramiento_isquios', n: 'Isquiotibiales sentado', d: '30 s' },
        { id: 'estiramiento_gemelo', n: 'Gemelo en la pared', d: '30 s por pierna' },
      ],
      full: [
        { id: 'estiramiento_cuadriceps', n: 'Cuádriceps de pie', d: '30 s por pierna' },
        { id: 'estiramiento_isquios', n: 'Isquiotibiales sentado', d: '30 s' },
        { id: 'estiramiento_pecho', n: 'Pecho en la pared', d: '30 s por lado' },
        nino,
      ],
    };
  }

  function cardio(p) {
    const lowImpact = avoidTags(p).includes('impacto');
    const modes = lowImpact
      ? 'Bajo impacto: bicicleta estática, elíptica, natación, caminar en cinta con inclinación.'
      : 'Caminar rápido, trotar, bicicleta, elíptica, remo, natación o saltar la cuerda.';
    const out = { modes, lowImpact, items: [] };
    if (p.objetivo === 'grasa') {
      out.items.push('3–4 sesiones por semana de 25–40 min en "zona 2" (puedes hablar pero no cantar). Puede ser después de pesas o en días sin pesas.');
      if (!lowImpact && p.nivel !== 'principiante') out.items.push('Opcional: 1 sesión de intervalos (HIIT) de 10–15 min, p. ej. 30 s fuerte / 90 s suave.');
      out.items.push('Meta de pasos diarios: 8.000–10.000. Es la forma más fácil de quemar calorías sin afectar tu recuperación.');
    } else if (p.objetivo === 'musculo') {
      out.items.push('2 sesiones por semana de 20–30 min en zona 2 para tu salud cardiovascular. Con intensidad moderada no frena la ganancia de músculo.');
      out.items.push('Meta de pasos diarios: 7.000–9.000.');
    } else if (p.objetivo === 'fuerza') {
      out.items.push('2 sesiones de 20–30 min suaves, idealmente en días sin pierna o separadas de las pesas.');
      out.items.push('Meta de pasos diarios: 7.000–9.000.');
    } else {
      out.items.push('La OMS recomienda 150–300 min por semana de actividad moderada: por ejemplo, 30–45 min, 4–5 días.');
      out.items.push('Meta de pasos diarios: 8.000 o más.');
    }
    return out;
  }

  function progression(p) {
    const items = [
      'Doble progresión: empieza con un peso que te deje hacer el mínimo del rango de repeticiones. Cuando completes el máximo del rango en todas las series con buena técnica, sube el peso y vuelve al mínimo.',
      'Incrementos: 1–2,5 kg en ejercicios de tren superior, 2,5–5 kg en tren inferior. Con mancuernas, sube al siguiente par disponible.',
      'RIR = repeticiones en reserva. RIR 2 significa terminar la serie cuando sientas que podrías hacer 2 más con buena técnica. No hace falta llegar al fallo.',
      'En ejercicios sin peso: aumenta repeticiones, haz la bajada más lenta (3–4 s), añade pausas o pasa a una variante más difícil (usa "Cambiar ejercicio").',
    ];
    items.push('Tu plan va en ciclos de 4 semanas: cada semana cambia la intensidad (series, repeticiones, RIR o descansos) y al empezar un ciclo nuevo cambian los ejercicios. Dentro de un ciclo los ejercicios no cambian, así puedes comparar tus pesos semana a semana.');
    if (p.nivel !== 'principiante') items.push('La semana 4 es de descarga: menos series y peso más ligero. No te la saltes; es cuando el cuerpo asimila el trabajo de las 3 semanas anteriores.');
    else items.push('Como principiante, la semana 4 no es de descarga sino de consolidación. Las primeras semanas prioriza aprender la técnica.');
    items.push('Registra el peso que usas en cada ejercicio (lo guardamos por ti) para saber cuándo subir.');
    return items;
  }

  function notes(p) {
    const n = [];
    const bmi = p.peso / Math.pow(p.altura / 100, 2);
    if ((p.lesiones || []).includes('rodilla')) n.push('Rodilla: hemos quitado saltos, zancadas y la sentadilla con barra. Trabaja siempre en un rango sin dolor; una molestia leve (2–3 de 10) que no empeora al día siguiente suele ser aceptable.');
    if ((p.lesiones || []).includes('espalda')) n.push('Espalda baja: hemos quitado pesos muertos, remo con barra y otros ejercicios con mucha carga lumbar. Prioriza mantener la espalda neutra y el abdomen firme.');
    if ((p.lesiones || []).includes('hombro')) n.push('Hombro: hemos quitado press por encima de la cabeza y fondos. Usa agarres neutros (palmas mirándose) y evita el dolor.');
    if (bmi >= 32) n.push('Hemos elegido cardio y ejercicios de bajo impacto para cuidar tus articulaciones mientras mejoras tu condición.');
    if (p.edad < 16) n.push('Por tu edad, entrena con supervisión de un adulto o entrenador y prioriza la técnica antes que el peso.');
    if (p.edad >= 60) n.push('A partir de los 60 la fuerza y el equilibrio son claves: progresa con calma y considera añadir ejercicios de equilibrio (estar sobre un pie) a diario.');
    if (p.dias >= 6 && p.nivel === 'principiante') n.push('6 días es mucho para empezar. Considera 3–4 días: progresarás igual o mejor y te recuperarás mejor.');
    if (p.lesiones && p.lesiones.length) n.push('Si tienes una lesión diagnosticada o dolor persistente, consulta con un fisioterapeuta antes de empezar.');
    return n;
  }

  // ---------- Nutrición y composición corporal ----------
  function bmiCategory(bmi) {
    if (bmi < 18.5) return { label: 'Bajo peso', cls: 'warn' };
    if (bmi < 25) return { label: 'Peso normal', cls: 'ok' };
    if (bmi < 30) return { label: 'Sobrepeso', cls: 'warn' };
    if (bmi < 35) return { label: 'Obesidad grado I', cls: 'bad' };
    if (bmi < 40) return { label: 'Obesidad grado II', cls: 'bad' };
    return { label: 'Obesidad grado III', cls: 'bad' };
  }

  function bodyFat(p) {
    const { sexo, altura, cintura, cuello, cadera } = p;
    if (!cintura || !cuello) return null;
    let bf;
    if (sexo === 'hombre') {
      if (cintura - cuello <= 0) return null;
      bf = 495 / (1.0324 - 0.19077 * Math.log10(cintura - cuello) + 0.15456 * Math.log10(altura)) - 450;
    } else {
      if (!cadera || cintura + cadera - cuello <= 0) return null;
      bf = 495 / (1.29579 - 0.35004 * Math.log10(cintura + cadera - cuello) + 0.221 * Math.log10(altura)) - 450;
    }
    if (!isFinite(bf) || bf < 2 || bf > 70) return null;
    const c = sexo === 'hombre'
      ? bf < 6 ? 'Grasa esencial' : bf < 14 ? 'Atlético' : bf < 18 ? 'Fitness' : bf < 25 ? 'Aceptable' : 'Elevado'
      : bf < 14 ? 'Grasa esencial' : bf < 21 ? 'Atlético' : bf < 25 ? 'Fitness' : bf < 32 ? 'Aceptable' : 'Elevado';
    return { value: bf, label: c };
  }

  // Objetivo recomendado según las medidas: % de grasa (lo mejor), cintura/altura o, si no hay más, el IMC.
  function recommendGoal(p) {
    if (!p || !p.altura || !p.peso || !p.sexo) return null;
    const h = p.altura / 100, bmi = p.peso / (h * h), bf = bodyFat(p), whtr = p.cintura ? p.cintura / p.altura : null;
    const man = p.sexo === 'hombre', f1 = (x) => x.toFixed(1).replace('.', ',');
    let goal, basis, why, sure = true;
    if (bmi < 18.5) {
      goal = 'musculo'; basis = 'IMC';
      why = `Tu IMC es ${f1(bmi)}: estás por debajo del peso saludable. Perder peso no te conviene; lo que más te beneficia es ganar músculo comiendo un poco más.`;
    } else if (bf) {
      const v = bf.value, hi = man ? 20 : 30, lo = man ? 15 : 23;
      basis = '% de grasa'; goal = v >= hi ? 'grasa' : v >= lo ? 'recomp' : 'musculo';
      why = `Tu grasa corporal estimada es del ${Math.round(v)} %. ` + (goal === 'grasa'
        ? `Por encima del ${hi} % lo más eficaz es bajar grasa primero, manteniendo el músculo con pesas. Cuando bajes de un ${hi - 2} % podrás pasar a ganar músculo.`
        : goal === 'recomp'
          ? `Estás en un rango intermedio (${lo}–${hi} %): puedes ganar músculo y perder algo de grasa a la vez comiendo en mantenimiento.`
          : `Estás por debajo del ${lo} %: tienes margen para ganar músculo comiendo un poco por encima de tu gasto sin acumular mucha grasa.`);
    } else if (whtr) {
      basis = 'cintura'; goal = whtr >= 0.53 ? 'grasa' : whtr >= 0.47 ? 'recomp' : 'musculo';
      why = `Tu cintura equivale a ${whtr.toFixed(2).replace('.', ',')} veces tu altura (${String(p.cintura).replace('.', ',')} cm). ` + (goal === 'grasa'
        ? 'A partir de 0,53 suele haber grasa abdominal de más: lo prioritario es reducirla. Te conviene perder grasa.'
        : goal === 'recomp'
          ? 'Estás en un rango intermedio: puedes ganar músculo y perder algo de grasa a la vez comiendo en mantenimiento.'
          : 'Tienes poca grasa abdominal: tienes margen para ganar músculo.') + ' Añade también el cuello (y la cadera si eres mujer) para estimar tu % de grasa y afinar más.';
    } else {
      basis = 'IMC'; sure = false;
      goal = bmi >= 27.5 ? 'grasa' : bmi >= 22.5 ? 'recomp' : 'musculo';
      why = `Tu IMC es ${f1(bmi)}. ` + (goal === 'grasa'
        ? 'Lo más probable es que te convenga perder grasa primero.'
        : goal === 'recomp'
          ? 'Estás en la zona media: lo más probable es que te convenga ganar músculo y perder algo de grasa a la vez, comiendo en mantenimiento.'
          : 'Lo más probable es que te convenga ganar músculo.') + ' El IMC no distingue músculo de grasa: <b>mide tu cintura y cuello</b> para una recomendación más fiable.';
    }
    const target = goal === 'recomp' ? 'musculo' : goal;
    const title = goal === 'grasa' ? 'Perder grasa' : goal === 'recomp' ? 'Recomposición (ganar músculo y perder grasa a la vez)' : 'Ganar músculo';
    // ¿El objetivo elegido va en contra? Fuerza y salud son compatibles salvo que sobre bastante grasa.
    const conflict = !!p.objetivo && p.objetivo !== target && !(goal !== 'grasa' && ['fuerza', 'salud'].includes(p.objetivo)) && !(goal === 'recomp' && p.objetivo === 'grasa' && (bf ? bf.value >= (man ? 18 : 27) : bmi >= 25));
    return { goal, target, title, why, basis, sure, conflict };
  }

  function nutrition(p) {
    const h = p.altura / 100;
    const bmi = p.peso / (h * h);
    const cat = bmiCategory(bmi);
    const healthyMin = 18.5 * h * h;
    const healthyMax = 24.9 * h * h;
    // Mifflin-St Jeor
    const bmr = 10 * p.peso + 6.25 * p.altura - 5 * p.edad + (p.sexo === 'hombre' ? 5 : -161);
    const base = { sedentaria: 1.2, ligera: 1.3, activa: 1.45 }[p.actividad] || 1.2;
    const factor = base + p.dias * 0.05;
    const tdee = bmr * factor;
    const warnings = [];
    let adj = { grasa: -0.2, musculo: 0.1, fuerza: 0.05, salud: 0 }[p.objetivo] || 0;
    if (p.objetivo === 'grasa' && bmi < 18.5) { adj = 0.05; warnings.push('Tu IMC indica bajo peso: no te recomendamos un déficit calórico. Te proponemos un ligero superávit para ganar fuerza y músculo.'); }
    if (p.objetivo === 'grasa' && bmi < 21) warnings.push('Ya estás en un peso bajo-normal: en lugar de bajar de peso, considera una "recomposición" (comer en mantenimiento y entrenar fuerza).');
    const rec = recommendGoal(p);
    if (p.objetivo === 'musculo' && rec && rec.goal !== 'musculo' && bmi < 27) { adj = rec.goal === 'recomp' && p.nivel !== 'principiante' ? 0.05 : 0; warnings.push(rec.goal === 'recomp' ? 'Según tus medidas estás en zona de "recomposición": comiendo en mantenimiento (o muy poco por encima) ganarás músculo y perderás algo de grasa a la vez.' : 'Según tus medidas te sobra algo de grasa: para ganar músculo no hace falta comer de más. Te dejamos las calorías en mantenimiento.'); }
    if (p.objetivo === 'musculo' && bmi >= 27) { adj = 0; warnings.push('Con tu IMC actual puedes ganar músculo comiendo en mantenimiento o con un leve déficit ("recomposición"), sin necesidad de superávit.'); }
    const floor = p.sexo === 'hombre' ? 1500 : 1200;
    const target = Math.max(tdee * (1 + adj), Math.min(bmr, tdee), floor);
    // Para proteína en personas con IMC alto se usa el peso que correspondería a IMC 25
    const refWeight = bmi > 30 ? 25 * h * h : p.peso;
    const protPerKg = { grasa: 2.0, musculo: 1.8, fuerza: 1.8, salud: 1.4 }[p.objetivo] || 1.6;
    const protein = refWeight * protPerKg;
    const fat = (target * 0.27) / 9;
    const carbs = Math.max(0, (target - protein * 4 - fat * 9) / 4);
    const water = p.peso * 35 + 500;
    const bf = bodyFat(p);
    const whtr = p.cintura ? p.cintura / p.altura : null;
    const weeklyChange = p.objetivo === 'grasa' && adj < 0 ? `${(p.peso * 0.005).toFixed(1)}–${(p.peso * 0.01).toFixed(1)} kg de pérdida por semana`
      : p.objetivo === 'musculo' && adj > 0 ? `${(p.peso * 0.0025).toFixed(2)}–${(p.peso * 0.005).toFixed(2)} kg de ganancia por semana` : 'mantener tu peso estable';
    const weeklyText = weeklyChange.replace(/(\d)\.(\d)/g, '$1,$2');
    return { bmi, cat, healthyMin, healthyMax, bmr, tdee, factor, target, protein, protPerKg, refWeight, fat, carbs, water, bf, whtr, warnings, weeklyChange: weeklyText, adj };
  }

  // ---------- Ideas de comidas ----------
  // Valores por 100 g (o 100 ml). u = peso de una unidad (y su nombre), cup = gramos en una taza.
  const FOOD = {
    huevo: { n: 'Huevo', k: 143, p: 12.6, c: 0.7, f: 9.5, u: [50, 'huevo', 'huevos'] },
    clara: { n: 'Claras de huevo', k: 52, p: 11, c: 0.7, f: 0.2, u: [33, 'clara', 'claras'] },
    pollo: { n: 'Pechuga de pollo (cocinada)', k: 165, p: 31, c: 0, f: 3.6, max: 250 },
    res: { n: 'Carne de res magra (cocinada)', k: 200, p: 28, c: 0, f: 9.5, max: 250 },
    pescado: { n: 'Pescado blanco (cocinado)', k: 128, p: 26, c: 0, f: 2.7, max: 280 },
    salmon: { n: 'Salmón (cocinado)', k: 208, p: 22, c: 0, f: 13, max: 220 },
    atun: { n: 'Atún al natural (escurrido)', k: 116, p: 26, c: 0, f: 1, max: 200 },
    yogur: { n: 'Yogur griego natural', k: 70, p: 10, c: 4, f: 2, max: 450, cup: 245 },
    queso: { n: 'Queso fresco', k: 210, p: 17, c: 3, f: 15, max: 80 },
    leche: { n: 'Leche semidesnatada', k: 46, p: 3.3, c: 4.8, f: 1.6, ml: true, cup: 240 },
    whey: { n: 'Proteína en polvo', k: 380, p: 78, c: 8, f: 5, max: 60, scoop: 30 },
    tofu: { n: 'Tofu firme', k: 144, p: 15.6, c: 2.8, f: 8.7, max: 300 },
    lentejas: { n: 'Lentejas (cocidas)', k: 116, p: 9, c: 20, f: 0.4, max: 450, cup: 200 },
    garbanzos: { n: 'Garbanzos (cocidos)', k: 164, p: 8.9, c: 27, f: 2.6, max: 350, cup: 165 },
    frijoles: { n: 'Frijoles (cocidos)', k: 127, p: 8.7, c: 22.8, f: 0.5, max: 350, cup: 175 },
    arroz: { n: 'Arroz (cocido)', k: 130, p: 2.7, c: 28, f: 0.3, max: 550, cup: 160 },
    pasta: { n: 'Pasta (cocida)', k: 158, p: 5.8, c: 31, f: 0.9, max: 500, cup: 140 },
    papa: { n: 'Papa (cocida)', k: 87, p: 1.9, c: 20, f: 0.1, max: 600 },
    batata: { n: 'Batata o camote (cocido)', k: 90, p: 2, c: 21, f: 0.1, max: 600 },
    quinoa: { n: 'Quinoa (cocida)', k: 120, p: 4.4, c: 21, f: 1.9, max: 450, cup: 185 },
    avena: { n: 'Avena en hojuelas', k: 379, p: 13, c: 67, f: 6.5, max: 130, cup: 80 },
    pan: { n: 'Pan integral', k: 250, p: 12, c: 43, f: 3.5, u: [30, 'rebanada', 'rebanadas'] },
    arepa: { n: 'Arepa de maíz', k: 219, p: 4.5, c: 45, f: 2.5, u: [80, 'arepa', 'arepas'] },
    tortilla: { n: 'Tortilla de trigo', k: 300, p: 8, c: 50, f: 8, u: [40, 'tortilla', 'tortillas'] },
    platano: { n: 'Plátano (banana)', k: 89, p: 1.1, c: 23, f: 0.3, u: [120, 'plátano', 'plátanos'], half: true },
    manzana: { n: 'Manzana', k: 52, p: 0.3, c: 14, f: 0.2, u: [180, 'manzana', 'manzanas'] },
    fruta: { n: 'Fruta picada o frutos rojos', k: 50, p: 0.7, c: 12, f: 0.3, cup: 150 },
    verdura: { n: 'Verduras o ensalada', k: 25, p: 1.5, c: 5, f: 0.2 },
    aceite: { n: 'Aceite de oliva', k: 884, p: 0, c: 0, f: 100, u: [10, 'cucharada', 'cucharadas'], half: true },
    aguacate: { n: 'Aguacate', k: 160, p: 2, c: 8.5, f: 14.7, u: [140, 'aguacate', 'aguacates'], quarter: true },
    nueces: { n: 'Frutos secos', k: 600, p: 20, c: 20, f: 50, u: [25, 'puñado', 'puñados'] },
  };
  // Cada plato: P = fuente principal de proteína, C = de hidratos; el resto son cantidades fijas.
  const MEALS = {
    desayuno: [
      { n: 'Huevos revueltos con pan y fruta', P: 'clara', C: 'pan', fix: [['huevo', 100], ['fruta', 150]] },
      { n: 'Avena con leche, proteína y plátano', P: 'whey', C: 'avena', fix: [['leche', 200], ['platano', 60]] },
      { n: 'Yogur griego con avena y frutos rojos', P: 'yogur', C: 'avena', fix: [['fruta', 100]] },
      { n: 'Arepa con huevos y queso', P: 'clara', C: 'arepa', fix: [['huevo', 100], ['queso', 30]] },
    ],
    almuerzo: [
      { n: 'Pollo con arroz y ensalada', P: 'pollo', C: 'arroz', fix: [['verdura', 200], ['aceite', 10]] },
      { n: 'Carne de res con papa, verduras y aguacate', P: 'res', C: 'papa', fix: [['verdura', 200], ['aguacate', 35]] },
      { n: 'Pescado con arroz y verduras', P: 'pescado', C: 'arroz', fix: [['verdura', 200], ['aceite', 10]] },
      { n: 'Pasta con atún y tomate', P: 'atun', C: 'pasta', fix: [['verdura', 150], ['aceite', 10]] },
      { n: 'Pollo con frijoles y arroz', P: 'pollo', C: 'arroz', fix: [['frijoles', 100], ['verdura', 150]] },
    ],
    merienda: [
      { n: 'Yogur griego con fruta', P: 'yogur', C: 'manzana', fix: [] },
      { n: 'Batido de proteína con plátano', P: 'whey', C: 'platano', fix: [['leche', 200]] },
      { n: 'Tostadas con atún', P: 'atun', C: 'pan', fix: [['verdura', 50]] },
      { n: 'Yogur con frutos secos', P: 'yogur', C: 'fruta', fix: [['nueces', 15]] },
    ],
    cena: [
      { n: 'Tortilla de huevos con pan y ensalada', P: 'clara', C: 'pan', fix: [['huevo', 100], ['verdura', 200], ['aceite', 5]] },
      { n: 'Pollo con batata y verduras', P: 'pollo', C: 'batata', fix: [['verdura', 200], ['aceite', 10]] },
      { n: 'Salmón con quinoa y verduras', P: 'salmon', C: 'quinoa', fix: [['verdura', 200]] },
      { n: 'Wraps de pollo con aguacate', P: 'pollo', C: 'tortilla', fix: [['verdura', 100], ['aguacate', 35]] },
    ],
  };
  const MEALS_VEG = {
    desayuno: MEALS.desayuno,
    almuerzo: [
      { n: 'Tofu salteado con arroz y verduras', P: 'tofu', C: 'arroz', fix: [['verdura', 200], ['aceite', 5]] },
      { n: 'Lentejas con arroz y huevo', P: 'lentejas', C: 'arroz', fix: [['huevo', 50], ['verdura', 150]] },
      { n: 'Garbanzos con quinoa, verduras y queso', P: 'garbanzos', C: 'quinoa', fix: [['queso', 40], ['verdura', 150]] },
      { n: 'Pasta con tofu y tomate', P: 'tofu', C: 'pasta', fix: [['verdura', 150], ['aceite', 5]] },
    ],
    merienda: [MEALS.merienda[0], MEALS.merienda[1], MEALS.merienda[3], { n: 'Tostadas con queso fresco y fruta', P: 'queso', C: 'pan', fix: [['fruta', 100]] }],
    cena: [
      MEALS.cena[0],
      { n: 'Tofu con batata y verduras', P: 'tofu', C: 'batata', fix: [['verdura', 200], ['aceite', 5]] },
      { n: 'Quesadillas de frijoles', P: 'frijoles', C: 'tortilla', fix: [['queso', 40], ['verdura', 100]] },
      { n: 'Ensalada de garbanzos con huevo', P: 'garbanzos', C: 'pan', fix: [['huevo', 100], ['verdura', 200], ['aceite', 5]] },
    ],
  };
  const SLOTS = [['desayuno', 'Desayuno', '🌅', 0.25], ['almuerzo', 'Almuerzo', '🍽️', 0.35], ['merienda', 'Merienda', '🍎', 0.12], ['cena', 'Cena', '🌙', 0.28]];

  // Redondea una cantidad a algo fácil de medir (unidades, medias unidades o múltiplos de 5–10 g)
  function roundAmount(id, g) {
    const f = FOOD[id];
    if (f.u) { const step = f.quarter ? 0.25 : f.half ? 0.5 : 1; const n = Math.max(step, Math.round(g / f.u[0] / step) * step); return n * f.u[0]; }
    if (f.scoop) return Math.max(10, Math.round(g / 5) * 5);
    return Math.max(10, Math.round(g / (g < 60 ? 5 : 10)) * (g < 60 ? 5 : 10));
  }
  function amountText(id, g) {
    const f = FOOD[id];
    const frac = (x) => { const w = Math.floor(x), r = Math.round((x - w) * 4) / 4; const fr = { 0.25: '¼', 0.5: '½', 0.75: '¾', 1: '' }[r] || ''; const ww = r === 1 ? w + 1 : w; return `${ww || ''}${fr}` || '¼'; };
    if (f.u) { const n = g / f.u[0]; return `${frac(n)} ${n > 1 ? f.u[2] : f.u[1]}`; }
    let t = `${Math.round(g)} ${f.ml ? 'ml' : 'g'}`;
    if (f.scoop) t += ` (≈ ${frac(g / f.scoop)} cacito${g / f.scoop > 1 ? 's' : ''})`;
    else if (f.cup && g >= f.cup * 0.2) t += ` (≈ ${frac(g / f.cup)} taza${g / f.cup > 1.1 ? 's' : ''})`;
    return t;
  }
  function solveMeal(m, kcal, prot, scale = 1) {
    const P = FOOD[m.P], C = FOOD[m.C];
    let k = kcal, p = prot;
    const fix = m.fix.map(([id, g]) => [id, id === 'verdura' ? g : roundAmount(id, g * scale)]);
    fix.forEach(([id, g]) => { k -= FOOD[id].k * g / 100; p -= FOOD[id].p * g / 100; });
    // P.p·x + C.p·y = p ; P.k·x + C.k·y = k   (x, y en gramos/100)
    const det = P.p * C.k - C.p * P.k;
    let x = det ? (p * C.k - C.p * k) / det : p / P.p, y = det ? (P.p * k - P.k * p) / det : 0;
    const minP = (P.u ? P.u[0] : P.scoop ? 20 : 80) / 100, maxP = (P.max || (P.u ? P.u[0] * 8 : 300)) / 100;
    const minC = (C.u ? C.u[0] * (C.half ? 0.5 : 1) : C.cup ? 80 : 60) / 100, maxC = (C.max || (C.u ? C.u[0] * 5 : 400)) / 100;
    x = Math.min(maxP, Math.max(minP, x));
    y = (k - P.k * x) / C.k;
    if (y < minC) { y = minC; x = Math.min(maxP, Math.max(minP, (k - C.k * y) / P.k)); }
    y = Math.min(maxC, Math.max(minC, y));
    const items = [[m.P, roundAmount(m.P, x * 100)], [m.C, roundAmount(m.C, y * 100)], ...fix];
    const tot = { k: 0, p: 0, c: 0, f: 0 };
    items.forEach(([id, g]) => ['k', 'p', 'c', 'f'].forEach((q) => { tot[q] += FOOD[id][q] * g / 100; }));
    return { name: m.n, items: items.map(([id, g]) => ({ id, name: FOOD[id].n, g, text: amountText(id, g) })), ...tot };
  }
  // Menú de un día que cuadra (aproximadamente) con tus calorías y proteína
  function mealPlan(kcal, protein, opts = {}) {
    const lib = opts.veg ? MEALS_VEG : MEALS, seed = Math.abs(opts.seed || 0);
    const picks = SLOTS.map(([slot], i) => { const list = lib[slot]; return list[(seed + i * 3 + Math.floor(seed / list.length)) % list.length]; });
    // Se resuelve cada comida y se corrige el total del día unas cuantas veces (el redondeo y los topes desvían un poco)
    let fk = 1, fp = 1, meals, tot;
    for (let it = 0; it < 4; it++) {
      meals = SLOTS.map(([slot, label, icon, share], i) => ({ slot, label, icon, ...solveMeal(picks[i], kcal * share * fk, protein * share * fp, Math.min(1.5, Math.max(0.5, kcal / 2200))) }));
      tot = { k: 0, p: 0, c: 0, f: 0 };
      meals.forEach((m) => ['k', 'p', 'c', 'f'].forEach((q) => { tot[q] += m[q]; }));
      if (Math.abs(tot.k - kcal) / kcal < 0.03 && Math.abs(tot.p - protein) / protein < 0.05) break;
      fk *= Math.min(1.25, Math.max(0.8, kcal / tot.k)); fp *= Math.min(1.25, Math.max(0.8, protein / tot.p));
    }
    return { meals, ...tot };
  }

  const API = { generatePlan, nutrition, recommendGoal, mealPlan, LABELS, SPLITS, candidates, WEEKDAYS };
  if (typeof module !== 'undefined' && module.exports) module.exports = API;
  else root.GymLogic = API;
})(typeof window !== 'undefined' ? window : globalThis);
