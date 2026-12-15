// Pestaña «Mercado» y pantalla «Análisis» de V.H. Capital.
// Datos: Yahoo Finance directo (gratis, sin claves): acciones, ETF, índices, divisas, materias primas y cripto.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
// Material Design.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
// HTTP.
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
// Paleta común.
import '../theme.dart';
// Proxy (solo en la web) y lista de seguimiento de la Terminal (Supabase).
import '../services/api_client.dart';
import '../services/watchlist_service.dart';
// Módulo V.H. Capital.
import 'vh_grafico.dart';
import 'vh_model.dart';
import 'vh_paginas.dart';
import 'vh_util.dart';
// Asistente IA y registro anónimo de búsquedas (tendencias).
import 'vh_asistente.dart';
// Logos, colores, Top 10, analistas, noticias.
import 'vh_visual.dart';
import '../services/ai_service.dart';
import 'vh_ayuda.dart';

/// Serie de precios de un símbolo (Yahoo).
class Serie {
  // Símbolo, nombre, moneda, bolsa y tipo (EQUITY, ETF, CRYPTOCURRENCY, INDEX…).
  final String sym, nombre, moneda, bolsa, tipo;
  // Fechas y velas.
  final List<DateTime> t;
  final List<double> h, l, c, v;
  // Precio actual, cierre anterior y si el mercado está abierto.
  final double precio;
  final double? previo;
  final bool abierto;
  // Dividendos pagados (fecha ex-dividendo y monto por acción), si se pidieron.
  final List<(DateTime, double)> div;
  Serie(this.sym, this.nombre, this.moneda, this.bolsa, this.tipo, this.t, this.h, this.l, this.c, this.v, this.precio, this.previo, this.abierto, {this.div = const []});
  // Variación del día frente al cierre anterior.
  double? get cambioDia => previo == null || previo == 0 ? null : precio / previo! - 1;
}

/// Acceso a Yahoo Finance.
class Mercado {
  // Pide un JSON (directo en Android y Windows; por el proxy en la web).
  static Future<dynamic> json(String url) async {
    if (kIsWeb) {
      // En la web se usa el proxy; si no hay proxy configurado (vista de prueba), se intenta directo.
      try { return await ApiClient.passthrough(url); } catch (_) {}
    }
    final r = await http.get(Uri.parse(url), headers: {'User-Agent': 'Mozilla/5.0'}).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw 'Yahoo respondió ${r.statusCode}';
    return jsonDecode(r.body);
  }

  /// Velas de un símbolo en un rango (1d, 5d, 1mo, 6mo, ytd, 1y, 5y, max) e intervalo (5m, 30m, 1d, 1wk, 1mo).
  static Future<Serie?> serie(String sym, {String rango = '1y', String intervalo = '1d', bool eventos = false}) async {
    try {
      final j = await json('https://query1.finance.yahoo.com/v8/finance/chart/${Uri.encodeComponent(sym)}?range=$rango&interval=$intervalo&includePrePost=false${eventos ? '&events=div' : ''}');
      final res = j['chart']['result'][0];
      final m = res['meta'];
      final q = res['indicators']['quote'][0];
      final ts = (res['timestamp'] as List?) ?? [];
      final off = toD(m['gmtoffset'])?.toInt() ?? 0;
      final t = <DateTime>[]; final h = <double>[], l = <double>[], c = <double>[], v = <double>[];
      for (var i = 0; i < ts.length; i++) {
        final cc = toD(q['close'][i]);
        if (cc == null) continue;
        c.add(cc); h.add(toD(q['high'][i]) ?? cc); l.add(toD(q['low'][i]) ?? cc); v.add(toD(q['volume'][i]) ?? 0);
        t.add(DateTime.fromMillisecondsSinceEpoch(((ts[i] as num).toInt() + off) * 1000, isUtc: true));
      }
      final px = toD(m['regularMarketPrice']) ?? (c.isNotEmpty ? c.last : 0);
      // Velas diarias: el precio de este momento reemplaza la vela de hoy o la agrega si aún no existe.
      final tm = toD(m['regularMarketTime'])?.toInt();
      if (c.isNotEmpty && intervalo == '1d' && tm != null) {
        final dm = DateTime.fromMillisecondsSinceEpoch((tm + off) * 1000, isUtc: true);
        final ult = t.last;
        if (DateTime.utc(dm.year, dm.month, dm.day).isAfter(DateTime.utc(ult.year, ult.month, ult.day))) {
          t.add(dm); c.add(px); h.add(toD(m['regularMarketDayHigh']) ?? px); l.add(toD(m['regularMarketDayLow']) ?? px); v.add(toD(m['regularMarketVolume']) ?? 0);
        } else {
          c[c.length - 1] = px;
        }
      }
      final per = m['currentTradingPeriod']?['regular'];
      final ahora = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final abierto = per != null && (toD(per['start']) ?? 0) <= ahora && ahora < (toD(per['end']) ?? 0);
      // Cierre anterior: en 1 día Yahoo lo da como chartPreviousClose; en velas diarias, el penúltimo cierre.
      final previo = rango == '1d' ? (toD(m['chartPreviousClose']) ?? toD(m['previousClose'])) : (c.length > 1 ? c[c.length - 2] : null);
      final dv = <(DateTime, double)>[
        for (final e in ((res['events']?['dividends'] as Map?) ?? {}).values)
          (DateTime.fromMillisecondsSinceEpoch(((toD((e as Map)['date']) ?? 0).toInt() + off) * 1000, isUtc: true), toD(e['amount']) ?? 0)
      ]..sort((a, b) => a.$1.compareTo(b.$1));
      return Serie(sym.toUpperCase(), '${m['longName'] ?? m['shortName'] ?? sym}', '${m['currency'] ?? 'USD'}',
          '${m['fullExchangeName'] ?? m['exchangeName'] ?? ''}', '${m['instrumentType'] ?? ''}', t, h, l, c, v, px, previo, abierto, div: dv);
    } catch (_) {
      return null;
    }
  }

  /// Busca símbolos por nombre o ticker.
  static Future<List<Map<String, String>>> buscar(String q) async {
    if (q.trim().isEmpty) return [];
    try {
      final j = await json('https://query1.finance.yahoo.com/v1/finance/search?q=${Uri.encodeComponent(q.trim())}&quotesCount=12&newsCount=0&listsCount=0');
      return [
        for (final x in (j['quotes'] as List? ?? []))
          if ((x as Map)['symbol'] != null && const ['EQUITY', 'ETF', 'CRYPTOCURRENCY', 'INDEX', 'CURRENCY', 'FUTURE', 'MUTUALFUND'].contains(x['quoteType']))
            {'sym': '${x['symbol']}', 'nombre': '${x['longname'] ?? x['shortname'] ?? x['symbol']}', 'tipo': _tipo('${x['quoteType']}'), 'bolsa': '${x['exchDisp'] ?? ''}'}
      ];
    } catch (_) {
      return [];
    }
  }

