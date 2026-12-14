// Motor V.H.: la IA propia de V.H. Capital (chat). Sin modelos externos: calcula con datos del día, aplica el método y aprende de todos.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
// Supabase (función «asistente» y consentimiento).
import 'package:supabase_flutter/supabase_flutter.dart';
// Paleta común.
import '../theme.dart';
// Módulo V.H. Capital.
import 'vh_model.dart';
import 'vh_motor.dart';

/// Un mensaje del chat.
class _Msg {
  // 'yo' o 'ia'.
  final String rol;
  // Texto (Markdown simple en las respuestas).
  final String texto;
  // Fuentes usadas y id de la consulta (para 👍/👎).
  final List<String> fuentes;
  final String? id;
  // Valoración dada (null = sin valorar).
  bool? util;
  // ¿Es un error?
  final bool error;
  // Preguntas siguientes sugeridas (un toque para seguir la conversación).
  final List<String> siguientes;
  _Msg(this.rol, this.texto, {this.fuentes = const [], this.id, this.error = false, this.siguientes = const []});
}

/// Pantalla del asistente.
class VhAsistente extends StatefulWidget {
  // Modelo, activo de contexto (opcional) y texto inicial (opcional).
  final VhModelo m;
  final String? ticker;
  final String? inicial;
  // Si true, envía el texto inicial al abrir.
  final bool enviar;
  // Constructor.
  const VhAsistente(this.m, {super.key, this.ticker, this.inicial, this.enviar = false});
  @override
  State<VhAsistente> createState() => _VhAsistenteState();
}

class _VhAsistenteState extends State<VhAsistente> {
  // Conversación de esta sesión (se mantiene mientras la app esté abierta) y último activo nombrado.
  static final List<_Msg> _chat = [];
  static String? _ultimoTicker;
  final _q = TextEditingController();
  final _scroll = ScrollController();
  bool _pensando = false;

