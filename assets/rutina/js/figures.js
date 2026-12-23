// Animaciones propias para los ejercicios que no tienen foto.
// Dibuja una persona con volumen (piel, camiseta, shorts, zapatillas, pelo y cara) que se mueve entre poses clave.
//
// Cada pose define articulaciones en un lienzo de 200×134 (suelo en y=120):
//   head, neck (hombros), hip, e1/h1 (codo/mano cercanos), e2/h2 (lejanos), k1/f1 (rodilla/tobillo cercanos), k2/f2 (lejanos).
// Si faltan e2/h2/k2/f2 se usan los cercanos (vista de perfil, extremidades superpuestas).
// face: 1 mira a la derecha, -1 a la izquierda, 0 de frente.
(function (root) {
  const FIG = {
    flexiones_pica: {
      label: 'Cadera arriba en "V"; baja la cabeza hacia el suelo delante de las manos',
      face: 1, props: [{ t: 'floor' }, { t: 'mat', x1: 44, x2: 156 }],
      poses: [
        { head: [128, 96], neck: [121, 89], hip: [92, 50], e1: [126, 104], h1: [131, 118], k1: [76, 84], f1: [61, 116] },
        { head: [134, 110], neck: [125, 102], hip: [94, 56], e1: [114, 106], h1: [131, 118], k1: [77, 87], f1: [61, 116] },
      ],
    },
    remo_toalla: {
      label: 'Inclinado hacia atrás con la toalla sujeta a la puerta; tira acercando el pecho',
      face: 1, props: [{ t: 'floor' }, { t: 'door', x: 174 }, { t: 'towel', from: [175, 66], to: 'h1' }],
      poses: [
        { head: [76, 47], neck: [86, 56], hip: [118, 88], e1: [113, 61], h1: [139, 66], k1: [134, 104], f1: [148, 116] },
        { head: [100, 39], neck: [108, 49], hip: [126, 86], e1: [104, 67], h1: [133, 61], k1: [138, 102], f1: [148, 116] },
      ],
    },
    ytw: {
      label: 'Boca abajo, despega los brazos del suelo apretando las escápulas',
      face: 1, props: [{ t: 'floor' }, { t: 'mat', x1: 14, x2: 190 }],
      poses: [
        { head: [149, 105], neck: [137, 109], hip: [86, 111], e1: [159, 113], h1: [180, 114], k1: [57, 113], f1: [30, 113] },
        { head: [150, 103], neck: [137, 108], hip: [86, 111], e1: [157, 99], h1: [178, 90], k1: [57, 113], f1: [30, 113] },
      ],
    },
    puente_pies_elevados: {
      label: 'Talones sobre una silla; sube la cadera hasta alinear hombros, cadera y rodillas',
      face: 1, props: [{ t: 'floor' }, { t: 'mat', x1: 14, x2: 140 }, { t: 'chair', x: 146, y: 98 }],
      poses: [
        { head: [26, 110], neck: [40, 113], hip: [94, 112], e1: [60, 116], h1: [80, 117], k1: [126, 89], f1: [154, 93] },
        { head: [26, 109], neck: [40, 111], hip: [100, 86], e1: [60, 116], h1: [80, 117], k1: [130, 79], f1: [154, 93] },
      ],
    },
    curl_mochila: {
      label: 'Codos pegados al cuerpo; sube la mochila flexionando solo el codo',
      face: 1, props: [{ t: 'floor' }, { t: 'bag', at: 'h1' }],
      poses: [
        { head: [100, 16], neck: [100, 29], hip: [100, 72], e1: [102, 51], h1: [104, 73], k1: [101, 96], f1: [100, 116] },
        { head: [100, 16], neck: [100, 29], hip: [100, 72], e1: [102, 51], h1: [121, 37], k1: [101, 96], f1: [100, 116] },
      ],
    },
    bird_dog: {
      label: 'En cuadrupedia, estira el brazo y la pierna contraria sin mover la cadera',
      face: 1, props: [{ t: 'floor' }, { t: 'mat', x1: 14, x2: 190 }],
      poses: [
        { head: [152, 75], neck: [140, 82], hip: [72, 84], e1: [140, 101], h1: [140, 117], e2: [140, 101], h2: [140, 117], k1: [72, 116], f1: [42, 116], k2: [72, 116], f2: [42, 116] },
        { head: [152, 75], neck: [140, 82], hip: [72, 84], e1: [140, 101], h1: [140, 117], e2: [162, 78], h2: [184, 74], k1: [72, 116], f1: [42, 116], k2: [46, 82], f2: [20, 80] },
      ],
    },
    sentadilla_pared: {
      label: 'Espalda apoyada en la pared; baja hasta ~90° de rodilla y aguanta',
      face: 1, props: [{ t: 'floor' }, { t: 'wall', x: 44 }],
      poses: [
        { head: [54, 17], neck: [53, 29], hip: [53, 72], e1: [57, 50], h1: [61, 70], k1: [56, 95], f1: [58, 116] },
        { head: [53, 39], neck: [52, 51], hip: [53, 92], e1: [61, 70], h1: [72, 84], k1: [90, 92], f1: [90, 116] },
        { head: [53, 39], neck: [52, 51], hip: [53, 92], e1: [61, 70], h1: [72, 84], k1: [90, 92], f1: [90, 116] },
      ],
    },
    paseo_maleta: {
      label: 'Peso en una sola mano; camina erguido sin inclinarte hacia el peso',
      face: 1, props: [{ t: 'floor' }, { t: 'dumbbell', at: 'h1' }],
      poses: [
        { head: [100, 16], neck: [100, 29], hip: [100, 72], e1: [100, 51], h1: [100, 73], e2: [106, 50], h2: [112, 68], k1: [110, 94], f1: [117, 116], k2: [94, 96], f2: [85, 116] },
        { head: [100, 16], neck: [100, 29], hip: [100, 72], e1: [100, 51], h1: [100, 73], e2: [94, 50], h2: [88, 68], k1: [94, 96], f1: [85, 116], k2: [110, 94], f2: [117, 116] },
      ],
    },
    saltos_tijera: {
      label: 'Salta abriendo piernas y subiendo los brazos; vuelve a cerrar',
      face: 0, props: [{ t: 'floor' }],
      poses: [
        { head: [100, 18], neck: [100, 31], hip: [100, 73], e1: [90, 51], h1: [88, 71], e2: [110, 51], h2: [112, 71], k1: [96, 96], f1: [95, 116], k2: [104, 96], f2: [105, 116] },
        { head: [100, 12], neck: [100, 25], hip: [100, 67], e1: [81, 14], h1: [84, 0], e2: [119, 14], h2: [116, 0], k1: [87, 90], f1: [76, 112], k2: [113, 90], f2: [124, 112] },
      ],
    },
    burpees: {
      label: 'Agáchate, pies atrás a plancha, vuelve a agacharte y salta',
      face: 1, props: [{ t: 'floor' }, { t: 'mat', x1: 30, x2: 170 }],
      poses: [
        { head: [100, 17], neck: [100, 30], hip: [100, 72], e1: [101, 51], h1: [102, 72], k1: [101, 95], f1: [100, 116] },
        { head: [126, 64], neck: [118, 72], hip: [92, 95], e1: [124, 95], h1: [126, 117], k1: [116, 98], f1: [100, 116] },
        { head: [148, 92], neck: [136, 97], hip: [96, 104], e1: [137, 108], h1: [138, 117], k1: [72, 110], f1: [48, 116] },
        { head: [126, 64], neck: [118, 72], hip: [92, 95], e1: [124, 95], h1: [126, 117], k1: [116, 98], f1: [100, 116] },
        { head: [100, 9], neck: [100, 22], hip: [100, 64], e1: [102, 4], h1: [104, -12], k1: [101, 87], f1: [100, 108] },
      ],
    },
    marcha_rodillas: {
      label: 'Sube las rodillas a la altura de la cadera, alternando, sin saltar',
      face: 1, props: [{ t: 'floor' }],
      poses: [
        { head: [100, 16], neck: [100, 29], hip: [100, 72], e1: [109, 47], h1: [120, 37], e2: [93, 50], h2: [87, 66], k1: [121, 72], f1: [119, 95], k2: [100, 95], f2: [100, 116] },
        { head: [100, 16], neck: [100, 29], hip: [100, 72], e1: [93, 50], h1: [87, 66], e2: [109, 47], h2: [120, 37], k1: [100, 95], f1: [100, 116], k2: [121, 72], f2: [119, 95] },
      ],
    },
    // ---------- Calentamiento ----------
    circulos_brazos: {
      label: 'Brazos estirados a los lados; dibuja círculos pequeños y luego grandes',
      face: 0, lin: 1, seg: 0.32, props: [{ t: 'floor' }],
      poses: [
        { head: [100, 18], neck: [100, 31], hip: [100, 73], e1: [70.5, 29.5], h1: [52.0, 26.0], e2: [129.5, 29.5], h2: [148.0, 26.0], k1: [96, 96], f1: [95, 116], k2: [104, 96], f2: [105, 116] },
        { head: [100, 18], neck: [100, 31], hip: [100, 73], e1: [68.0, 30.5], h1: [47.1, 28.1], e2: [132.0, 30.5], h2: [152.9, 28.1], k1: [96, 96], f1: [95, 116], k2: [104, 96], f2: [105, 116] },
        { head: [100, 18], neck: [100, 31], hip: [100, 73], e1: [67.0, 33.0], h1: [45.0, 33.0], e2: [133.0, 33.0], h2: [155.0, 33.0], k1: [96, 96], f1: [95, 116], k2: [104, 96], f2: [105, 116] },
        { head: [100, 18], neck: [100, 31], hip: [100, 73], e1: [68.0, 35.5], h1: [47.1, 37.9], e2: [132.0, 35.5], h2: [152.9, 37.9], k1: [96, 96], f1: [95, 116], k2: [104, 96], f2: [105, 116] },
        { head: [100, 18], neck: [100, 31], hip: [100, 73], e1: [70.5, 36.5], h1: [52.0, 40.0], e2: [129.5, 36.5], h2: [148.0, 40.0], k1: [96, 96], f1: [95, 116], k2: [104, 96], f2: [105, 116] },
        { head: [100, 18], neck: [100, 31], hip: [100, 73], e1: [73.0, 35.5], h1: [56.9, 37.9], e2: [127.0, 35.5], h2: [143.1, 37.9], k1: [96, 96], f1: [95, 116], k2: [104, 96], f2: [105, 116] },
        { head: [100, 18], neck: [100, 31], hip: [100, 73], e1: [74.0, 33.0], h1: [59.0, 33.0], e2: [126.0, 33.0], h2: [141.0, 33.0], k1: [96, 96], f1: [95, 116], k2: [104, 96], f2: [105, 116] },
        { head: [100, 18], neck: [100, 31], hip: [100, 73], e1: [73.0, 30.5], h1: [56.9, 28.1], e2: [127.0, 30.5], h2: [143.1, 28.1], k1: [96, 96], f1: [95, 116], k2: [104, 96], f2: [105, 116] },
      ],
    },
    retraccion_escapulas: {
      label: 'Brazos al frente; lleva los codos atrás juntando las escápulas',
      face: 1, props: [{ t: 'floor' }],
      poses: [
        { head: [100, 16], neck: [100, 29], hip: [100, 72], e1: [121, 33], h1: [142, 33], k1: [101, 95], f1: [100, 116] },
        { head: [99, 17], neck: [98, 30], hip: [100, 72], e1: [80, 40], h1: [99, 33], k1: [101, 95], f1: [100, 116] },
        { head: [99, 17], neck: [98, 30], hip: [100, 72], e1: [80, 40], h1: [99, 33], k1: [101, 95], f1: [100, 116] },
      ],
    },
    balanceo_pierna: {
      label: 'Apoyado en la pared, balancea la pierna adelante y atrás sin arquear la espalda',
      face: 1, props: [{ t: 'floor' }, { t: 'wall', x: 150, side: 'r' }],
      poses: [
        { head: [100, 16], neck: [100, 29], hip: [100, 72], e1: [121, 40], h1: [143, 44], k1: [118, 86], f1: [136, 98], k2: [100, 95], f2: [100, 116] },
        { head: [100, 16], neck: [100, 29], hip: [100, 72], e1: [121, 40], h1: [143, 44], k1: [84, 88], f1: [70, 104], k2: [100, 95], f2: [100, 116] },
      ],
    },
    movilidad_tobillo: {
      label: 'Pie cerca de la pared; lleva la rodilla a tocarla sin despegar el talón',
      face: 1, props: [{ t: 'floor' }, { t: 'wall', x: 158, side: 'r' }],
      poses: [
        { head: [129, 22], neck: [126, 35], hip: [120, 78], e1: [140, 48], h1: [155, 50], k1: [140, 95], f1: [146, 116], k2: [106, 98], f2: [96, 116] },
        { head: [139, 24], neck: [136, 37], hip: [130, 80], e1: [143, 56], h1: [155, 50], k1: [151, 95], f1: [146, 116], k2: [111, 99], f2: [96, 116] },
      ],
    },
    gato_vaca: {
      label: 'En cuadrupedia: redondea la espalda mirando al ombligo y luego arquéala mirando al frente',
      face: 1, seg: 1.6, props: [{ t: 'floor' }, { t: 'mat', x1: 14, x2: 190 }],
      poses: [
        { head: [146, 94], neck: [140, 78], hip: [72, 79], e1: [140, 98], h1: [140, 117], k1: [72, 116], f1: [42, 116] },
        { head: [155, 67], neck: [140, 86], hip: [72, 87], e1: [140, 102], h1: [140, 117], k1: [72, 116], f1: [42, 116] },
      ],
    },
    // ---------- Estiramientos (vuelta a la calma) ----------
    estiramiento_cuadriceps: {
      label: 'De pie, lleva el talón al glúteo con las rodillas juntas; cadera hacia delante',
      face: 1, seg: 2, props: [{ t: 'floor' }],
      poses: [
        { head: [100, 16], neck: [100, 29], hip: [100, 72], e1: [93, 52], h1: [86, 77], e2: [118, 40], h2: [138, 44], k1: [99, 96], f1: [85, 77], k2: [101, 95], f2: [100, 116] },
        { head: [101, 16], neck: [101, 29], hip: [101, 72], e1: [91, 52], h1: [82, 74], e2: [119, 40], h2: [139, 43], k1: [97, 97], f1: [82, 74], k2: [101, 95], f2: [100, 116] },
      ],
    },
    estiramiento_isquios: {
      label: 'Sentado con las piernas estiradas, inclínate desde la cadera hacia los pies',
      face: 1, seg: 2.2, props: [{ t: 'floor' }, { t: 'mat', x1: 50, x2: 160 }],
      poses: [
        { head: [113, 66], neck: [105, 77], hip: [80, 111], e1: [113, 94], h1: [121, 106], k1: [104, 113], f1: [128, 113] },
        { head: [124, 76], neck: [113, 84], hip: [80, 111], e1: [119, 97], h1: [128, 107], k1: [104, 113], f1: [128, 113] },
      ],
    },
    estiramiento_gemelo: {
      label: 'Manos en la pared, pierna de atrás estirada y talón apoyado en el suelo',
      face: 1, seg: 2, props: [{ t: 'floor' }, { t: 'wall', x: 164, side: 'r' }],
      poses: [
        { head: [140, 30], neck: [134, 42], hip: [114, 76], e1: [148, 56], h1: [161, 40], k1: [134, 96], f1: [140, 116], k2: [99, 96], f2: [84, 116] },
        { head: [144, 32], neck: [138, 44], hip: [118, 78], e1: [151, 58], h1: [161, 40], k1: [137, 97], f1: [140, 116], k2: [101, 97], f2: [84, 116] },
      ],
    },
    estiramiento_pecho: {
      label: 'Antebrazo apoyado en la pared a la altura del hombro; gira el pecho hacia fuera',
      face: 1, seg: 2, props: [{ t: 'floor' }, { t: 'wall', x: 76 }],
      poses: [
        { head: [101, 16], neck: [100, 29], hip: [100, 72], e1: [80, 32], h1: [80, 11], e2: [102, 51], h2: [104, 72], k1: [108, 94], f1: [114, 116], k2: [96, 95], f2: [90, 116] },
        { head: [107, 17], neck: [105, 30], hip: [102, 72], e1: [80, 32], h1: [80, 11], e2: [107, 52], h2: [108, 73], k1: [110, 94], f1: [114, 116], k2: [97, 95], f2: [90, 116] },
      ],
    },
    estiramiento_lateral: {
      label: 'Brazos arriba, inclínate hacia un lado sin girar el tronco; luego al otro',
      face: 0, seg: 1.4, props: [{ t: 'floor' }],
      poses: [
        { head: [100, 18], neck: [100, 31], hip: [100, 73], e1: [92, 10], h1: [96, -10], e2: [108, 10], h2: [104, -10], k1: [96, 96], f1: [95, 116], k2: [104, 96], f2: [105, 116] },
        { head: [112, 20], neck: [108, 32], hip: [100, 73], e1: [100, 11], h1: [108, -8], e2: [118, 14], h2: [118, -6], k1: [96, 96], f1: [95, 116], k2: [104, 96], f2: [105, 116] },
        { head: [112, 20], neck: [108, 32], hip: [100, 73], e1: [100, 11], h1: [108, -8], e2: [118, 14], h2: [118, -6], k1: [96, 96], f1: [95, 116], k2: [104, 96], f2: [105, 116] },
        { head: [100, 18], neck: [100, 31], hip: [100, 73], e1: [92, 10], h1: [96, -10], e2: [108, 10], h2: [104, -10], k1: [96, 96], f1: [95, 116], k2: [104, 96], f2: [105, 116] },
        { head: [88, 20], neck: [92, 32], hip: [100, 73], e1: [82, 14], h1: [82, -6], e2: [100, 11], h2: [92, -8], k1: [96, 96], f1: [95, 116], k2: [104, 96], f2: [105, 116] },
        { head: [88, 20], neck: [92, 32], hip: [100, 73], e1: [82, 14], h1: [82, -6], e2: [100, 11], h2: [92, -8], k1: [96, 96], f1: [95, 116], k2: [104, 96], f2: [105, 116] },
      ],
    },
    postura_nino: {
      label: 'De rodillas, siéntate sobre los talones y estira los brazos al frente; respira lento',
      face: 1, seg: 2.4, props: [{ t: 'floor' }, { t: 'mat', x1: 50, x2: 176 }],
      poses: [
        { head: [128, 109], neck: [116, 105], hip: [76, 103], e1: [138, 113], h1: [160, 115], k1: [96, 114], f1: [70, 115] },
        { head: [129, 106], neck: [117, 101], hip: [78, 98], e1: [139, 111], h1: [160, 115], k1: [96, 114], f1: [70, 115] },
      ],
    },
    // ---------- Ejercicios en casa sin foto ----------
    press_mochila: {
      label: 'Mochila a la altura del pecho; empújala por encima de la cabeza sin arquear la espalda',
      face: 1, props: [{ t: 'floor' }, { t: 'bag', at: 'h1' }],
      poses: [
        { head: [100, 16], neck: [100, 29], hip: [100, 72], e1: [105, 50], h1: [112, 33], k1: [101, 95], f1: [100, 116] },
        { head: [100, 16], neck: [100, 29], hip: [100, 72], e1: [102, 8], h1: [103, -12], k1: [101, 95], f1: [100, 116] },
      ],
    },
    remo_mochila: {
      label: 'Torso inclinado y espalda recta; tira de la mochila hacia el ombligo',
      face: 1, props: [{ t: 'floor' }, { t: 'bag', at: 'h1' }],
      poses: [
        { head: [133, 33], neck: [122, 38], hip: [92, 68], e1: [124, 60], h1: [126, 82], k1: [97, 93], f1: [92, 116] },
        { head: [133, 33], neck: [122, 38], hip: [92, 68], e1: [104, 48], h1: [106, 69], k1: [97, 93], f1: [92, 116] },
      ],
    },
    sentadilla_mochila: {
      label: 'Mochila abrazada al pecho; baja como si te sentaras y sube empujando el suelo',
      face: 1, props: [{ t: 'floor' }, { t: 'bag', at: 'h1' }],
      poses: [
        { head: [100, 16], neck: [100, 29], hip: [100, 72], e1: [104, 48], h1: [114, 44], k1: [101, 95], f1: [100, 116] },
        { head: [107, 42], neck: [102, 55], hip: [84, 94], e1: [106, 74], h1: [120, 62], k1: [108, 94], f1: [100, 116] },
      ],
    },
    pmr_mochila: {
      label: 'Rodillas un poco dobladas; lleva la cadera atrás bajando la mochila pegada a las piernas',
      face: 1, props: [{ t: 'floor' }, { t: 'bag', at: 'h1' }],
      poses: [
        { head: [100, 16], neck: [100, 29], hip: [100, 72], e1: [101, 51], h1: [102, 72], k1: [103, 95], f1: [100, 116] },
        { head: [136, 43], neck: [124, 48], hip: [88, 70], e1: [124, 70], h1: [123, 91], k1: [98, 94], f1: [100, 116] },
      ],
    },
    gemelo_una_pierna: {
      label: 'Apoyado en la pared y sobre una pierna, sube el talón lo más alto posible',
      face: 1, props: [{ t: 'floor' }, { t: 'wall', x: 146, side: 'r' }],
      poses: [
        { head: [100, 16], neck: [100, 29], hip: [100, 72], e1: [121, 42], h1: [143, 40], k1: [97, 96], f1: [84, 102], k2: [101, 95], f2: [100, 116] },
        { head: [100, 10], neck: [100, 23], hip: [100, 66], e1: [121, 38], h1: [143, 40], k1: [97, 90], f1: [84, 96], k2: [101, 89], f2: [102, 110] },
      ],
    },
    caminata_oso: {
      label: 'Rodillas a dos dedos del suelo; avanza moviendo a la vez mano y pie contrarios',
      face: 1, seg: 0.6, props: [{ t: 'floor' }],
      poses: [
        { head: [150, 78], neck: [138, 84], hip: [72, 86], e1: [146, 100], h1: [150, 117], e2: [134, 101], h2: [132, 117], k1: [76, 107], f1: [50, 115], k2: [88, 106], f2: [60, 115] },
        { head: [150, 78], neck: [138, 84], hip: [72, 86], e1: [134, 101], h1: [132, 117], e2: [146, 100], h2: [150, 117], k1: [88, 106], f1: [60, 115], k2: [76, 107], f2: [50, 115] },
      ],
    },
    boxeo_sombra: {
      label: 'Guardia alta; golpes rectos alternando brazos y volviendo siempre a la guardia',
      face: 1, seg: 0.45, props: [{ t: 'floor' }],
      poses: [
        { head: [104, 16], neck: [102, 29], hip: [100, 72], e1: [110, 47], h1: [118, 30], e2: [104, 48], h2: [114, 28], k1: [108, 95], f1: [113, 116], k2: [94, 95], f2: [88, 116] },
        { head: [106, 16], neck: [104, 29], hip: [100, 72], e1: [125, 31], h1: [147, 30], e2: [104, 48], h2: [114, 28], k1: [108, 95], f1: [113, 116], k2: [94, 95], f2: [88, 116] },
        { head: [104, 16], neck: [102, 29], hip: [100, 72], e1: [110, 47], h1: [118, 30], e2: [104, 48], h2: [114, 28], k1: [108, 95], f1: [113, 116], k2: [94, 95], f2: [88, 116] },
        { head: [106, 16], neck: [104, 29], hip: [100, 72], e1: [110, 47], h1: [118, 30], e2: [125, 32], h2: [147, 31], k1: [108, 95], f1: [113, 116], k2: [94, 95], f2: [88, 116] },
      ],
    },
    elev_lateral_mochila: {
      label: 'Sube el brazo hacia el lado hasta la altura del hombro, sin inclinar el cuerpo',
      face: 0, props: [{ t: 'floor' }, { t: 'bag', at: 'h1' }],
      poses: [
        { head: [100, 18], neck: [100, 31], hip: [100, 73], e1: [91, 52], h1: [89, 72], e2: [112, 50], h2: [106, 66], k1: [96, 96], f1: [95, 116], k2: [104, 96], f2: [105, 116] },
        { head: [100, 18], neck: [100, 31], hip: [100, 73], e1: [70, 33], h1: [49, 36], e2: [112, 50], h2: [106, 66], k1: [96, 96], f1: [95, 116], k2: [104, 96], f2: [105, 116] },
      ],
    },
    sentadilla_talones_corporal: {
      label: 'Talones elevados y torso recto; deja que las rodillas avancen al bajar',
      face: 1, props: [{ t: 'floor' }],
      poses: [
        { head: [100, 16], neck: [100, 29], hip: [100, 72], e1: [118, 36], h1: [139, 38], k1: [103, 95], f1: [102, 114] },
        { head: [101, 38], neck: [100, 51], hip: [94, 93], e1: [119, 55], h1: [140, 56], k1: [117, 94], f1: [104, 114] },
      ],
    },
  };

  // ---------- Geometría ----------
  const add = (a, b) => [a[0] + b[0], a[1] + b[1]];
  const sub = (a, b) => [a[0] - b[0], a[1] - b[1]];
  const mul = (a, k) => [a[0] * k, a[1] * k];
  const len = (a) => Math.hypot(a[0], a[1]) || 1;
  const unit = (a) => mul(a, 1 / len(a));
  const perp = (a) => [-a[1], a[0]];
  const lerp = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t];
  const f1 = (n) => Math.round(n * 10) / 10;

  // Segmento con volumen: cápsula que se estrecha de radio ra (en a) a rb (en b)
  function capsule(a, b, ra, rb, fill) {
    const n = perp(unit(sub(b, a)));
    const a1 = add(a, mul(n, ra)), a2 = sub(a, mul(n, ra)), b1 = add(b, mul(n, rb)), b2 = sub(b, mul(n, rb));
    return `<path fill="${fill}" d="M${f1(a1[0])},${f1(a1[1])}L${f1(b1[0])},${f1(b1[1])}A${rb},${rb} 0 0 0 ${f1(b2[0])},${f1(b2[1])}L${f1(a2[0])},${f1(a2[1])}A${ra},${ra} 0 0 0 ${f1(a1[0])},${f1(a1[1])}Z"/>`;
  }
  const circle = (c, r, fill, extra = '') => `<circle cx="${f1(c[0])}" cy="${f1(c[1])}" r="${r}" fill="${fill}"${extra}/>`;

  const C = {
    skin: '#e7b08a', skinFar: '#c58f68', skinShade: '#d39c76',
    shirt: '#4f7cff', shirtFar: '#3a60d0', shorts: '#232a36', shortsFar: '#181e28',
    shoe: '#f1f3f6', shoeFar: '#c9ced6', sole: '#9aa3b0', hair: '#2b1d14', eye: '#1b1b1b',
  };

  // ---------- Accesorios ----------
  function drawProps(f, pose, layer) {
    return f.props.map((pr) => {
      if (layer === 'back') {
        if (pr.t === 'floor') return '<rect x="-200" y="120" width="600" height="60" fill="#1c212a"/><line x1="-200" y1="120" x2="400" y2="120" stroke="#353c4a" stroke-width="1.5"/>';
        if (pr.t === 'mat') return `<rect x="${pr.x1}" y="117.5" width="${pr.x2 - pr.x1}" height="3" rx="1.5" fill="#2f6f5a"/>`;
        if (pr.t === 'wall' && pr.side === 'r') return `<rect x="${pr.x}" y="-100" width="400" height="220" fill="#2a303b"/><rect x="${pr.x}" y="-100" width="3" height="220" fill="#3a4250"/>`;
        if (pr.t === 'wall') return `<rect x="-200" y="-100" width="${pr.x + 200}" height="220" fill="#2a303b"/><rect x="${pr.x - 3}" y="-100" width="3" height="220" fill="#3a4250"/>`;
        if (pr.t === 'door') return `<rect x="${pr.x - 3}" y="2" width="29" height="118" fill="#3a4250"/><rect x="${pr.x}" y="5" width="23" height="115" fill="#5b4636"/><rect x="${pr.x + 3}" y="10" width="17" height="44" rx="1" fill="#4e3b2d"/><rect x="${pr.x + 3}" y="72" width="17" height="44" rx="1" fill="#4e3b2d"/><circle cx="${pr.x + 2.5}" cy="66" r="2.6" fill="#d1d5db"/>`;
        if (pr.t === 'chair') return `<rect x="${pr.x}" y="${pr.y}" width="40" height="6" rx="2" fill="#7a5a43"/><rect x="${pr.x + 3}" y="${pr.y + 6}" width="4" height="${120 - pr.y - 6}" fill="#5e4433"/><rect x="${pr.x + 33}" y="${pr.y + 6}" width="4" height="${120 - pr.y - 6}" fill="#5e4433"/><rect x="${pr.x + 33}" y="${pr.y - 34}" width="5" height="34" rx="2" fill="#6b4e3a"/>`;
        if (pr.t === 'towel') {
          const h = pose[pr.to], mid = lerp(pr.from, h, 0.5);
          return `<path d="M${pr.from[0]},${pr.from[1]} Q${f1(mid[0])},${f1(mid[1] + 3)} ${f1(h[0])},${f1(h[1])}" stroke="#f8fafc" stroke-width="4" fill="none" stroke-linecap="round"/>`;
        }
        return '';
      }
      if (pr.t === 'bag') {
        const h = pose[pr.at];
        return `<g transform="translate(${f1(h[0] - 8)},${f1(h[1] - 3)})"><rect width="16" height="19" rx="5" fill="#ef6b4a"/><rect x="3" y="9" width="10" height="7" rx="2" fill="#d85638"/><path d="M5 1 Q8 -4 11 1" stroke="#b4442b" stroke-width="2" fill="none"/></g>`;
      }
      if (pr.t === 'dumbbell') {
        const h = pose[pr.at];
        return `<g transform="translate(${f1(h[0])},${f1(h[1])})"><rect x="-1.6" y="-8" width="3.2" height="16" fill="#9ca3af"/><rect x="-5" y="-12" width="10" height="5" rx="1.5" fill="#4b5563"/><rect x="-5" y="7" width="10" height="5" rx="1.5" fill="#4b5563"/></g>`;
      }
      return '';
    }).join('');
  }

  // ---------- Persona ----------
  function drawPerson(f, p) {
    const front = f.face === 0;
    const face = front ? 1 : f.face;
    const out = [];
    const torsoDir = unit(sub(p.hip, p.neck));
    const shoulder = add(p.neck, mul(torsoDir, 2)); // hombro un poco por debajo de la base del cuello

    const arm = (e, h, far) => {
      const sk = far && !front ? C.skinFar : C.skin;
      out.push(capsule(shoulder, e, 3.7, 3.1, sk), capsule(e, h, 3.1, 2.4, sk), circle(h, 3, sk));
      out.push(capsule(shoulder, lerp(shoulder, e, 0.45), 4.4, 4.1, far && !front ? C.shirtFar : C.shirt)); // manga
    };
    const leg = (k, a, far) => {
      const dark = far && !front;
      const sk = dark ? C.skinFar : C.skin;
      out.push(capsule(p.hip, k, 5.6, 4.3, sk), capsule(k, a, 4.2, 3.1, sk));
      out.push(capsule(p.hip, lerp(p.hip, k, front ? 0.38 : 0.45), 6, 5.2, dark ? C.shortsFar : C.shorts)); // shorts
      // Zapatilla: hacia delante, perpendicular a la espinilla (de frente: hacia abajo y un poco afuera)
      const s = unit(sub(a, k));
      let dir = front ? unit([a[0] < p.hip[0] ? -0.5 : 0.5, 1]) : mul([s[1], -s[0]], face);
      const toe = add(a, mul(dir, front ? 5 : 9));
      const heel = sub(a, mul(dir, front ? 1 : 2.5));
      out.push(capsule(heel, toe, 3.3, 2.8, dark ? C.shoeFar : C.shoe));
    };

    // Orden: extremidades lejanas, torso, cercanas
    if (!front) { leg(p.k2, p.f2, true); arm(p.e2, p.h2, true); }
    else { leg(p.k2, p.f2, false); leg(p.k1, p.f1, false); }
    // Torso (camiseta) y cintura (shorts)
    const tw = front ? 10.5 : 8.2, hw = front ? 8.6 : 7.4;
    out.push(capsule(shoulder, p.hip, tw, hw, C.shirt));
    out.push(capsule(lerp(shoulder, p.hip, 0.86), p.hip, hw + 0.3, hw + 0.1, C.shorts));
    // Cuello
    const up = unit(sub(p.head, p.neck));
    out.push(capsule(p.neck, add(p.neck, mul(up, 6)), 3.3, 3.1, C.skinShade));
    if (!front) { leg(p.k1, p.f1, false); }
    // Cabeza: pelo detrás/arriba, cara hacia donde mira
    const fw = front ? [0, 0] : mul(perp(up), face); // vector "hacia delante" de la cara
    out.push(circle(p.head, 8.4, C.skin));
    out.push(circle(add(add(p.head, mul(fw, -1.8)), mul(up, 1.9)), 8.2, C.hair));
    out.push(circle(add(add(p.head, mul(fw, 1.6)), mul(up, -1.1)), 7.2, C.skin));
    if (front) {
      const side = perp(up);
      out.push(circle(add(add(p.head, mul(side, 2.8)), mul(up, -0.5)), 1.05, C.eye), circle(add(add(p.head, mul(side, -2.8)), mul(up, -0.5)), 1.05, C.eye));
    } else {
      out.push(circle(add(p.head, mul(fw, -0.6)), 1.9, C.skinShade)); // oreja
      out.push(circle(add(add(p.head, mul(fw, 4.9)), mul(up, 0.4)), 1.1, C.eye)); // ojo
    }
    // Brazos cercanos por encima del torso
    if (!front) arm(p.e1, p.h1, false);
    else { arm(p.e1, p.h1, false); arm(p.e2, p.h2, false); }
    return out.join('');
  }

  // ---------- Animación ----------
  const SEG = 1.15; // segundos entre poses
  function full(p) { return { ...p, e2: p.e2 || p.e1, h2: p.h2 || p.h1, k2: p.k2 || p.k1, f2: p.f2 || p.f1 }; }
  const ease = (t) => 0.5 - Math.cos(Math.PI * t) / 2;

  function poseAt(f, time) {
    const poses = f.poses.map(full);
    const n = poses.length;
    const tt = (time / (f.seg || SEG)) % n;
    const i = Math.floor(tt), t = f.lin ? tt - i : ease(tt - i);
    const a = poses[i], b = poses[(i + 1) % n];
    const out = {};
    for (const k of Object.keys(a)) out[k] = lerp(a[k], b[k], t);
    return out;
  }

  function frame(id, time) {
    const f = FIG[id];
    const p = poseAt(f, time);
    const shadowX = (p.hip[0] + p.f1[0] + p.f2[0] + p.neck[0]) / 4;
    const lift = Math.max(0, 116 - Math.max(p.f1[1], p.f2[1], p.h1[1], p.h2[1]));
    return drawProps(f, p, 'back')
      + `<ellipse cx="${f1(shadowX)}" cy="121" rx="${f1(Math.max(16, 30 - lift))}" ry="2.6" fill="#000" opacity="${f1(Math.max(0.12, 0.32 - lift / 60))}"/>`
      + drawPerson(f, p) + drawProps(f, p, 'front');
  }

  // Encuadre: se acerca a la zona donde se mueve la figura (manteniendo proporción 200×148)
  const VB = {};
  function viewBox(id) {
    if (VB[id]) return VB[id];
    const f = FIG[id];
    const xs = [], ys = [];
    f.poses.map(full).forEach((p) => Object.values(p).forEach(([x, y]) => { xs.push(x); ys.push(y); }));
    f.props.forEach((pr) => {
      if (pr.t === 'door') xs.push(pr.x + 28);
      if (pr.t === 'chair') { xs.push(pr.x + 42); ys.push(pr.y - 36); }
      if (pr.t === 'wall') xs.push(pr.side === 'r' ? pr.x + 12 : pr.x - 12);
    });
    let x0 = Math.min(...xs) - 14, x1 = Math.max(...xs) + 14;
    let y0 = Math.min(...ys) - 16, y1 = Math.max(Math.max(...ys) + 8, 127);
    const R = 200 / 148;
    let w = x1 - x0, h = y1 - y0;
    if (w / h < R) { const nw = h * R; x0 -= (nw - w) / 2; w = nw; } else { const nh = w / R; y0 -= nh - h; h = nh; }
    return (VB[id] = `${f1(x0)} ${f1(y0)} ${f1(w)} ${f1(h)}`);
  }

  const reduced = typeof matchMedia !== 'undefined' && matchMedia('(prefers-reduced-motion: reduce)').matches;
  function render(id) {
    if (!FIG[id]) return null;
    // Con movimiento reducido se muestra la pose final, quieta
    return `<svg viewBox="${viewBox(id)}" xmlns="http://www.w3.org/2000/svg" aria-hidden="true" data-fig="${id}">${frame(id, reduced ? SEG : 0)}</svg>`;
  }

  // ---------- 3D (Three.js, se descarga solo cuando hace falta) ----------
  // Si el celular no soporta WebGL o la descarga falla, se queda la animación 2D.
  let three = null, fails = 0, threeState = 'idle'; // idle → loading → ready | failed
  function webglOK() {
    try { const c = document.createElement('canvas'); return !!(c.getContext('webgl2') || c.getContext('webgl')); } catch (e) { return false; }
  }
  function load3D() {
    if (threeState !== 'idle') return;
    if (!webglOK()) { threeState = 'failed'; return; }
    threeState = 'loading';
    import('./vendor/fig3d.js')
      .then((m) => { if (m.init()) { three = m; threeState = 'ready'; } else threeState = 'failed'; })
      .catch(() => { threeState = 'failed'; });
  }
  function canvasFor(svg) {
    let cv = svg.previousElementSibling;
    if (cv && cv.tagName === 'CANVAS') return cv;
    cv = document.createElement('canvas');
    cv.className = 'fig3d';
    svg.before(cv);
    svg.style.visibility = 'hidden';
    return cv;
  }

  // Un único bucle anima todas las figuras visibles (unas 30 veces por segundo)
  const clock = new WeakMap();
  let last = 0, running = false;
  function tick(now) {
    if (now - last >= 33) {
      const dt = last ? Math.min(100, now - last) / 1000 : 0;
      last = now;
      document.querySelectorAll('svg[data-fig]').forEach((svg) => {
        const t = (clock.get(svg) || 0) + (svg.closest('.paused') ? 0 : dt);
        clock.set(svg, t);
        const r = svg.getBoundingClientRect();
        if (!r.width || !r.height || r.bottom < 0 || r.top > innerHeight) return; // oculta o fuera de pantalla: no se dibuja
        load3D();
        if (threeState === 'ready') {
          const cv = canvasFor(svg);
          const box = cv.getBoundingClientRect();
          const dpr = Math.min(2, window.devicePixelRatio || 1);
          const w = Math.round(box.width * dpr), h = Math.round(box.height * dpr);
          if (!w || !h) return;
          if (cv.width !== w || cv.height !== h) { cv.width = w; cv.height = h; }
          try { if (three.draw(svg.dataset.fig, t, cv, API)) { fails = 0; return; } } catch (e) { if (++fails > 20) threeState = 'failed'; }
          cv.remove(); svg.style.visibility = '';
        }
        const old = svg.previousElementSibling;
        if (old && old.tagName === 'CANVAS') { old.remove(); svg.style.visibility = ''; }
        svg.innerHTML = frame(svg.dataset.fig, t);
      });
    }
    requestAnimationFrame(tick);
  }
  function start() {
    if (running || reduced || typeof requestAnimationFrame === 'undefined') return;
    running = true; requestAnimationFrame(tick);
  }

  const API = { render, frame, start, viewBox, poseAt: (id, t) => poseAt(FIG[id], t), data: (id) => FIG[id], label: (id) => FIG[id] && FIG[id].label, has: (id) => !!FIG[id], ids: Object.keys(FIG), SEG };
  if (typeof module !== 'undefined' && module.exports) module.exports = API;
  else { root.FIGURES = API; start(); }
})(typeof window !== 'undefined' ? window : globalThis);