  // Tipo en español.
  static String _tipo(String t) => const {'EQUITY': 'Acción', 'ETF': 'ETF', 'CRYPTOCURRENCY': 'Cripto', 'INDEX': 'Índice', 'CURRENCY': 'Divisa',
        'FUTURE': 'Futuro', 'MUTUALFUND': 'Fondo'}[t] ?? t;

  /// Indicadores con velas diarias: RSI 14 (Wilder), medias 50/200, ATR 14, volumen relativo, 52 semanas y rendimientos.
  static Map<String, double?> indicadores(Serie s) {
    final c = s.c, h = s.h, l = s.l, v = s.v, n = c.length;
    final out = <String, double?>{};
    if (n < 2) return out;
    // RSI 14 de Wilder.
    if (n > 15) {
      var ag = 0.0, ap = 0.0;
      for (var i = 1; i <= 14; i++) { final d = c[i] - c[i - 1]; if (d > 0) { ag += d; } else { ap -= d; } }
      ag /= 14; ap /= 14;
      for (var i = 15; i < n; i++) { final d = c[i] - c[i - 1]; ag = (ag * 13 + (d > 0 ? d : 0)) / 14; ap = (ap * 13 + (d < 0 ? -d : 0)) / 14; }
      out['rsi'] = ap == 0 ? 100 : 100 - 100 / (1 + ag / ap);
    }
    // Medias simples.
    double? sma(int k) => n >= k ? c.sublist(n - k).reduce((a, b) => a + b) / k : null;
    out['sma50'] = sma(50); out['sma200'] = sma(200);
    // Índice del último cierre con fecha ≤ hace «dias» días (por calendario: sirve igual para acciones y cripto, que cotiza los 7 días).
    int desde(int dias) {
      final lim = s.t.last.subtract(Duration(days: dias));
      final k = s.t.lastIndexWhere((d) => !d.isAfter(lim));
      return k;
    }
    // 52 semanas.
    final k52 = desde(365), i52 = k52 < 0 ? 0 : k52 + 1;
    out['h52'] = h.sublist(i52).reduce(math.max); out['l52'] = l.sublist(i52).reduce(math.min);
    // ATR 14.
    if (n > 15) {
      var sum = 0.0;
      for (var i = n - 14; i < n; i++) { sum += [h[i] - l[i], (h[i] - c[i - 1]).abs(), (l[i] - c[i - 1]).abs()].reduce(math.max); }
      out['atr'] = sum / 14;
    }
    // Volumen de hoy frente al promedio de las 50 sesiones anteriores.
    if (n > 51 && v.any((x) => x > 0)) {
      final base = v.sublist(n - 51, n - 1);
      final prom = base.reduce((a, b) => a + b) / base.length;
      out['vrel'] = prom == 0 ? null : v.last / prom;
      out['vprom'] = prom;
    }
    // Rendimientos por calendario: 1 mes, 6 meses, 1 año y en lo que va del año.
    double? ret(int dias) { final k = desde(dias); return k < 0 ? null : c.last / c[k] - 1; }
    out['r1m'] = ret(30); out['r6m'] = ret(182); out['r1a'] = ret(365);
    final y0 = s.t.lastIndexWhere((d) => d.year < s.t.last.year);
    out['rytd'] = y0 >= 0 ? c.last / c[y0] - 1 : null;
    return out;
  }
}

// Indicadores del mercado (nombre, símbolo de Yahoo, decimales).
const _mercadoHoy = [
  ('S&P 500', '^GSPC', 0), ('Nasdaq', '^IXIC', 0), ('Dow Jones', '^DJI', 0), ('VIX', '^VIX', 2),
  ('Dólar/CLP', 'CLP=X', 1), ('DXY', 'DX-Y.NYB', 2), ('Bono 10 años', '^TNX', 2), ('Oro', 'GC=F', 0),
  ('Petróleo', 'CL=F', 2), ('Bitcoin', 'BTC-USD', 0), ('Ethereum', 'ETH-USD', 0), ('Russell 2000', '^RUT', 0),
];

/// Pestaña «Mercado»: buscador, mercado de hoy y tu seguimiento.
class VhMercado extends StatefulWidget {
  // Modelo (para enlazar con tu cartera y el ranking).
  final VhModelo m;
  // Constructor.
  const VhMercado(this.m, {super.key});
  @override
  State<VhMercado> createState() => _VhMercadoState();
}

class _VhMercadoState extends State<VhMercado> {
  // Búsqueda.
  final _q = TextEditingController();
  Timer? _espera;
  List<Map<String, String>> _res = [];
  bool _buscando = false;
  // Series del mercado de hoy y del seguimiento.
  final Map<String, Serie?> _hoy = {}, _seg = {};
  List<String> _lista = [];
  DateTime? _hora;
  Timer? _reloj;

  @override
  void initState() {
    super.initState();
    _cargar();
    // Refresca cada minuto mientras la pestaña está abierta.
    _reloj = Timer.periodic(const Duration(seconds: 30), (_) => _cargar());
  }

  @override
  void dispose() { _reloj?.cancel(); _espera?.cancel(); _q.dispose(); super.dispose(); }

  // Carga indicadores y seguimiento (en paralelo).
  Future<void> _cargar() async {
    try { _lista = (await WatchlistService.list()).map((w) => w.ticker).toList(); } catch (_) {}
    final f = <Future<void>>[
      for (final x in _mercadoHoy) Mercado.serie(x.$2, rango: '1mo', intervalo: '1d').then((s) => _hoy[x.$2] = s),
      for (final tk in _lista) Mercado.serie(tk, rango: '1mo', intervalo: '1d').then((s) => _seg[tk] = s),
    ];
    await Future.wait(f);
    if (mounted) setState(() => _hora = DateTime.now());
  }

  // Busca con una pequeña espera (para no consultar en cada letra).
  void _buscar(String q) {
    _espera?.cancel();
    if (q.trim().isEmpty) { setState(() { _res = []; _buscando = false; }); return; }
    setState(() => _buscando = true);
    _espera = Timer(const Duration(milliseconds: 350), () async {
      final r = await Mercado.buscar(q);
      if (mounted && _q.text == q) setState(() { _res = r; _buscando = false; });
    });
  }

  // Abre el análisis de un símbolo.
  Future<void> _abrir(String sym) async {
    if (!widget.m.demo && _q.text.trim().isNotEmpty) AiService.logEvent('busqueda', ticker: sym);
    await Navigator.push(context, MaterialPageRoute(builder: (_) => VhAnalisis(sym, m: widget.m)));
    _cargar();
  }