  @override
  void initState() {
    super.initState();
    if (widget.inicial != null) _q.text = widget.inicial!;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _consentimiento();
      if (widget.enviar && _q.text.trim().isNotEmpty) _enviar();
      _bajar();
    });
  }

  @override
  void dispose() { _q.dispose(); _scroll.dispose(); super.dispose(); }

  // Primera vez: pregunta si sus datos (anónimos) pueden ayudar a la IA de todos.
  Future<void> _consentimiento() async {
    if (widget.m.demo) return;
    try {
      final c = Supabase.instance.client;
      final uid = c.auth.currentUser?.id;
      if (uid == null) return;
      final fila = await c.from('ia_consent').select('consentido').eq('user_id', uid).maybeSingle();
      if (fila != null || !mounted) return;
      final si = await showDialog<bool>(context: context, barrierDismissible: false, builder: (c2) => AlertDialog(
            title: const Text('¿Ayudas a que el Motor V.H. aprenda?'),
            content: const Text('El motor mejora con todos los usuarios. Si aceptas:\n\n'
                '• Las respuestas que marques con 👍 se guardan en la memoria compartida, sin tu nombre.\n'
                '• Los activos que buscas cuentan para las tendencias (solo totales).\n\n'
                'Nunca se comparten tu cartera, tus montos ni preguntas sobre tu cartera. Puedes cambiarlo cuando quieras con el botón ⚙ de esta pantalla.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c2, false), child: const Text('No, gracias')),
              FilledButton(onPressed: () => Navigator.pop(c2, true), child: const Text('Sí, acepto')),
            ],
          ));
      await c.from('ia_consent').upsert({'user_id': uid, 'consentido': si == true, 'alcance': 'agregado_anonimo', 'actualizado_en': DateTime.now().toIso8601String()});
    } catch (_) {}
  }

  // Cambiar el consentimiento.
  Future<void> _ajustes() async {
    if (widget.m.demo) return;
    final c = Supabase.instance.client;
    final uid = c.auth.currentUser?.id;
    if (uid == null) return;
    final fila = await c.from('ia_consent').select('consentido').eq('user_id', uid).maybeSingle();
    var si = fila?['consentido'] == true;
    if (!mounted) return;
    await showDialog(context: context, builder: (c2) => StatefulBuilder(builder: (c2, set) => AlertDialog(
          title: const Text('Aprendizaje de la IA'),
          content: SwitchListTile(contentPadding: EdgeInsets.zero, value: si, title: const Text('Compartir mis 👍 y búsquedas (anónimo)'),
              onChanged: (v) async {
                set(() => si = v);
                await c.from('ia_consent').upsert({'user_id': uid, 'consentido': v, 'alcance': 'agregado_anonimo', 'actualizado_en': DateTime.now().toIso8601String()});
              }),
          actions: [
            TextButton(onPressed: () { setState(_chat.clear); Navigator.pop(c2); }, child: const Text('Borrar conversación')),
            FilledButton(onPressed: () => Navigator.pop(c2), child: const Text('Listo')),
          ],
        )));
  }

  void _bajar() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      });

  // Envía la pregunta a la función «asistente».
  Future<void> _enviar([String? texto]) async {
    final p = (texto ?? _q.text).trim();
    if (p.isEmpty || _pensando) return;
        setState(() { _chat.add(_Msg('yo', p)); _q.clear(); _pensando = true; });
    widget.m.guardarLocal('vh_motor_usado', '1');
    _bajar();
    try {
      // Si la pregunta no nombra activo, usa el de la conversación (p. ej. «¿y su RSI?»).
      final previo = widget.ticker ?? _ultimoTicker;
      final r = await Motor.responder(widget.m, p, ticker: Motor.tickers(p, widget.m).isEmpty && RegExp(r'\b(su|sus|esa|esta|ella|él)\b', caseSensitive: false).hasMatch(p) ? previo : widget.ticker);
      if (r.tickers.isNotEmpty) _ultimoTicker = r.tickers.first;
      // Registro propio (para 👍/👎 y para que el motor mida su utilidad).
      String? id;
      if (!widget.m.demo) {
        try {
          final c = Supabase.instance.client;
          final fila = await c.from('ia_queries').insert({'user_id': c.auth.currentUser?.id, 'tipo': r.tipo, 'ticker': r.tickers.isEmpty ? null : r.tickers.first,
            'consulta': p, 'respuesta': r.texto, 'personal': r.personal}).select('id').single();
          id = '${fila['id']}';
        } catch (_) {}
      }
      setState(() => _chat.add(_Msg('ia', r.texto, fuentes: r.fuentes, id: id, siguientes: _siguientes(r))));
    } catch (e) {
      setState(() => _chat.add(_Msg('ia', _error(e), error: true)));
    } finally {
      if (mounted) setState(() => _pensando = false);
      _bajar();
    }
  }

  // Mensaje de error entendible.
  String _error(Object e) => 'No pude responder ahora (sin conexión o sin datos). Intenta de nuevo en un momento.';

  // Qué preguntar después, según lo que se respondió.
  List<String> _siguientes(Respuesta r) {
    final tk = r.tickers.isEmpty ? null : r.tickers.first;
    final otro = widget.m.pos.map((p) => p.tk).firstWhere((t) => t != tk, orElse: () => tk == 'MSFT' ? 'AAPL' : 'MSFT');
    return switch (r.tipo) {
      'analizar' when tk != null => ['Compara $tk con $otro', '¿Qué es el RSI?', '¿Qué hago con el aporte de este mes?'],
      'comparar' => [if (tk != null) 'Analiza $tk', '¿Qué es el descuento?', '¿Cómo va mi cartera hoy?'],
      'cartera' => ['¿Qué hago con el aporte de este mes?', '¿Mis posiciones tocaron algún gatillo?', '¿Cómo está el mercado?'],
      'aporte' => ['¿Cómo va mi cartera hoy?', '¿Qué es el valor esperado?', '¿Cómo está el mercado?'],
      'gatillos' => ['¿Cómo va mi cartera hoy?', '¿Qué es un gatillo?'],
      'mercado' => ['¿Cómo va mi cartera hoy?', '¿Qué es el VIX?', '¿Qué están buscando?'],
      'concepto' => ['¿Qué es el PEG?', '¿Qué es el RSI?', '¿Cómo va mi cartera hoy?'],
      _ => ['¿Cómo va mi cartera hoy?', 'Analiza MSFT', '¿Cómo está el mercado?'],
    };
  }

  // 👍 / 👎.
  Future<void> _valorar(_Msg m, bool util) async {
    if (m.id == null || m.util != null) return;
    setState(() => m.util = util);
    try {
      final aprendido = await Supabase.instance.client.rpc('motor_valorar', params: {'p_query': m.id, 'p_util': util}) == true;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(util
            ? (aprendido ? 'Gracias: el motor aprendió esta respuesta para todos.' : 'Gracias. (Era sobre tu cartera o no compartes datos: queda solo para ti.)')
            : 'Gracias: el motor la usará menos.')));
      }
    } catch (_) {}
  }

  // Sugerencias para empezar.
  List<String> get _sugerencias => [
        if (widget.ticker != null) ...['Analiza ${widget.ticker} con el método', '¿${widget.ticker} pasa el filtro de compra?', 'Compara ${widget.ticker} con '],
        '¿Cómo va mi cartera hoy?',
        '¿Qué hago con el aporte de este mes?',
        '¿Mis posiciones tocaron algún gatillo?',
        'Compara TSM con NVDA',
        '¿Cómo está el mercado?',
        '¿Qué es el PEG?',
        '¿Qué has aprendido?',
        '¿Qué están buscando?',
      ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [Icon(Icons.auto_awesome, color: Color(0xFF58A6FF)), SizedBox(width: 8), Text('Motor V.H.')]),
        actions: [IconButton(tooltip: 'Ajustes', icon: const Icon(Icons.settings_outlined), onPressed: _ajustes)],
      ),
      body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 860), child: Column(children: [
        Expanded(child: _chat.isEmpty
            ? ListView(padding: const EdgeInsets.all(18), children: [
                const SizedBox(height: 10),
                const Icon(Icons.auto_awesome, size: 42, color: Color(0xFF58A6FF)),
                const SizedBox(height: 10),
                const Text('Pregúntame lo que quieras', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                const Text('La IA propia de V.H. Capital: calcula con precios del día (Yahoo), tu cartera, el ranking y el método, y aprende de los resultados reales, las 👍 y las tendencias de todos.',
                    textAlign: TextAlign.center, style: TextStyle(color: AppColors.mut, fontSize: 13)),
                const SizedBox(height: 18),
                Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                  for (final s in _sugerencias)
                    ActionChip(label: Text(s), onPressed: () => s.endsWith(' ') ? setState(() => _q.text = s) : _enviar(s)),
                ]),
              ])
            : ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                itemCount: _chat.length + (_pensando ? 1 : 0),
                itemBuilder: (c, i) => i == _chat.length ? const _Pensando() : _burbuja(_chat[i]),
              )),
        // Barra para escribir.
        SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(10, 6, 10, 10), child: Row(children: [
          Expanded(child: TextField(
            controller: _q,
            minLines: 1, maxLines: 5,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _enviar(),
            decoration: InputDecoration(hintText: widget.ticker == null ? 'Escribe tu pregunta…' : 'Pregunta sobre ${widget.ticker}…'),
          )),
          const SizedBox(width: 8),
          IconButton.filled(onPressed: _pensando ? null : _enviar, icon: const Icon(Icons.send)),
        ]))),
      ]))),
    );
  }

  // Burbuja de un mensaje.
  Widget _burbuja(_Msg m) {
    if (m.rol == 'yo') {
      return Align(alignment: Alignment.centerRight, child: Container(
        margin: const EdgeInsets.only(left: 50, bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: const Color(0xFF1F3A5F), borderRadius: BorderRadius.circular(14)),
        child: SelectableText(m.texto, style: const TextStyle(fontSize: 14)),
      ));
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 12, right: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      decoration: BoxDecoration(color: AppColors.panel, border: Border.all(color: m.error ? AppColors.down : AppColors.line), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Markdown(m.texto),
        if (m.fuentes.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Wrap(spacing: 6, runSpacing: 6, children: [
              for (final f in m.fuentes) Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: AppColors.head, borderRadius: BorderRadius.circular(8)),
                  child: Text(f, style: const TextStyle(fontSize: 13, color: AppColors.mut))),
            ])),
        // Siguientes preguntas: un toque y se envían (solo en la última respuesta).
        if (m.siguientes.isNotEmpty && identical(m, _chat.last) && !_pensando) Padding(padding: const EdgeInsets.only(top: 10), child: Wrap(spacing: 6, runSpacing: 6, children: [
              for (final q in m.siguientes) ActionChip(
                avatar: const Icon(Icons.subdirectory_arrow_right, size: 16, color: Color(0xFF6FB3FF)),
                label: Text(q, style: const TextStyle(fontSize: 13)),
                onPressed: () => _enviar(q)),
            ])),
        // Si habla de un activo: abrir su análisis o registrar una compra sin salir del chat.
        if (m.error) Padding(padding: const EdgeInsets.only(top: 8), child: OutlinedButton.icon(onPressed: () {
              final ult = _chat.lastWhere((x) => x.rol == 'yo', orElse: () => _Msg('yo', ''));
              if (ult.texto.isNotEmpty) { setState(() => _chat.remove(m)); _enviar(ult.texto); }
            }, icon: const Icon(Icons.refresh, size: 18), label: const Text('Reintentar'))),
        if (!m.error) Row(children: [
          const Spacer(),
          IconButton(tooltip: 'Copiar', iconSize: 18, onPressed: () => Clipboard.setData(ClipboardData(text: m.texto)), icon: const Icon(Icons.copy_outlined)),
          if (m.id != null) ...[
            IconButton(tooltip: 'Útil: enséñaselo a la IA', iconSize: 18, onPressed: m.util == null ? () => _valorar(m, true) : null,
                icon: Icon(m.util == true ? Icons.thumb_up : Icons.thumb_up_outlined, color: m.util == true ? AppColors.up : null)),
            IconButton(tooltip: 'No útil', iconSize: 18, onPressed: m.util == null ? () => _valorar(m, false) : null,
                icon: Icon(m.util == false ? Icons.thumb_down : Icons.thumb_down_outlined, color: m.util == false ? AppColors.down : null)),
          ],
        ]),
      ]),
    );
  }
}

