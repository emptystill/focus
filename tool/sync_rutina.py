"""Copia la app "Mi Rutina" dentro de Focus (assets/rutina/).

Mi Rutina sigue siendo su propio proyecto: cuando la mejores allí, ejecuta

    python tool/sync_rutina.py

y vuelve a compilar Focus. No se modifica nada del proyecto original.

Uso:  python tool/sync_rutina.py [ruta-a-Mi-Rutina]
"""
import re
import shutil
import sys
import time
from pathlib import Path

FOCUS = Path(__file__).resolve().parent.parent
SRC = Path(sys.argv[1]) if len(sys.argv) > 1 else FOCUS.parent / 'Mi Rutina Project'
DEST = FOCUS / 'assets' / 'rutina'

if not (SRC / 'index.html').exists():
    sys.exit(f'No encuentro Mi Rutina en: {SRC}')

# Se vacía el contenido (no la carpeta: puede estar abierta en el editor o la terminal).
DEST.mkdir(parents=True, exist_ok=True)
for child in DEST.iterdir():
    if child.is_dir():
        shutil.rmtree(child)
    else:
        child.unlink()

for name in ('index.html', 'manifest.json'):
    shutil.copy(SRC / name, DEST / name)
for folder in ('css', 'js', 'img', 'vendor', 'icons'):
    shutil.copytree(SRC / folder, DEST / folder)

# La versión la pone normalmente build.py al publicar; aquí indicamos que va dentro de Focus.
app_js = DEST / 'js' / 'app.js'
version = 'Focus ' + time.strftime('%d/%m/%Y')
app_js.write_text(app_js.read_text(encoding='utf-8').replace("'__VERSION__'", f"'{version}'"), encoding='utf-8')

# ---------- Tema de Focus ----------
# Mi Rutina usa violeta/azul; en la copia de Focus se cambian por los turquesas de Focus.
# (El proyecto original no se toca.)
HEX = {
    '#a855f7': '#0f766e', '#7c3aed': '#0f766e',
    '#6366f1': '#14b8a6', '#8b5cf6': '#14b8a6',
    '#3b82f6': '#2ec4b6', '#818cf8': '#2dd4bf',
    '#a78bfa': '#5eead4', '#c4b5fd': '#99f6e4',
    '#070a13': '#0d1314', '#10142a': '#141c1e',
}
RGB = {
    (168, 85, 247): (20, 184, 166), (124, 92, 255): (46, 196, 182),
    (99, 102, 241): (20, 184, 166), (139, 92, 246): (45, 212, 191),
    (167, 139, 250): (94, 234, 212), (59, 130, 246): (46, 196, 182),
    (16, 20, 42): (20, 28, 30), (7, 10, 19): (13, 19, 20),
}
rgba_re = re.compile(r'rgba\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,')


def recolor(text):
    for old, new in HEX.items():
        text = re.sub(re.escape(old), new, text, flags=re.IGNORECASE)
        # También dentro de SVG incrustados en URL ("#" codificado como "%23").
        text = re.sub(re.escape('%23' + old[1:]), '%23' + new[1:], text, flags=re.IGNORECASE)

    def swap(m):
        rgb = tuple(int(x) for x in m.groups())
        r, g, b = RGB.get(rgb, rgb)
        return f'rgba({r}, {g}, {b},'

    return rgba_re.sub(swap, text)


for path in [DEST / 'index.html', DEST / 'manifest.json', DEST / 'css' / 'styles.css', *(DEST / 'js').glob('*.js')]:
    path.write_text(recolor(path.read_text(encoding='utf-8')), encoding='utf-8')

# Ajustes para verse dentro de Focus:
# - las secciones son pestañas de Focus (arriba): se ocultan la barra inferior
#   y el encabezado con el título (solo repetía el nombre de la sección);
# - scroll fluido: sin desenfoques (blur), que se recalculan en cada scroll,
#   y fondo "aurora" quieto en vez de animado sin parar.
EMBED_CSS = '''
/* Focus: navegación en pestañas de Focus */
:root { --nav-h: 0px; }
.bottomnav, .topbar { display: none !important; }
main { padding-top: 12px; }
.toast { top: calc(env(safe-area-inset-top) + 12px) !important; }
/* Focus: scroll fluido en el navegador interno */
*, *::before, *::after { backdrop-filter: none !important; -webkit-backdrop-filter: none !important; }
body::before { animation: none !important; }
.timer, .toast, .wk-top, .wk-nav { background-color: rgb(18, 26, 27) !important; }
'''
styles = DEST / 'css' / 'styles.css'
styles.write_text(styles.read_text(encoding='utf-8') + EMBED_CSS, encoding='utf-8')

files = sum(1 for p in DEST.rglob('*') if p.is_file())
size = sum(p.stat().st_size for p in DEST.rglob('*') if p.is_file()) / 1e6
print(f'Mi Rutina copiada en {DEST} ({files} archivos, {size:.1f} MB)')