  // Tarjeta compacta de un indicador o activo.
  Widget _tarjeta(String titulo, String sym, Serie? s, {int dec = 2, String? sub}) {
    final ch = s?.cambioDia;
    return InkWell(
      onTap: () => _abrir(sym),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
        decoration: BoxDecoration(color: const Color(0xFF10151F), border: Border.all(color: const Color(0xFF1E2736)), borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (sub != null) ...[LogoActivo(sym, tam: 22), const SizedBox(width: 6)],
            Expanded(child: Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))),
            Text(pct(ch, 2), style: TextStyle(color: colorDe(ch), fontSize: 13, fontWeight: FontWeight.w700)),
          ]),
          if (sub != null) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.mut, fontSize: 13)),
          Text(s == null ? '—' : nf(s.precio, dec), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          if (s != null) Spark(s.c, color: (ch ?? 0) >= 0 ? AppColors.up : AppColors.down, alto: 26),
        ]),
      ),
    );
  }

  // Tarjeta de una posición propia (precio en vivo del modelo).
  Widget _tarjetaPos(Pos p) => InkWell(
        onTap: () => _abrir(p.tk),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          decoration: BoxDecoration(color: const Color(0xFF10151F), border: Border.all(color: const Color(0xFF1E2736)), borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              LogoActivo(p.tk, tam: 22),
              const SizedBox(width: 6),
              Expanded(child: Text(p.tk, style: TextStyle(color: p.color, fontSize: 14, fontWeight: FontWeight.w800))),
              Text(pct(p.ch, 2), style: TextStyle(color: colorDe(p.ch), fontSize: 13, fontWeight: FontWeight.w700)),
            ]),
            Text(p.e, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.mut, fontSize: 13)),
            Text(usd(p.px), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            Spark(p.spark.length > 22 ? p.spark.sublist(p.spark.length - 22) : p.spark, color: p.color, alto: 26),
          ]),
        ),
      );

  // Grilla responsiva de tarjetas (2 en teléfono, 3–4 en pantallas anchas).
  Widget _grilla(List<Widget> hijos) => LayoutBuilder(builder: (c, k) {
        final cols = k.maxWidth > 900 ? 4 : k.maxWidth > 560 ? 3 : 2;
        final w = (k.maxWidth - (cols - 1) * 8) / cols;
        return Wrap(spacing: 8, runSpacing: 8, children: hijos.map((h) => SizedBox(width: w, child: h)).toList());
      });

  @override
  Widget build(BuildContext context) {
    // Tus posiciones (accesos directos).
    final pos = widget.m.pos;
    return RefreshIndicator(
      onRefresh: _cargar,
      child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1100), child: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 90), children: [
        const MarcaVH(),
        // Buscador.
        TextField(
          controller: _q,
          onChanged: _buscar,
          textInputAction: TextInputAction.search,
          onSubmitted: (v) {
            if (_res.isNotEmpty) {
              _abrir(_res.first['sym']!);
            } else if (v.trim().isNotEmpty) {
              _abrir(v.trim().toUpperCase());
            }
          },
          decoration: InputDecoration(
            hintText: 'Busca una acción, ETF o cripto (ej. TSM, Nvidia, Bitcoin)',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _q.text.isEmpty ? null : IconButton(icon: const Icon(Icons.close), onPressed: () { _q.clear(); _buscar(''); }),
          ),
        ),
        if (_buscando) const Padding(padding: EdgeInsets.only(top: 4), child: LinearProgressIndicator(minHeight: 2)),
        if (_res.isNotEmpty) Panel(child: Column(children: _res.map((r) => ListTile(
              dense: true, contentPadding: EdgeInsets.zero,
              leading: LogoActivo(r['sym']!, tam: 30),
              title: Text.rich(TextSpan(children: [
                TextSpan(text: r['sym'], style: const TextStyle(fontWeight: FontWeight.w800)),
                TextSpan(text: '  ${r['nombre']}', style: const TextStyle(color: AppColors.mut)),
              ]), maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: Etiqueta('${r['tipo']} · ${r['bolsa']}'),
              onTap: () => _abrir(r['sym']!),
            )).toList())),
        if (_q.text.isNotEmpty && !_buscando && _res.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Nota('Sin resultados. Prueba con el ticker exacto (ej. TRMD) y presiona Enter.')),
        // Mercado de hoy.
        Row(children: [
          const Expanded(child: Titulo('Mercado hoy')),
          Nota(_hora == null ? 'cargando…' : 'Yahoo Finance · ${_hora!.hour.toString().padLeft(2, '0')}:${_hora!.minute.toString().padLeft(2, '0')}'),
        ]),
        _grilla([for (final x in _mercadoHoy) _tarjeta(x.$1, x.$2, _hoy[x.$2], dec: x.$3)]),
        // Top 10 de EE.UU.
        const Titulo('Top 10 de EE.UU.: mayores subidas y bajadas'),
        TopMovers(abrir: _abrir),
        // Tus posiciones.
        if (pos.isNotEmpty) const Titulo('Tus posiciones'),
        if (pos.isNotEmpty) _grilla([for (final p in pos) _tarjetaPos(p)]),
        // Seguimiento.
        const Titulo('Tu seguimiento'),
        if (_lista.isEmpty) const Panel(child: Nota('Vacío. Abre cualquier activo y toca ☆ para seguirlo aquí.')),
        if (_lista.isNotEmpty) _grilla([for (final tk in _lista) _tarjeta(tk, tk, _seg[tk], sub: _seg[tk]?.nombre)]),
        const SizedBox(height: 10),
        const Nota('Toca cualquier tarjeta para ver su gráfico y sus indicadores. Datos de Yahoo Finance; se actualizan cada minuto.'),
      ]))),
    );
  }
}


// Rangos del gráfico: etiqueta, rango de Yahoo e intervalo.
const _rangos = [('1D', '1d', '5m'), ('5D', '5d', '30m'), ('1M', '1mo', '1d'), ('6M', '6mo', '1d'), ('YTD', 'ytd', '1d'), ('1A', '1y', '1d'), ('5A', '5y', '1wk'), ('Máx', 'max', '1mo')];

/// Análisis de un activo: precio, gráfico, indicadores y, si aplica, tu posición y el ranking V.H. Capital.
class VhAnalisis extends StatefulWidget {
  // Símbolo y modelo (puede ser null).
  final String sym;
  final VhModelo? m;
  // Constructor.
  const VhAnalisis(this.sym, {super.key, this.m});
  @override
  State<VhAnalisis> createState() => _VhAnalisisState();
}

class _VhAnalisisState extends State<VhAnalisis> {
  // Rango elegido (por defecto 1 año).
  int _r = 5;
  // Serie del gráfico y serie diaria de 2 años (para indicadores y medias).
  Serie? _g, _d;
  // Serie de 5 años semanal con dividendos (rendimientos largos y dividendos).
  Serie? _l;
  Map<String, double?> _ind = {};
  bool _cargando = true, _sigo = false, _medias = true;
  String? _error;
  Timer? _reloj;

  @override
  void initState() {
    super.initState();
    _cargar();
    _reloj = Timer.periodic(const Duration(seconds: 30), (_) => _cargar(silencioso: true));
    WatchlistService.list().then((l) { if (mounted) setState(() => _sigo = l.any((w) => w.ticker == widget.sym.toUpperCase())); }).catchError((_) {});
    // Queda anotado que se abrió: así entra a la actualización diaria de analistas y estadísticas.
    if (widget.m?.demo != true) AiService.logEvent('analisis', ticker: widget.sym.toUpperCase());
  }

  @override
  void dispose() { _reloj?.cancel(); super.dispose(); }

