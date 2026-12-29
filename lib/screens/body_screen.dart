import 'dart:collection' show UnmodifiableListView;
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../state/app_state.dart';
import '../state/steps.dart';
import 'steps_screen.dart';

/// Pestaña "Cuerpo": la app Mi Rutina (rutinas de gimnasio y nutrición)
/// integrada dentro de Focus (tool/sync_rutina.py la copia con los colores de Focus).
/// Sus secciones se muestran como pestañas de Focus arriba; su barra inferior está oculta.
class BodyScreen extends StatefulWidget {
  const BodyScreen({super.key, required this.state});

  final AppState state;

  @override
  State<BodyScreen> createState() => _BodyScreenState();
}

class _BodyScreenState extends State<BodyScreen> {
  static const _url = 'https://appassets.androidplatform.net/assets/flutter_assets/assets/rutina/index.html';

  static const _sections = [
    ('perfil', Icons.person_outline, 'Perfil'),
    ('rutina', Icons.fitness_center, 'Rutina'),
    ('nutricion', Icons.restaurant_outlined, 'Nutrición'),
    ('progreso', Icons.show_chart, 'Progreso'),
  ];

  /// Antes de que cargue Mi Rutina:
  /// - sin service worker (los archivos ya están en el teléfono);
  /// - aviso a Focus cada vez que guarda sus datos;
  /// - aviso cuando entra o sale del modo Entrenar (para ocultar las pestañas).
  static const _bridgeJs = r'''
(function () {
  try {
    if (window.ServiceWorkerContainer) {
      ServiceWorkerContainer.prototype.register = function () { return new Promise(function () {}); };
    }
  } catch (e) {}
  function send(name, value) {
    if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
      window.flutter_inappwebview.callHandler(name, value);
    }
  }
  var setItem = Storage.prototype.setItem;
  Storage.prototype.setItem = function (k, v) {
    setItem.apply(this, arguments);
    if (k === 'mirutina_v1') send('rutinaSaved', v);
  };
  document.addEventListener('DOMContentLoaded', function () {
    var last = null;
    function check() {
      var w = document.body.classList.contains('in-workout');
      if (w !== last) { last = w; send('workoutMode', w); }
    }
    new MutationObserver(check).observe(document.body, { attributes: true, attributeFilter: ['class'] });
    check();
  });
})();
''';

  /// Abre la rutina del día en versión rápida.
  static const _quickJs = r'''
(function () {
  var tab = document.querySelector('[data-tab="rutina"]');
  if (tab) tab.click();
  setTimeout(function () {
    var q = document.querySelector('[data-action="quick"]');
    if (q && q.getAttribute('aria-checked') !== 'true') q.click();
    window.scrollTo(0, 0);
  }, 350);
})();
''';

  /// Lee los datos de Mi Rutina y sus fotos (IndexedDB) para la copia de Focus.
  static const _exportJs = r'''
const photos = await new Promise((res) => {
  try {
    const r = indexedDB.open('mirutina_fotos', 1);
    r.onupgradeneeded = () => r.result.createObjectStore('fotos', { keyPath: 'id' });
    r.onerror = () => res([]);
    r.onsuccess = () => {
      const q = r.result.transaction('fotos', 'readonly').objectStore('fotos').getAll();
      q.onsuccess = () => res(q.result || []);
      q.onerror = () => res([]);
    };
  } catch (e) { res([]); }
});
return JSON.stringify({ state: localStorage.getItem('mirutina_v1'), photos: photos });
''';

  /// Escribe los datos y fotos de una copia en Mi Rutina y la recarga.
  static const _importJs = r'''
const d = JSON.parse(data);
if (typeof d.state === 'string') localStorage.setItem('mirutina_v1', d.state);
if (Array.isArray(d.photos)) {
  await new Promise((res) => {
    try {
      const r = indexedDB.open('mirutina_fotos', 1);
      r.onupgradeneeded = () => r.result.createObjectStore('fotos', { keyPath: 'id' });
      r.onerror = () => res();
      r.onsuccess = () => {
        const tx = r.result.transaction('fotos', 'readwrite');
        const store = tx.objectStore('fotos');
        store.clear();
        for (const p of d.photos) store.put(p);
        tx.oncomplete = () => res();
        tx.onerror = () => res();
      };
    } catch (e) { res(); }
  });
}
setTimeout(() => location.reload(), 50);
return true;
''';

  InAppWebViewController? _controller;
  String _tab = 'perfil';
  bool _inWorkout = false;

  bool get _supported => !kIsWeb && Platform.isAndroid;

  @override
  void initState() {
    super.initState();
    widget.state.trainNowRequests.addListener(_onTrainNow);
    if (_supported) {
      widget.state.exportRutina = _exportRutina;
      widget.state.importRutina = _importRutina;
    }
  }

  @override
  void dispose() {
    widget.state.trainNowRequests.removeListener(_onTrainNow);
    if (widget.state.exportRutina == _exportRutina) widget.state.exportRutina = null;
    if (widget.state.importRutina == _importRutina) widget.state.importRutina = null;
    super.dispose();
  }

  Future<String?> _exportRutina() async {
    final r = await _controller?.callAsyncJavaScript(functionBody: _exportJs);
    final v = r?.value;
    return (r?.error == null && v is String) ? v : null;
  }

  Future<bool> _importRutina(String data) async {
    final r = await _controller?.callAsyncJavaScript(functionBody: _importJs, arguments: {'data': data});
    return r != null && r.error == null;
  }