// Indicador «pensando».
class _Pensando extends StatelessWidget {
  const _Pensando();
  @override
  Widget build(BuildContext context) => const Padding(padding: EdgeInsets.all(8), child: Row(children: [
        SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
        SizedBox(width: 10),
        Text('Calculando con datos del día y lo aprendido…', style: TextStyle(color: AppColors.mut, fontSize: 13)),
      ]));
}

/// Markdown simple: títulos (##), viñetas (- o *), listas numeradas y **negritas**.
class Markdown extends StatelessWidget {
  final String texto;
  const Markdown(this.texto, {super.key});

  // Texto con **negritas**.
  static List<TextSpan> _linea(String t, TextStyle base) {
    final out = <TextSpan>[];
    final partes = t.split('**');
    for (var i = 0; i < partes.length; i++) {
      if (partes[i].isEmpty) continue;
      out.add(TextSpan(text: partes[i], style: i.isOdd ? base.copyWith(fontWeight: FontWeight.w800) : base));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    const base = TextStyle(fontSize: 14, height: 1.4, color: AppColors.txt);
    final hijos = <Widget>[];
    for (final crudo in texto.split('\n')) {
      final l = crudo.trimRight();
      if (l.trim().isEmpty) { hijos.add(const SizedBox(height: 6)); continue; }
      final h = RegExp(r'^#{1,4}\s+(.*)').firstMatch(l);
      final v = RegExp(r'^(\s*)[-*•]\s+(.*)').firstMatch(l);
      final nmr = RegExp(r'^(\s*)(\d+)[.)]\s+(.*)').firstMatch(l);
      if (h != null) {
        hijos.add(Padding(padding: const EdgeInsets.only(top: 6, bottom: 2),
            child: Text.rich(TextSpan(children: _linea(h.group(1)!.replaceAll('**', ''), base.copyWith(fontSize: 15.5, fontWeight: FontWeight.w800, color: const Color(0xFF9CC9FF)))))));
      } else if (v != null || nmr != null) {
        final sangria = ((v?.group(1) ?? nmr!.group(1))!.length / 2).clamp(0, 3) * 14.0;
        final marca = v != null ? '•' : '${nmr!.group(2)}.';
        final cuerpo = v != null ? v.group(2)! : nmr!.group(3)!;
        hijos.add(Padding(padding: EdgeInsets.only(left: sangria, top: 2, bottom: 2), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 20, child: Text(marca, style: base.copyWith(color: const Color(0xFF3FB950), fontWeight: FontWeight.w800))),
          Expanded(child: Text.rich(TextSpan(children: _linea(cuerpo, base)))),
        ])));
      } else {
        hijos.add(Text.rich(TextSpan(children: _linea(l, base))));
      }
    }
    return SelectionArea(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: hijos));
  }
}

/// Abre el asistente.
void abrirAsistente(BuildContext context, VhModelo m, {String? ticker, String? texto, bool enviar = false}) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => VhAsistente(m, ticker: ticker, inicial: texto, enviar: enviar)));