  // Carga la serie diaria (indicadores) y la del rango elegido.
  Future<void> _cargar({bool silencioso = false}) async {
    if (!silencioso) setState(() => _cargando = true);
    final r = _rangos[_r];
    final res = await Future.wait([
      Mercado.serie(widget.sym, rango: '2y', intervalo: '1d'),
      Mercado.serie(widget.sym, rango: '5y', intervalo: '1wk', eventos: true),
      if (r.$2 != '1y' && r.$2 != '2y') Mercado.serie(widget.sym, rango: r.$2, intervalo: r.$3),
    ]);
    Fund.cargar([widget.sym]).then((_) { if (mounted) setState(() {}); });
    if (!mounted) return;
    setState(() {
      _d = res[0] ?? _d;
      _l = res[1] ?? _l;
      _g = res.length > 2 ? (res[2] ?? _g) : _recorte(_d);
      _ind = _d == null ? {} : Mercado.indicadores(_d!);
      _error = _d == null && _g == null ? 'No encontré datos para «${widget.sym}». Revisa el ticker (en cripto usa el formato BTC-USD).' : null;
      _cargando = false;
    });
  }

  // 1 año a partir de la serie diaria de 2 años (sin pedirla de nuevo).
  Serie? _recorte(Serie? s) {
    if (s == null) return null;
    final lim = s.t.last.subtract(const Duration(days: 365));
    final i = math.max(0, s.t.indexWhere((d) => d.isAfter(lim)));
    return Serie(s.sym, s.nombre, s.moneda, s.bolsa, s.tipo, s.t.sublist(i), s.h.sublist(i), s.l.sublist(i), s.c.sublist(i), s.v.sublist(i), s.precio, s.previo, s.abierto);
  }

  // Rendimiento por calendario: precio de hoy contra el cierre de hace «dias» días.
  double? _ret(Serie? s, int dias) {
    if (s == null || s.t.length < 2) return null;
    final lim = s.t.last.subtract(Duration(days: dias));
    final k = s.t.lastIndexWhere((d) => !d.isAfter(lim));
    if (k < 0) return null;
    return s.precio / s.c[k] - 1;
  }

  // Valor esperado del DCF del método (ranking o tu posición).
  double? _veDe(VhModelo? m, String sym) {
    if (m == null) return null;
    final r = m.lista('ranking').where((x) => '${x['tk']}' == sym).firstOrNull;
    return toD(r?['ve']) ?? m.pos.where((p) => p.tk == sym).firstOrNull?.ve;
  }

  // Bloques de analistas y estadísticas clave (si hay datos de Finnhub).
  List<Widget> _fundamentos(String sym, Serie s) {
    final f = Fund.de(sym) ?? const <String, dynamic>{};
    final esAccion = s.tipo == 'EQUITY' || s.tipo.isEmpty;
    final a = f['analistas'] as Map?, me = f['metricas'] as Map?, pe = f['perfil'] as Map?, r = f['resultados'] as Map?;
    String num(Object? x, [int d = 2]) => toD(x) == null ? '—' : nf(toD(x), d);
    String porc(Object? x) => toD(x) == null ? '—' : '${nf(toD(x), 1)}%';
    final cap = toD(pe?['cap_musd']);
    // Mensaje cuando falta un bloque: siempre se explica por qué (nunca se oculta la sección).
    final pendiente = esAccion
        ? 'Aún no hay datos de $sym. Se agregan en la próxima actualización diaria (19:10, hora de Chile), porque lo acabas de consultar.'
        : 'No aplica a este tipo de activo (${s.tipo == 'ETF' ? 'ETF' : s.tipo == 'CRYPTOCURRENCY' ? 'cripto' : s.tipo == 'INDEX' ? 'índice' : s.tipo}).';
    return [
      const Titulo('Recomendación de analistas'),
      Panel(child: a != null ? MedidorAnalistas(Map<String, dynamic>.from(a)) : Nota(f.isEmpty ? pendiente : esAccion ? 'Sin cobertura de analistas para $sym.' : pendiente)),
      ...[
        const Titulo('Estadísticas clave'),
        if (me == null && pe == null) Panel(child: Nota(pendiente)) else
        Panel(child: Grilla([
          Dato('Capitalización', cap == null ? '—' : cap >= 1e6 ? 'US\$${nf(cap / 1e6, 2)} B' : 'US\$${nf(cap / 1e3, 1)} mil M'),
          Dato('P/E (12 meses)', num(me?['pe'], 1)),
          Dato('P/E adelantado', num(me?['pe_adelantado'], 1)),
          Dato('BPA (12 meses)', toD(me?['eps']) == null ? '—' : usd(toD(me?['eps']))),
          Dato('Rentab. dividendo', porc(me?['div_yield'])),
          Dato('Beta', num(me?['beta'])),
          Dato('Margen neto', porc(me?['margen_neto'])),
          Dato('ROE', porc(me?['roe'])),
          Dato('Crec. ingresos (año)', porc(me?['crec_ingresos'])),
          Dato('País · industria', '${pe?['pais'] ?? '—'} · ${pe?['industria'] ?? '—'}'),
          Dato('Próximos resultados', r?['fecha'] == null ? '—' : '${'${r!['fecha']}'.split('-').reversed.join('-')}${r['hora'] == 'bmo' ? ' (antes de abrir)' : r['hora'] == 'amc' ? ' (tras el cierre)' : ''}'),
          Dato('Actualizado', '${f['actualizado'] ?? ''}'.split('T').first.split('-').reversed.join('-')),
        ])),
        if (me != null || pe != null) const Nota('Fuente: Finnhub (se actualiza cada día hábil desde GitHub).'),
      ],
    ];
  }