  void _onTrainNow() {
    setState(() => _tab = 'rutina');
    _controller?.evaluateJavascript(source: _quickJs);
  }

  void _openSection(String tab) {
    if (tab == _tab) {
      _controller?.evaluateJavascript(source: 'window.scrollTo({top: 0, behavior: "smooth"})');
      return;
    }
    setState(() => _tab = tab);
    _controller?.evaluateJavascript(source: 'document.querySelector(\'[data-tab="$tab"]\').click()');
  }

  /// Mi Rutina guardó: actualiza el resumen de Focus y la sección activa.
  void _onRutinaState(String raw) {
    widget.state.updateBodyFromRutina(raw);
    try {
      final tab = (jsonDecode(raw) as Map<String, dynamic>)['tab'];
      if (tab is String && tab != _tab && mounted) setState(() => _tab = tab);
    } catch (_) {}
  }

  Future<void> _readState() async {
    final raw = await _controller?.evaluateJavascript(source: "localStorage.getItem('mirutina_v1')");
    if (raw is String) _onRutinaState(raw);
  }

  @override
  Widget build(BuildContext context) {
    if (!_supported) {
      return const SafeArea(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'Tu rutina de gimnasio y nutrición está disponible en Android.\n'
              'En Windows llegará con la fase 2.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return SafeArea(
      child: Column(
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            child: _inWorkout ? const SizedBox(width: double.infinity) : _sectionBar(context),
          ),
          if (!_inWorkout) _stepsBar(context),
          Expanded(
            child: InAppWebView(
              initialUrlRequest: URLRequest(url: WebUri(_url)),
              initialSettings: InAppWebViewSettings(
                webViewAssetLoader: WebViewAssetLoader(
                  pathHandlers: [AssetsPathHandler(path: '/assets/')],
                ),
                javaScriptEnabled: true,
                // Los enlaces de fuera (el video de YouTube) no se abren dentro de la rutina
                useShouldOverrideUrlLoading: true,
                domStorageEnabled: true,
                databaseEnabled: true,
                mediaPlaybackRequiresUserGesture: false,
                transparentBackground: true,
                supportZoom: false,
                // Composición ligera: el resto de Focus no se ralentiza por la web.
                useHybridComposition: false,
              ),
              initialUserScripts: UnmodifiableListView([
                UserScript(source: _bridgeJs, injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START),
              ]),
              onWebViewCreated: (c) {
                _controller = c;
                c.addJavaScriptHandler(
                  handlerName: 'rutinaSaved',
                  callback: (args) {
                    if (args.isNotEmpty && args.first is String) _onRutinaState(args.first as String);
                    return null;
                  },
                );
                c.addJavaScriptHandler(
                  handlerName: 'workoutMode',
                  callback: (args) {
                    final w = args.isNotEmpty && args.first == true;
                    if (w != _inWorkout && mounted) setState(() => _inWorkout = w);
                    return null;
                  },
                );
              },
              shouldOverrideUrlLoading: (c, action) async {
                final uri = action.request.url;
                final outside = uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && uri.host != 'appassets.androidplatform.net';
                if (!outside) return NavigationActionPolicy.ALLOW;
                _openOutside(uri);
                return NavigationActionPolicy.CANCEL;
              },
              onLoadStop: (c, url) async {
                // Mi Rutina que llegó (sincronización o copia) antes de que cargara esta pestaña
                final pending = widget.state.pendingRutina;
                if (pending != null && await _importRutina(pending)) {
                  widget.state.pendingRutina = null; // la importación recarga la página
                  return;
                }
                await _readState();
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Abre un enlace de fuera (el video del ejercicio) en una pestaña del navegador
  /// sobre Focus: con ✕ o atrás se vuelve a la rutina.
  Future<void> _openOutside(WebUri uri) async {
    try {
      if (await ChromeSafariBrowser.isAvailable()) {
        await ChromeSafariBrowser().open(url: uri);
        return;
      }
    } catch (_) {}
    try {
      await InAppBrowser().openUrlRequest(urlRequest: URLRequest(url: uri));
    } catch (_) {}
  }

  /// Pasos de hoy encima de la rutina: toca para ver el detalle.
  Widget _stepsBar(BuildContext context) => ListenableBuilder(
        listenable: widget.state.steps,
        builder: (context, _) {
          final st = widget.state.steps;
          if (!st.ready) return const SizedBox.shrink();
          final theme = Theme.of(context);
          final today = st.on(DateTime.now());
          final km = StepsController.km(today, st.stride(widget.state.body));
          return InkWell(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => StepsScreen(state: widget.state)),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
              child: Row(
                children: [
                  Icon(Icons.directions_walk, size: 18, color: theme.colorScheme.primary),
                  const SizedBox(width: 6),
                  Text('${formatSteps(today)} / ${formatSteps(st.goal)} pasos · ${formatKm(km)}',
                      style: theme.textTheme.labelLarge),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(value: (today / st.goal).clamp(0.0, 1.0), minHeight: 5),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );

  Widget _sectionBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 2),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            for (final (id, icon, label) in _sections)
              Expanded(
                child: _SectionButton(
                  icon: icon,
                  label: label,
                  selected: _tab == id,
                  onTap: () => _openSection(id),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SectionButton extends StatelessWidget {
  const _SectionButton({required this.icon, required this.label, required this.selected, required this.onTap});

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 32,
          decoration: BoxDecoration(
            color: selected ? scheme.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: color,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