  // Dividendos: último pago, pagos al año, rentabilidad y próxima fecha estimada.
  Widget _dividendos(Serie l, double precio) {
    final d = l.div;
    final hace1a = DateTime.now().subtract(const Duration(days: 365));
    final anual = d.where((x) => x.$1.isAfter(hace1a)).fold<double>(0, (a, x) => a + x.$2);
    DateTime? prox;
    if (d.length >= 2) {
      final gaps = [for (var i = 1; i < d.length; i++) d[i].$1.difference(d[i - 1].$1).inDays]..sort();
      final gap = gaps[gaps.length ~/ 2];
      prox = d.last.$1.add(Duration(days: gap));
      while (prox!.isBefore(DateTime.now())) { prox = prox.add(Duration(days: gap)); }
    }
    String f(DateTime x) => '${x.day.toString().padLeft(2, '0')}-${x.month.toString().padLeft(2, '0')}-${x.year}';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Grilla([
        Dato('Último dividendo', '${usd(d.last.$2, 3)} · ${f(d.last.$1)}'),
        Dato('Últimos 12 meses', usd(anual, 3)),
        Dato('Rentabilidad', pct(precio == 0 ? null : anual / precio, 2, false)),
        Dato('Próxima fecha ex [E]', prox == null ? '—' : f(prox)),
      ]),
      const SizedBox(height: 6),
      const Nota('Montos brutos por acción (Yahoo Finance). En Chile: retención de EE.UU. (normalmente 15% con W-8BEN) y luego Global Complementario.'),
    ]);
  }

  // Medias alineadas con la serie del gráfico (solo en rangos de velas diarias).
  List<double?>? _mediaParaGrafico(int k) {
    if (_g == null || _d == null || !_medias || _rangos[_r].$3 != '1d') return null;
    final todas = mediaMovil(_d!.c, k);
    final desde = _d!.c.length - _g!.c.length;
    if (desde < 0) return null;
    return todas.sublist(desde);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final sym = widget.sym.toUpperCase();
    // Datos V.H. Capital: tu posición y el ranking.
    final pos = m?.pos.where((p) => p.tk == sym).toList() ?? [];
    final rk = m?.lista('ranking').where((r) => '${r['tk']}' == sym).toList() ?? [];
    final s = _d ?? _g;
    final dia = _d?.cambioDia;
    final i = _ind;
    final mon = s?.moneda == 'USD' ? 'US\$' : '${s?.moneda ?? ''} ';
    return Scaffold(
      appBar: AppBar(title: Text(sym), actions: [
        // Seguir / dejar de seguir.
        IconButton(
          tooltip: _sigo ? 'Dejar de seguir' : 'Seguir',
          icon: Icon(_sigo ? Icons.star : Icons.star_border, color: _sigo ? AppColors.warn : null),
          onPressed: () async {
            try { if (_sigo) { await WatchlistService.remove(sym); } else { await WatchlistService.add(sym); } HapticFeedback.lightImpact(); setState(() => _sigo = !_sigo); seguimientoCambio.value++; } catch (_) {}
          },
        ),
        IconButton(tooltip: 'Actualizar', icon: const Icon(Icons.refresh), onPressed: _cargar),
      ]),
      body: _cargando && s == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Aviso(_error!, color: AppColors.down)))
              : Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1000), child: ListView(padding: const EdgeInsets.fromLTRB(14, 10, 14, 28), children: [
                  // Encabezado: nombre, bolsa, precio y variación del día.
                  Row(children: [
                    LogoActivo(sym, tam: 44),
                    const SizedBox(width: 12),
                    Expanded(child: Text(s!.nombre, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800))),
                  ]),
                  const SizedBox(height: 4),
                  Nota('${s.bolsa}${s.tipo.isEmpty ? '' : ' · ${s.tipo == 'EQUITY' ? 'Acción' : s.tipo == 'CRYPTOCURRENCY' ? 'Cripto' : s.tipo}'} · ${s.abierto ? 'mercado abierto' : 'mercado cerrado'} · Yahoo Finance'),
                  const SizedBox(height: 6),
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('$mon${nf(s.precio, s.precio >= 1000 ? 0 : 2)}', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
                    const SizedBox(width: 10),
                    Padding(padding: const EdgeInsets.only(bottom: 5), child: Text('${pct(dia, 2)} hoy', style: TextStyle(color: colorDe(dia), fontSize: 15, fontWeight: FontWeight.w700))),
                  ]),
                  const SizedBox(height: 8),
                  // Rangos.
                  SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
                    for (var k = 0; k < _rangos.length; k++)
                      Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(label: Text(_rangos[k].$1), selected: _r == k,
                          onSelected: (_) { setState(() => _r = k); _cargar(); })),
                  ])),
                  const SizedBox(height: 6),
                  // Gráfico.
                  Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (_cargando) const LinearProgressIndicator(minHeight: 2),
                    if (_g != null) GraficoPrecio(
                      t: _g!.t, c: _g!.c, v: _g!.v, moneda: mon,
                      sma50: _mediaParaGrafico(50), sma200: _mediaParaGrafico(200),
                      ref: pos.isNotEmpty ? pos.first.costo : null,
                      intradia: _rangos[_r].$3.endsWith('m') && !_rangos[_r].$3.endsWith('mo'),
                      largo: _rangos[_r].$2 == '5y' || _rangos[_r].$2 == 'max',
                      base: _rangos[_r].$2 == '1d' ? s.previo : null,
                      alto: 280,
                    ),
                    const SizedBox(height: 6),
                    Wrap(spacing: 12, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      if (_rangos[_r].$3 == '1d') FilterChip(label: const Text('Medias 50 y 200'), selected: _medias, onSelected: (v) => setState(() => _medias = v)),
                      if (_medias && _rangos[_r].$3 == '1d') ...const [
                        _Ley(Color(0xFFE3B341), 'Media 50 días'), _Ley(Color(0xFFC724B1), 'Media 200 días'),
                      ],
                      if (pos.isNotEmpty) const _Ley(Color(0xFF6FB3FF), 'Tu costo'),
                      const Nota('Toca o arrastra para ver cada día · pellizca (o Ctrl + rueda) para acercar'),
                    ]),
                  ])),
                  // Rendimientos.
                  const Titulo('Rendimiento'),
                  Rendimientos({
                    '1 semana': _ret(_d, 7), '1 mes': i['r1m'], '3 meses': _ret(_d, 91), '6 meses': i['r6m'],
                    'En el año': i['rytd'], '1 año': i['r1a'], '5 años': _ret(_l, 1826),
                  }),
                  // Precio objetivo V.H. (valor esperado del DCF del método).
                  const Titulo('Precio objetivo V.H.'),
                  Panel(child: _veDe(m, sym) != null
                      ? PrecioObjetivoVH(s.precio, _veDe(m, sym)!)
                      : Nota('$sym no tiene valor esperado del método: solo los activos del ranking V.H. Capital tienen su DCF. Mientras tanto, guíate por analistas, estadísticas e indicadores.')),
                  // Analistas y estadísticas (Finnhub, desde GitHub).
                  ..._fundamentos(sym, s),
                  // Indicadores técnicos.
                  const Titulo('Indicadores'),
                  Grilla([
                    _Indicador('RSI (14)', nf(i['rsi'], 1), i['rsi'] == null ? '' : i['rsi']! >= 70 ? 'Sobrecompra' : i['rsi']! < 30 ? 'Sobreventa' : i['rsi']! <= 50 ? 'Zona de compra preferida' : 'Neutral',
                        color: i['rsi'] == null ? null : i['rsi']! >= 70 ? AppColors.down : i['rsi']! <= 50 ? AppColors.up : AppColors.warn,
                        extra: i['rsi'] == null ? null : BarraRango(0, 100, i['rsi']!)),
                    _Indicador('Volumen hoy', i['vrel'] == null ? '—' : '${nf(i['vrel'], 2)}×', i['vprom'] == null ? '' : 'Promedio 50 días: ${volCorto(i['vprom']!)}${s.abierto ? ' · día en curso' : ''}'),
                    _Indicador('Media 50 días', i['sma50'] == null ? '—' : '$mon${nf(i['sma50'])}', i['sma50'] == null ? '' : '${s.precio >= i['sma50']! ? 'Sobre' : 'Bajo'} la media (${pct(s.precio / i['sma50']! - 1)})',
                        color: i['sma50'] == null ? null : s.precio >= i['sma50']! ? AppColors.up : AppColors.down),
                    _Indicador('Media 200 días', i['sma200'] == null ? '—' : '$mon${nf(i['sma200'])}', i['sma200'] == null ? 'Menos de 200 sesiones' : '${s.precio >= i['sma200']! ? 'Sobre' : 'Bajo'} la media (${pct(s.precio / i['sma200']! - 1)})',
                        color: i['sma200'] == null ? null : s.precio >= i['sma200']! ? AppColors.up : AppColors.down),
                    _Indicador('Rango 52 semanas', i['l52'] == null ? '—' : '${nf(i['l52'])} – ${nf(i['h52'])}',
                        i['h52'] == null ? '' : '${pct(s.precio / i['h52']! - 1)} desde el máximo',
                        extra: i['l52'] == null ? null : BarraRango(i['l52']!, i['h52']!, s.precio)),
                    _Indicador('ATR (14)', i['atr'] == null ? '—' : '$mon${nf(i['atr'])}', i['atr'] == null ? '' : 'Movimiento diario típico: ${pct(i['atr']! / s.precio, 1, false)}'),
                  ]),
                  // V.H. Capital: tu posición.
                  if (pos.isNotEmpty) ...[
                    const Titulo('Tu posición'),
                    Panel(child: Grilla([
                      Dato('Acciones', nf(pos.first.acc, pos.first.acc % 1 == 0 ? 0 : 4)),
                      Dato('Costo promedio', usd(pos.first.costo)),
                      Dato('Valor hoy', usd(pos.first.acc * s.precio, 0)),
                      Dato('Ganancia', pct(pos.first.costo == 0 ? null : s.precio / pos.first.costo - 1), color: colorDe(s.precio - pos.first.costo)),
                    ])),
                  ],
                  // V.H. Capital: ranking.
                  const Titulo('Ranking V.H. Capital'),
                  if (rk.isEmpty) Panel(child: Nota('$sym no está entre los ${m?.lista('ranking').length ?? 0} activos analizados del ranking${m?.d?['corte_rk'] == null ? '' : ' del ${m!.d!['corte_rk']}'}.')),
                  if (rk.isNotEmpty) ...[
                    Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        if (rk.first['ver'] != null) Etiqueta('${rk.first['ver']}', tono: tonoVeredicto('${rk.first['ver']}')),
                        const SizedBox(width: 8),
                        Expanded(child: Nota('Puesto ${rk.first['n']} · aprueba ${pct(toD(rk.first['ap']), 0, false)} del filtro · ranking del ${m?.d?['corte_rk'] ?? ''}')),
                      ]),
                      const SizedBox(height: 8),
                      Grilla([
                        Dato('Valor esperado (DCF)', usd(toD(rk.first['ve']))),
                        Dato('Descuento hoy', pct(toD(rk.first['ve']) == null ? null : 1 - s.precio / toD(rk.first['ve'])!), color: colorDe(toD(rk.first['ve']) == null ? null : 1 - s.precio / toD(rk.first['ve'])!)),
                      ]),
                    ])),
                  ],
                  // Registrar una compra de este activo.
                  // Asistente IA sobre este activo.
                  if (m != null) Padding(padding: const EdgeInsets.only(top: 14), child: Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2F81F7), foregroundColor: Colors.white),
                        onPressed: () => abrirAsistente(context, m, ticker: sym, texto: 'Analiza $sym con el método V.H. Capital', enviar: true),
                        icon: const Icon(Icons.auto_awesome, size: 18), label: const Text('Analizar con IA')),
                    OutlinedButton.icon(onPressed: () => abrirAsistente(context, m, ticker: sym, texto: 'Compara $sym con '),
                        icon: const Icon(Icons.compare_arrows, size: 18), label: const Text('Comparar')),
                  ])),
                  if (m != null) Padding(padding: const EdgeInsets.only(top: 8), child: Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton.icon(onPressed: () => dialogoOperacion(context, m, true, tk0: sym, precio: s.precio), icon: const Icon(Icons.add, size: 18), label: const Text('Registrar compra')),
                    if (pos.isNotEmpty) OutlinedButton.icon(onPressed: () => dialogoOperacion(context, m, false, tk0: sym, precio: s.precio), icon: const Icon(Icons.remove, size: 18), label: const Text('Registrar venta')),
                  ])),
                  const SizedBox(height: 12),
                  // Dividendos.
                  const Titulo('Dividendos'),
                  Panel(child: (_l?.div ?? []).isNotEmpty
                      ? _dividendos(_l!, s.precio)
                      : Nota(_l == null ? 'Cargando el historial de dividendos…' : '$sym no pagó dividendos en los últimos 5 años.')),
                  // Noticias.
                  const Titulo('Noticias'),
                  ListaNoticias([sym], max: 6),
                  const SizedBox(height: 8),
                  Nota('Fuente: Yahoo Finance (velas diarias de 2 años para los indicadores). RSI de Wilder; medias simples. Precio y variación ${s.abierto ? 'en vivo' : 'del último cierre'}.'),
                ]))),
    );
  }
}

// Leyenda de color.
class _Ley extends StatelessWidget {
  final Color c; final String t;
  const _Ley(this.c, this.t);
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 14, height: 3, color: c), const SizedBox(width: 5), Text(t, style: const TextStyle(fontSize: 13, color: AppColors.mut))]);
}


// Tarjeta de indicador: título, valor grande, lectura en palabras y, opcional, una barra.
class _Indicador extends StatelessWidget {
  final String t, v, lectura; final Color? color; final Widget? extra;
  const _Indicador(this.t, this.v, this.lectura, {this.color, this.extra});
  @override
  Widget build(BuildContext context) {
    final ay = ayudaDeDato(t);
    final p = Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Flexible(child: Text(t, style: const TextStyle(fontSize: 13, color: AppColors.mut))),
          if (ay != null) const Padding(padding: EdgeInsets.only(left: 3), child: Icon(Icons.info_outline, size: 14, color: Color(0xFF6FB3FF))),
        ]),
        const SizedBox(height: 2),
        Text(v, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        if (lectura.isNotEmpty) Text(lectura, style: TextStyle(fontSize: 13, color: color ?? AppColors.mut, fontWeight: color == null ? FontWeight.w400 : FontWeight.w600)),
        if (extra != null) Padding(padding: const EdgeInsets.only(top: 8), child: extra!),
      ]));
    return ay == null ? p : InkWell(borderRadius: BorderRadius.circular(16), onTap: () => mostrarAyuda(context, t, ay), child: p);
  }
}

// ═════════════════════════ MERCADO DENTRO DE INICIO ═════════════════════════
// Piezas sueltas para que buscar y analizar un activo esté en el Inicio (no en una pestaña aparte).

/// Abre el análisis de un activo (y lo anota para las tendencias y la actualización diaria).
Future<void> abrirActivo(BuildContext context, VhModelo m, String sym) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => VhAnalisis(sym, m: m)));

/// Tarjeta compacta de un activo: nombre, variación, precio y mini gráfico.
Widget tarjetaActivo(BuildContext context, VhModelo m, String titulo, String sym, Serie? s, {int dec = 2, String? sub, bool logo = true, VoidCallback? alMantener}) {
  final ch = s?.cambioDia;
  return InkWell(
    onTap: () => abrirActivo(context, m, sym),
    onLongPress: alMantener,
    borderRadius: BorderRadius.circular(14),
    child: Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(color: const Color(0xFF10151F), border: Border.all(color: const Color(0xFF1E2736)), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (logo) ...[LogoActivo(sym, tam: 22), const SizedBox(width: 6)],
          Expanded(child: Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: logo ? Colores.de(sym) : null))),
          Text(pct(ch, 2), style: TextStyle(color: colorDe(ch), fontSize: 13, fontWeight: FontWeight.w700)),
        ]),
        if (sub != null) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.mut, fontSize: 12.5)),
        Text(s == null ? '—' : nf(s.precio, dec), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        if (s != null) Spark(s.c, color: (ch ?? 0) >= 0 ? AppColors.up : AppColors.down, alto: 26),
      ]),
    ),
  );
}

/// Grilla responsiva de tarjetas (2 en teléfono, 3–4 en pantallas anchas).
Widget grillaActivos(List<Widget> hijos) => LayoutBuilder(builder: (c, k) {
      final cols = k.maxWidth > 900 ? 4 : k.maxWidth > 560 ? 3 : 2;
      final w = (k.maxWidth - (cols - 1) * 8) / cols;
      return Wrap(spacing: 8, runSpacing: 8, children: hijos.map((h) => SizedBox(width: w, child: h)).toList());
    });

/// Avisa a la lista de seguimiento que cambió (se agregó o quitó un activo).
final seguimientoCambio = ValueNotifier<int>(0);

/// Agrega un activo a la lista de seguimiento y lo confirma.
Future<void> seguir(BuildContext context, String sym) async {
  try {
    await WatchlistService.add(sym);
    seguimientoCambio.value++;
    HapticFeedback.lightImpact();
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$sym agregado a tu seguimiento')));
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo agregar $sym')));
  }
}

/// Busca y agrega un activo a la lista de seguimiento sin salir de la pantalla.
Future<void> agregarASeguimiento(BuildContext context) async {
  final q = TextEditingController();
  List<Map<String, String>> res = [];
  Timer? espera;
  await showDialog(context: context, builder: (c) => StatefulBuilder(builder: (c, set) => AlertDialog(
    title: const Text('Agregar a tu seguimiento'),
    content: SizedBox(width: 420, child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: q, autofocus: true, decoration: const InputDecoration(hintText: 'Ticker o nombre (ej. AAPL, Tesla)', prefixIcon: Icon(Icons.search)),
          onChanged: (v) { espera?.cancel(); espera = Timer(const Duration(milliseconds: 350), () async { final r = await Mercado.buscar(v); set(() => res = r); }); }),
      const SizedBox(height: 8),
      for (final r in res.take(6)) ListTile(dense: true, contentPadding: EdgeInsets.zero,
          leading: LogoActivo(r['sym']!, tam: 28),
          title: Text(r['sym']!, style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(r['nombre'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: const Icon(Icons.add_circle_outline, color: AppColors.up),
          onTap: () async { Navigator.pop(c); await seguir(context, r['sym']!); }),
    ])),
    actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cerrar'))],
  )));
  espera?.cancel();
}


/// Cuántos activos sigues (para la lista «Primeros pasos»).
final cantidadSeguimiento = ValueNotifier<int?>(null);

/// Buscador de acciones, ETF y cripto: escribe y toca para analizar.
class BuscadorActivos extends StatefulWidget {
  final VhModelo m;
  const BuscadorActivos(this.m, {super.key});
  @override
  State<BuscadorActivos> createState() => _BuscadorActivosState();
}

class _BuscadorActivosState extends State<BuscadorActivos> {
  final _q = TextEditingController();
  Timer? _espera;
  List<Map<String, String>> _res = [];
  bool _buscando = false;
  // Últimos activos abiertos (en este equipo), para volver a ellos de un toque.
  List<String> _recientes = [];
  @override
  void initState() { super.initState(); _leerRecientes(); }
  @override
  void dispose() { _espera?.cancel(); _q.dispose(); super.dispose(); }
  Future<void> _leerRecientes() async {
    final sp = await SharedPreferences.getInstance();
    if (mounted) setState(() => _recientes = sp.getStringList('vh_recientes') ?? []);
  }
  Future<void> _anotar(String sym) async {
    final sp = await SharedPreferences.getInstance();
    final l = [sym, ...(sp.getStringList('vh_recientes') ?? []).where((x) => x != sym)].take(8).toList();
    await sp.setStringList('vh_recientes', l);
    if (mounted) setState(() => _recientes = l);
  }

  void _buscar(String q) {
    _espera?.cancel();
    if (q.trim().isEmpty) { setState(() { _res = []; _buscando = false; }); return; }
    setState(() => _buscando = true);
    _espera = Timer(const Duration(milliseconds: 350), () async {
      final r = await Mercado.buscar(q);
      if (mounted && _q.text == q) setState(() { _res = r; _buscando = false; });
    });
  }

  void _abrir(String sym) {
    if (!widget.m.demo) AiService.logEvent('busqueda', ticker: sym);
    _anotar(sym);
    _q.clear(); setState(() => _res = []);
    abrirActivo(context, widget.m, sym);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: _q,
          onChanged: _buscar,
          textInputAction: TextInputAction.search,
          onSubmitted: (v) { if (_res.isNotEmpty) { _abrir(_res.first['sym']!); } else if (v.trim().isNotEmpty) { _abrir(v.trim().toUpperCase()); } },
          decoration: InputDecoration(
            hintText: 'Busca y analiza: acción, ETF o cripto (ej. MSFT, Nvidia, Bitcoin)',
            prefixIcon: const Icon(Icons.search),
            filled: true, fillColor: const Color(0xFF10151F),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF1E2736))),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF1E2736))),
            suffixIcon: _q.text.isEmpty ? null : IconButton(icon: const Icon(Icons.close), onPressed: () { _q.clear(); _buscar(''); }),
          ),
        ),
        if (_buscando) const Padding(padding: EdgeInsets.only(top: 4), child: LinearProgressIndicator(minHeight: 2)),
        if (_res.isNotEmpty) Panel(child: Column(children: _res.map((r) => ListTile(
              dense: true, contentPadding: EdgeInsets.zero,
              leading: LogoActivo(r['sym']!, tam: 30),
              title: Text.rich(TextSpan(children: [
                TextSpan(text: r['sym'], style: const TextStyle(fontWeight: FontWeight.w800)),
                TextSpan(text: '  ${r['nombre']}', style: const TextStyle(color: AppColors.mut)),
              ]), maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Etiqueta('${r['tipo']} · ${r['bolsa']}'),
                IconButton(tooltip: 'Seguir', icon: const Icon(Icons.star_border, color: AppColors.warn), onPressed: () => seguir(context, r['sym']!)),
              ]),
              onTap: () => _abrir(r['sym']!),
            )).toList())),
        if (_q.text.isNotEmpty && !_buscando && _res.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Nota('Sin resultados. Prueba con el ticker exacto (ej. TRMD) y presiona Enter.')),
        if (_res.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 4, left: 4), child: Nota('Toca para analizar · toca la estrella para seguirlo en tu lista')),
        if (_q.text.isEmpty && _recientes.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: SizedBox(height: 34, child: ListView(scrollDirection: Axis.horizontal, children: [
              const Padding(padding: EdgeInsets.only(right: 6, top: 8), child: Text('Recientes:', style: TextStyle(fontSize: 13, color: AppColors.mut))),
              for (final r in _recientes) Padding(padding: const EdgeInsets.only(right: 6), child: ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: LogoActivo(r, tam: 18),
                  label: Text(r, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  onPressed: () => _abrir(r))),
            ]))),
      ]);
}

/// Tu lista de seguimiento (☆), con precio y mini gráfico; se actualiza cada 30 segundos.
class SeguimientoTarjetas extends StatefulWidget {
  final VhModelo m;
  const SeguimientoTarjetas(this.m, {super.key});
  @override
  State<SeguimientoTarjetas> createState() => _SeguimientoTarjetasState();
}

class _SeguimientoTarjetasState extends State<SeguimientoTarjetas> {
  final Map<String, Serie?> _s = {};
  List<String>? _lista;
  Timer? _reloj;
  @override
  void initState() { super.initState(); _cargar(); _reloj = Timer.periodic(const Duration(seconds: 30), (_) => _cargar()); seguimientoCambio.addListener(_cargar); }
  @override
  void dispose() { _reloj?.cancel(); seguimientoCambio.removeListener(_cargar); super.dispose(); }

  // Mantener presionada una tarjeta: quitarla de la lista.
  Future<void> _quitar(String tk) async {
    HapticFeedback.mediumImpact();
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: Text('¿Quitar $tk de tu seguimiento?'),
      actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Quitar'))],
    ));
    if (ok != true) return;
    try { await WatchlistService.remove(tk); } catch (_) {}
    _cargar();
  }

  Future<void> _agregar() => agregarASeguimiento(context);

  Future<void> _cargar() async {
    try { _lista = (await WatchlistService.list()).map((w) => w.ticker).toList(); } catch (_) { _lista ??= []; }
    cantidadSeguimiento.value = _lista!.length;
    await Future.wait([for (final tk in _lista!) Mercado.serie(tk, rango: '1mo', intervalo: '1d').then((s) => _s[tk] = s)]);
    if (mounted) setState(() {});
  }
  @override
  Widget build(BuildContext context) {
    final l = _lista;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const Expanded(child: Titulo('Tu lista de seguimiento')),
        if (l != null && l.isNotEmpty) Nota('${l.length} activo${l.length == 1 ? '' : 's'}'),
      ]),
      if (l == null) const Panel(child: LinearProgressIndicator(minHeight: 2)),
      if (l != null && l.isEmpty) InkWell(borderRadius: BorderRadius.circular(16), onTap: _agregar, child: const Panel(child: Row(children: [
        Icon(Icons.star_border, color: AppColors.warn),
        SizedBox(width: 10),
        Expanded(child: Text('Aún no sigues ningún activo. Toca aquí para agregar uno y verlo con su precio en vivo.', style: TextStyle(fontSize: 13.5))),
        Icon(Icons.add_circle_outline, color: AppColors.up),
      ]))),
      if (l != null && l.isNotEmpty) grillaActivos([
        for (final tk in l) tarjetaActivo(context, widget.m, tk, tk, _s[tk], sub: _s[tk]?.nombre, alMantener: () => _quitar(tk)),
        InkWell(
          onTap: _agregar,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 96,
            decoration: BoxDecoration(border: Border.all(color: const Color(0xFF2F81F7), width: 1.2), borderRadius: BorderRadius.circular(14), color: const Color(0xFF2F81F7).withOpacity(0.06)),
            child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.add, color: Color(0xFF6FB3FF)),
              SizedBox(height: 4),
              Text('Agregar', style: TextStyle(color: Color(0xFF6FB3FF), fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      ]),
      if (l != null && l.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 4, left: 2), child: Nota('Toca una tarjeta para analizarla · mantén presionada para quitarla')),
    ]);
  }
}

/// Mercado de hoy: índices, dólar, tasas, materias primas y cripto.
class MercadoHoyTarjetas extends StatefulWidget {
  final VhModelo m;
  const MercadoHoyTarjetas(this.m, {super.key});
  @override
  State<MercadoHoyTarjetas> createState() => _MercadoHoyTarjetasState();
}

class _MercadoHoyTarjetasState extends State<MercadoHoyTarjetas> {
  final Map<String, Serie?> _s = {};
  DateTime? _hora;
  Timer? _reloj;
  @override
  void initState() { super.initState(); _cargar(); _reloj = Timer.periodic(const Duration(seconds: 60), (_) => _cargar()); }
  @override
  void dispose() { _reloj?.cancel(); super.dispose(); }
  Future<void> _cargar() async {
    await Future.wait([for (final x in _mercadoHoy) Mercado.serie(x.$2, rango: '1mo', intervalo: '1d').then((s) => _s[x.$2] = s)]);
    if (mounted) setState(() => _hora = DateTime.now());
  }
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(child: Titulo('Mercado hoy')),
          Nota(_hora == null ? 'cargando…' : 'Yahoo Finance · ${_hora!.hour.toString().padLeft(2, '0')}:${_hora!.minute.toString().padLeft(2, '0')}'),
        ]),
        grillaActivos([for (final x in _mercadoHoy) tarjetaActivo(context, widget.m, x.$1, x.$2, _s[x.$2], dec: x.$3, logo: false)]),
      ]);
}

/// Pestaña «Noticias»: de tus posiciones, de tu seguimiento y del mercado general.
class VhNoticias extends StatefulWidget {
  final VhModelo m;
  const VhNoticias(this.m, {super.key});
  @override
  State<VhNoticias> createState() => _VhNoticiasState();
}

class _VhNoticiasState extends State<VhNoticias> {
  List<String> _seg = [];
  int _filtro = 0;
  @override
  void initState() {
    super.initState();
    WatchlistService.list().then((l) { if (mounted) setState(() => _seg = l.map((w) => w.ticker).toList()); }).catchError((_) {});
  }
  @override
  Widget build(BuildContext context) {
    final pos = ([...widget.m.pos]..sort((a, b) => b.valor.compareTo(a.valor))).map((p) => p.tk).toList();
    final grupos = <(String, List<String>)>[
      if (pos.isNotEmpty) ('Tus posiciones', pos.take(8).toList()),
      if (_seg.isNotEmpty) ('Tu seguimiento', _seg.take(8).toList()),
      ('Mercado general', const ['SPY', 'QQQ', 'DIA']),
    ];
    final f = _filtro.clamp(0, grupos.length - 1);
    return Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1100), child: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 90), children: [
      const Titulo('Noticias'),
      Wrap(spacing: 8, runSpacing: 6, children: [
        for (var k = 0; k < grupos.length; k++)
          ChoiceChip(label: Text(grupos[k].$1), selected: f == k, onSelected: (_) => setState(() => _filtro = k)),
      ]),
      const SizedBox(height: 8),
      ListaNoticias(grupos[f].$2, key: ValueKey(grupos[f].$1), max: 20),
      const SizedBox(height: 8),
      const Nota('Fuente: Yahoo Finance. Toca una noticia para abrirla.'),
    ])));
  }
}
