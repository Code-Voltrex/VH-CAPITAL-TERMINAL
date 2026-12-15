// Piezas visuales de V.H. Capital: colores y logos por activo, fundamentos (Finnhub vía Supabase), noticias,
// historia de la cartera (valor vs invertido), mapa de posiciones, Top 10 de EE.UU., analistas y precio objetivo.
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
// Material Design.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
// Supabase (fundamentos y movimientos del mercado).
import 'package:supabase_flutter/supabase_flutter.dart';
// Abrir noticias en el navegador.
import 'package:url_launcher/url_launcher.dart';
// Guardar colores aprendidos.
import 'package:shared_preferences/shared_preferences.dart';
// Paleta común.
import '../theme.dart';
// Módulo V.H. Capital.
import 'vh_grafico.dart';
import 'vh_mercado.dart';
import 'vh_model.dart';
import 'vh_util.dart';

// ═════════════════════════ COLORES POR ACTIVO ═════════════════════════
/// Color representativo de cada activo: el de su marca; si no se conoce, el que domina su logo;
/// y si dos activos quedan con colores parecidos en la misma vista, se separan.
class Colores {
  // Colores de marca conocidos.
  static const _marca = <String, int>{
    'AAPL': 0xFFA3AAAE, 'MSFT': 0xFF00A4EF, 'GOOGL': 0xFF4285F4, 'GOOG': 0xFF4285F4, 'AMZN': 0xFFFF9900, 'META': 0xFF0866FF, 'NVDA': 0xFF76B900,
    'TSLA': 0xFFE82127, 'TSM': 0xFFC4161C, 'AVGO': 0xFFCC092F, 'AMD': 0xFFED1C24, 'INTC': 0xFF0071C5, 'NFLX': 0xFFE50914, 'ORCL': 0xFFF80000,
    'CRM': 0xFF00A1E0, 'ADBE': 0xFFFA0F00, 'IBM': 0xFF1F70C1, 'CSCO': 0xFF049FD9, 'QCOM': 0xFF3253DC, 'MU': 0xFF0072CE, 'ASML': 0xFF1A3EAF,
    'KLAC': 0xFF1A75CF, 'LRCX': 0xFF3866B0, 'TXN': 0xFFCC0000, 'ARM': 0xFF0091BD, 'PLTR': 0xFFB8BCC4, 'SNOW': 0xFF29B5E8, 'CRWD': 0xFFE01F3D,
    'PANW': 0xFFFA582D, 'NOW': 0xFF81B5A1, 'UBER': 0xFFD9D9D9, 'ABNB': 0xFFFF5A5F, 'BKNG': 0xFF2C6FD6, 'SHOP': 0xFF95BF47, 'PYPL': 0xFF1E6CCB,
    'V': 0xFF3A4BC4, 'MA': 0xFFEB001B, 'JPM': 0xFFA27A50, 'BAC': 0xFFE31837, 'GS': 0xFF6B9BD2, 'C': 0xFF056DAE, 'WFC': 0xFFD71E28, 'BRK-B': 0xFF7F6BC4,
    'KO': 0xFFF40009, 'PEP': 0xFF2A6FC9, 'MCD': 0xFFFFC72C, 'SBUX': 0xFF00A862, 'NKE': 0xFFE0E0E0, 'DIS': 0xFF3A5BD9, 'WMT': 0xFF0071CE,
    'COST': 0xFFE31837, 'HD': 0xFFF96302, 'LOW': 0xFF2F6CB5, 'UNH': 0xFF2B5BD7, 'JNJ': 0xFFD51900, 'PFE': 0xFF0093D0, 'LLY': 0xFFD52B1E,
    'MRK': 0xFF00857C, 'ABBV': 0xFF3D5AFE, 'CVS': 0xFFCC0000, 'XOM': 0xFFED1B2D, 'CVX': 0xFF2E7DD1, 'BA': 0xFF2F5FD0, 'CAT': 0xFFFFCD11,
    'DE': 0xFF4CA33A, 'GE': 0xFF3B73B9, 'LMT': 0xFF3A6EA5, 'RTX': 0xFFD0021B, 'HAL': 0xFFCC0000, 'SLB': 0xFF3D5AFE, 'BWA': 0xFF1C8FD6,
    'ZTO': 0xFF2F62C7, 'BCS': 0xFF00AEEF, 'RDDT': 0xFFFF4500, 'VST': 0xFF22B0E6, 'NU': 0xFF9B3BE0, 'UAL': 0xFF2F7FD8, 'AAL': 0xFF0078D2,
    'SPOT': 0xFF1DB954, 'COIN': 0xFF2F6BFF, 'MSTR': 0xFFF2A900, 'SOFI': 0xFF00A9CE, 'HOOD': 0xFF00C805, 'CI': 0xFF0E7FC1, 'OSCR': 0xFF3D7CF0,
    'AXON': 0xFFFFD600, 'INTU': 0xFF2CA01C, 'SPCX': 0xFFC9CED6, 'SKHY': 0xFFF04E23, 'ANTH': 0xFFD97757, 'MAIN': 0xFF2E5E9E, 'IONQ': 0xFF8E6CF0,
    'QBTS': 0xFF2EB6E8, 'OPEN': 0xFF1C6EF2, 'GPUS': 0xFFE0A030, 'TANH': 0xFF2EA043, 'PRZO': 0xFFB0B0B0, 'CHTR': 0xFF2F6FD6, 'AVAV': 0xFF3A8DDE,
    'BTC-USD': 0xFFF7931A, 'ETH-USD': 0xFF8A9CF0, 'SOL-USD': 0xFF9945FF, 'GC=F': 0xFFD4AF37, 'CL=F': 0xFF8D6E63,
  };
  // Paleta de respaldo (distinguible sobre fondo oscuro).
  static const _respaldo = [0xFF6FB3FF, 0xFFE3B341, 0xFF3FB950, 0xFFC724B1, 0xFF00BCD4, 0xFFFF7B72, 0xFFA371F7, 0xFFF0883E, 0xFF56D364, 0xFF79C0FF,
    0xFFDB61A2, 0xFFD29922, 0xFF2EA6A0, 0xFFBC8CFF, 0xFFFFA657, 0xFF8DDB8C];
  // Colores aprendidos de los logos (los no conocidos) y asignaciones sin choques por vista.
  static final Map<String, Color> _aprendidos = {};
  static final Map<String, Color> _asignados = {};
  static final Set<String> _intentados = {};
  // Avisa a la UI cuando un color cambia.
  static final cambio = ValueNotifier<int>(0);
  static SharedPreferences? _sp;

  /// Carga los colores aprendidos guardados.
  static Future<void> iniciar() async {
    _sp ??= await SharedPreferences.getInstance();
    for (final k in _sp!.getKeys().where((k) => k.startsWith('vh_col_'))) {
      final v = _sp!.getInt(k);
      if (v != null) _aprendidos[k.substring(7)] = Color(v);
    }
  }

  // Color base de un activo (sin separar choques).
  static Color base(String tk) {
    final t = tk.toUpperCase();
    final m = _marca[t];
    if (m != null) return _legible(Color(m));
    final a = _aprendidos[t];
    if (a != null) return _legible(a);
    var h = 0;
    for (final c in t.codeUnits) { h = (h * 31 + c) & 0x7fffffff; }
    return Color(_respaldo[h % _respaldo.length]);
  }

  /// Color final de un activo (respeta la separación hecha por [asignar]).
  static Color de(String tk) => _asignados[tk.toUpperCase()] ?? base(tk);

  /// Asigna colores a un grupo que se muestra junto (cartera, top 10…): si dos se parecen, el segundo cambia de tono.
  static void asignar(Iterable<String> tks) {
    final usados = <HSLColor>[];
    for (final tk in tks) {
      var h = HSLColor.fromColor(base(tk));
      var intentos = 0;
      while (usados.any((u) => _parecidos(u, h)) && intentos < 10) {
        h = h.saturation < 0.2
            ? h.withLightness(((h.lightness + 0.17) % 0.55) + 0.35)
            : h.withHue((h.hue + 38) % 360).withLightness((h.lightness).clamp(0.45, 0.68));
        intentos++;
      }
      usados.add(h);
      _asignados[tk.toUpperCase()] = h.toColor();
    }
    cambio.value++;
  }

  static bool _parecidos(HSLColor a, HSLColor b) {
    if (a.saturation < 0.2 && b.saturation < 0.2) return (a.lightness - b.lightness).abs() < 0.12;
    if (a.saturation < 0.2 || b.saturation < 0.2) return false;
    final dh = (a.hue - b.hue).abs();
    return math.min(dh, 360 - dh) < 22 && (a.lightness - b.lightness).abs() < 0.18;
  }

  // Aclara los colores muy oscuros para que se vean sobre el fondo negro.
  static Color _legible(Color c) {
    final h = HSLColor.fromColor(c);
    if (h.lightness < 0.42) return h.withLightness(0.5).toColor();
    return c;
  }

  /// Aprende el color dominante del logo de un activo que no está en la lista de marcas.
  static Future<void> aprender(String tk, ImageProvider img) async {
    final t = tk.toUpperCase();
    if (_marca.containsKey(t) || _aprendidos.containsKey(t) || !_intentados.add(t)) return;
    try {
      final c = Completer<ui.Image>();
      final s = img.resolve(const ImageConfiguration());
      late ImageStreamListener l;
      l = ImageStreamListener((info, _) { if (!c.isCompleted) c.complete(info.image); s.removeListener(l); },
          onError: (e, _) { if (!c.isCompleted) c.completeError(e); s.removeListener(l); });
      s.addListener(l);
      final im = await c.future.timeout(const Duration(seconds: 8));
      final bd = await im.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (bd == null) return;
      // Promedio de los píxeles con color (ignora transparentes, blancos, negros y grises).
      double r = 0, g = 0, b = 0, w = 0;
      final paso = math.max(1, (im.width * im.height / 4000).floor());
      for (var i = 0; i < im.width * im.height; i += paso) {
        final o = i * 4;
        final a = bd.getUint8(o + 3);
        if (a < 200) continue;
        final rr = bd.getUint8(o), gg = bd.getUint8(o + 1), bb = bd.getUint8(o + 2);
        final mx = math.max(rr, math.max(gg, bb)), mn = math.min(rr, math.min(gg, bb));
        final sat = mx == 0 ? 0.0 : (mx - mn) / mx;
        if (sat < 0.25 || mx < 40) continue;
        final peso = sat * sat;
        r += rr * peso; g += gg * peso; b += bb * peso; w += peso;
      }
      if (w < 1) return;
      final col = Color.fromARGB(255, (r / w).round(), (g / w).round(), (b / w).round());
      _aprendidos[t] = col;
      _sp ??= await SharedPreferences.getInstance();
      await _sp!.setInt('vh_col_$t', col.value);
      cambio.value++;
    } catch (_) {}
  }
}

// ═════════════════════════ FUNDAMENTOS (Finnhub vía Supabase) ═════════════════════════
class Fund {
  static final Map<String, Map<String, dynamic>> _cache = {};
  static final Set<String> _pedidos = {};
  static final cambio = ValueNotifier<int>(0);

  /// Lo guardado de un activo (null si no hay).
  static Map<String, dynamic>? de(String tk) => _cache[tk.toUpperCase()];

  /// Carga en lote (una consulta) los activos que falten.
  static Future<void> cargar(Iterable<String> tks) async {
    final f = tks.map((t) => t.toUpperCase()).where((t) => !_pedidos.contains(t)).toSet().toList();
    if (f.isEmpty) return;
    _pedidos.addAll(f);
    try {
      final r = await Supabase.instance.client.from('vh_fundamentos').select().inFilter('ticker', f);
      for (final x in (r as List)) { _cache['${x['ticker']}'] = Map<String, dynamic>.from(x as Map); }
      cambio.value++;
    } catch (_) {}
  }
}

// ═════════════════════════ LOGO ═════════════════════════
/// Logo del activo en un círculo; si no hay logo, sus iniciales sobre su color.
class LogoActivo extends StatefulWidget {
  final String tk;
  final double tam;
  const LogoActivo(this.tk, {super.key, this.tam = 34});
  @override
  State<LogoActivo> createState() => _LogoActivoState();
}

class _LogoActivoState extends State<LogoActivo> {
  // Índice de la fuente que se está probando.
  int _k = 0;
  List<String> get _urls {
    final t = widget.tk.toUpperCase();
    if (t.startsWith('^') || t.contains('=') || t.endsWith('-USD')) return const [];
    final l = (Fund.de(t)?['perfil'] as Map?)?['logo'];
    return [if (l is String && l.startsWith('http')) l, 'https://financialmodelingprep.com/image-stock/$t.png'];
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.tam;
    final urls = _urls;
    Widget iniciales() {
      final t = widget.tk.replaceAll('^', '').split(RegExp(r'[-=.]')).first;
      return Container(
        width: s, height: s, alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: Colores.de(widget.tk).withOpacity(0.22), border: Border.all(color: Colores.de(widget.tk).withOpacity(0.7))),
        child: Text(t.length > 4 ? t.substring(0, 4) : t, style: TextStyle(color: Colores.de(widget.tk), fontWeight: FontWeight.w800, fontSize: s * (t.length > 3 ? 0.26 : 0.32))),
      );
    }
    if (_k >= urls.length) return iniciales();
    final img = NetworkImage(urls[_k]);
    Colores.aprender(widget.tk, img);
    return Container(
      width: s, height: s, padding: EdgeInsets.all(s * 0.12),
      decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
      child: ClipOval(child: Image(image: img, fit: BoxFit.contain, errorBuilder: (c, e, st) {
        WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _k++); });
        return const SizedBox.shrink();
      })),
    );
  }
}

// ═════════════════════════ NOTICIAS (Yahoo Finance) ═════════════════════════
class Noticias {
  static final Map<String, (DateTime, List<Map<String, dynamic>>)> _cache = {};

  /// Noticias recientes de uno o varios activos (sin repetir, más nuevas primero).
  static Future<List<Map<String, dynamic>>> de(List<String> tks, {int max = 8}) async {
    final todas = <String, Map<String, dynamic>>{};
    await Future.wait(tks.take(6).map((t) async {
      final c = _cache[t];
      List<Map<String, dynamic>> l;
      if (c != null && DateTime.now().difference(c.$1).inMinutes < 15) {
        l = c.$2;
      } else {
        try {
          final j = await Mercado.json('https://query1.finance.yahoo.com/v1/finance/search?q=${Uri.encodeComponent(t)}&quotesCount=0&newsCount=8');
          l = [for (final n in (j['news'] as List? ?? [])) Map<String, dynamic>.from(n as Map)];
          _cache[t] = (DateTime.now(), l);
        } catch (_) {
          l = [];
        }
      }
      for (final n in l) { todas['${n['uuid'] ?? n['link']}'] = {...n, '_tk': t}; }
    }));
    final r = todas.values.toList()..sort((a, b) => (toD(b['providerPublishTime']) ?? 0).compareTo(toD(a['providerPublishTime']) ?? 0));
    return r.take(max).toList();
  }
}

String haceCuanto(double? ts) {
  if (ts == null) return '';
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ts.toInt() * 1000));
  if (d.inMinutes < 60) return 'hace ${math.max(1, d.inMinutes)} min';
  if (d.inHours < 24) return 'hace ${d.inHours} h';
  return 'hace ${d.inDays} d';
}

/// Lista de noticias (toca para abrir).
class ListaNoticias extends StatefulWidget {
  final List<String> tks;
  final int max;
  const ListaNoticias(this.tks, {super.key, this.max = 6});
  @override
  State<ListaNoticias> createState() => _ListaNoticiasState();
}

class _ListaNoticiasState extends State<ListaNoticias> {
  late Future<List<Map<String, dynamic>>> _f = Noticias.de(widget.tks, max: widget.max);
  @override
  void didUpdateWidget(covariant ListaNoticias old) {
    super.didUpdateWidget(old);
    if (old.tks.join() != widget.tks.join()) _f = Noticias.de(widget.tks, max: widget.max);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(
        future: _f,
        builder: (c, s) {
          if (!s.hasData) return const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator(minHeight: 2));
          if (s.data!.isEmpty) return const Panel(child: Nota('Sin noticias recientes en Yahoo Finance.'));
          return Panel(child: Column(children: [
            for (final n in s.data!)
              InkWell(
                onTap: () => launchUrl(Uri.parse('${n['link']}'), mode: LaunchMode.externalApplication),
                child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  LogoActivo('${n['_tk']}', tam: 26),
                  const SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${n['title']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.3)),
                    const SizedBox(height: 3),
                    Text('${n['publisher'] ?? ''} · ${haceCuanto(toD(n['providerPublishTime']))}', style: const TextStyle(color: AppColors.mut, fontSize: 12.5)),
                  ])),
                ])),
              ),
            const Align(alignment: Alignment.centerRight, child: Nota('Fuente: Yahoo Finance (en inglés)')),
          ]));
        },
      );
}

// ═════════════════════════ HISTORIA DE LA CARTERA ═════════════════════════
/// Valor de la cartera y capital neto invertido, día a día, desde la primera operación registrada.
class HistoriaCartera {
  final List<DateTime> t;
  final List<double> valor, invertido;
  // Dinero nuevo que entró cada día (para no confundirlo con ganancia) y si son horas de un día (1D).
  final List<double> flujos;
  final bool intradia;
  // Historia previa al registro (depósitos reales y cuadre con el bróker): índice de rentabilidad por día,
  // puntos conocidos antes del primer día (fecha, índice, ganancia acumulada) y depósitos acumulados.
  final List<double>? indice;
  final List<(DateTime, double, double)> previos;
  final List<(DateTime, double)> depositos;
  final DateTime? cuadre;
  HistoriaCartera(this.t, this.valor, this.invertido, {List<double>? flujos, this.intradia = false, this.indice, this.previos = const [], this.depositos = const [], this.cuadre})
      : flujos = flujos ?? List<double>.filled(t.length, 0);

  bool get conPrevia => indice != null && previos.isNotEmpty;

  /// Recorte desde el índice i0.
  HistoriaCartera desde(int i0) => HistoriaCartera(t.sublist(i0), valor.sublist(i0), invertido.sublist(i0), flujos: flujos.sublist(i0), intradia: intradia);

  double _dep(DateTime d) { var x = 0.0; for (final e in depositos) { if (!e.$1.isAfter(d)) x += e.$2; } return x; }

  /// Período que parte en [desde] (base = último cierre ANTES de esa fecha, como el bróker).
  /// Devuelve ganancia, rentabilidad ponderada por tiempo, el tramo a graficar, si se estimó y si usa la historia previa.
  (double, double?, HistoriaCartera, bool, bool) periodo(DateTime desde) {
    final i0 = t.lastIndexWhere((d) => d.isBefore(desde));
    if (i0 >= 0 || !conPrevia) {
      final h = desde_(i0 < 0 ? 0 : math.min(i0, t.length - 2));
      final (g, r) = h.rendimiento();
      return (g, r, h, false, false);
    }
    // Antes del registro: ganancia = (valor − depósitos) al final menos al inicio; rentabilidad = cociente de índices.
    final b = desde.subtract(const Duration(days: 1));
    final pts = [...previos, (t.first, indice!.first, valor.first - _dep(t.first))];
    double ib, gb; var aprox = false;
    if (!b.isAfter(pts.first.$1)) { ib = pts.first.$2; gb = pts.first.$3; }
    else {
      var k = 0;
      while (k + 1 < pts.length && pts[k + 1].$1.isBefore(b)) { k++; }
      final p0 = pts[k], p1 = pts[math.min(k + 1, pts.length - 1)];
      final cerca = (DateTime x) => (x.difference(b).inDays).abs() <= 3;
      if (cerca(p0.$1)) { ib = p0.$2; gb = p0.$3; }
      else if (cerca(p1.$1)) { ib = p1.$2; gb = p1.$3; }
      else {
        final w = p1.$1 == p0.$1 ? 0.0 : b.difference(p0.$1).inHours / p1.$1.difference(p0.$1).inHours;
        ib = p0.$2 * math.pow(p1.$2 / p0.$2, w); gb = p0.$3 + (p1.$3 - p0.$3) * w; aprox = true;
      }
    }
    final gf = valor.last - _dep(t.last);
    return (gf - gb, indice!.last / ib - 1, this, aprox, true);
  }

  HistoriaCartera desde_(int i0) => i0 <= 0 ? this : desde(i0);

  /// Ganancia del período (sin contar el dinero nuevo) y rentabilidad ponderada por tiempo (como los brókers).
  (double, double?) rendimiento() {
    if (valor.length < 2) return (0, null);
    var g = valor.last - valor.first;
    var r = 1.0;
    for (var k = 1; k < valor.length; k++) {
      g -= flujos[k];
      // El dinero nuevo entra al inicio del día (así calcula el bróker).
      if (valor[k - 1] + flujos[k] > 0) r *= valor[k] / (valor[k - 1] + flujos[k]);
    }
    return (g, r - 1);
  }

  /// Cartera de hoy hora a hora (velas de 5 minutos) con la base del cierre anterior.
  static Future<HistoriaCartera?> hoy(VhModelo m) async {
    if (m.pos.isEmpty) return null;
    final ss = <Pos, Serie>{};
    await Future.wait(m.pos.map((p) async { final s = await Mercado.serie(p.tk, rango: '1d', intervalo: '5m'); if (s != null && s.c.isNotEmpty) ss[p] = s; }));
    if (ss.isEmpty) return null;
    final base = ss.values.reduce((a, b) => a.t.length >= b.t.length ? a : b);
    final caja = m.efectivo;
    var previo = caja;
    for (final e in ss.entries) { previo += e.key.acc * (e.value.previo ?? e.value.c.first); }
    final valor = <double>[];
    final idx = {for (final p in ss.keys) p: 0};
    for (final d in base.t) {
      var v = caja;
      for (final e in ss.entries) {
        var k = idx[e.key]!;
        while (k + 1 < e.value.t.length && !e.value.t[k + 1].isAfter(d)) { k++; }
        idx[e.key] = k;
        v += e.key.acc * e.value.c[k];
      }
      valor.add(v);
    }
    // Primer punto: el cierre anterior (para que el día parta de ahí).
    return HistoriaCartera([base.t.first.subtract(const Duration(minutes: 5)), ...base.t], [previo, ...valor], List<double>.filled(valor.length + 1, previo), intradia: true);
  }

  static HistoriaCartera? _ultima;
  static DateTime? _cuando;
  static String _firma = '';

  static Future<HistoriaCartera?> calcular(VhModelo m) async {
    final firma = '${m.pos.map((p) => '${p.tk}${p.acc}').join()}${m.lista('historial').length}';
    if (_ultima != null && firma == _firma && DateTime.now().difference(_cuando!).inMinutes < 15) return _ultima;
    // Operaciones (compras y ventas) en orden.
    final ops = <(DateTime, String, double, double)>[];
    for (final o in m.lista('historial')) {
      if (o['t'] != 'COMPRA' && o['t'] != 'VENTA') continue;
      final f = dmy('${o['f']}'), n = toD(o['n']), p = toD(o['p']);
      if (f == null || n == null || p == null || o['tk'] == null) continue;
      ops.add((f, '${o['tk']}', o['t'] == 'COMPRA' ? n : -n, p));
    }
    // Mismo día: primero las ventas (su dinero financia las compras de ese día).
    ops.sort((a, b) { final k = a.$1.compareTo(b.$1); return k != 0 ? k : (a.$3 < 0 ? 0 : 1).compareTo(b.$3 < 0 ? 0 : 1); });
    if (m.pos.isEmpty && ops.isEmpty) return null;
    final hoy = DateTime.now();
    final inicio = ops.isEmpty ? hoy.subtract(const Duration(days: 365)) : ops.first.$1.subtract(const Duration(days: 3));
    final dias = hoy.difference(inicio).inDays;
    final rango = dias <= 360 ? '1y' : dias <= 720 ? '2y' : '5y';
    final tks = {...m.pos.map((p) => p.tk), ...ops.map((o) => o.$2)};
    final series = <String, Serie>{};
    await Future.wait(tks.map((t) async { final s = await Mercado.serie(t, rango: rango, intervalo: '1d'); if (s != null) series[t] = s; }));
    if (series.isEmpty) return null;
    // Línea de tiempo: días hábiles de la serie más larga desde el inicio.
    final base = series.values.reduce((a, b) => a.t.length >= b.t.length ? a : b);
    final fechas = base.t.where((d) => !d.isBefore(DateTime(inicio.year, inicio.month, inicio.day))).toList();
    if (fechas.length < 2) return null;
    // Cantidades al inicio: lo de hoy menos todo lo operado después.
    final q = {for (final p in m.pos) p.tk: p.acc};
    for (final o in ops) { q[o.$2] = (q[o.$2] ?? 0) - o.$3; }
    q.updateAll((k, v) => v < 0 ? 0 : v);
    // Historia previa (admin): depósitos reales del bróker, dividendos y cuadre de rentabilidad.
    final dd = m.d;
    final pv = dd?['previa'] is Map ? Map<String, dynamic>.from(dd!['previa'] as Map) : null;
    final deps = <(DateTime, double)>[];
    for (final e in (pv?['depositos'] as List?) ?? const []) {
      final f = DateTime.tryParse('${(e as List)[0]}'), v = toD(e[1]);
      if (f != null && v != null) deps.add((DateTime(f.year, f.month, f.day), v));
    }
    deps.sort((a, b) => a.$1.compareTo(b.$1));
    final usarDeps = deps.isNotEmpty;
    final divs = <(DateTime, double)>[];
    if (usarDeps) {
      for (final o in m.lista('historial')) {
        if (o['t'] != 'DIVIDENDO') continue;
        final f = dmy('${o['f']}'), v = toD(o['m']);
        if (f != null && v != null) divs.add((f, v));
      }
    }
    double entre(List<(DateTime, double)> l, DateTime? a, DateTime b) =>
        l.where((e) => (a == null || e.$1.isAfter(a)) && !e.$1.isAfter(b)).fold(0.0, (x, e) => x + e.$2);
    final t0 = fechas.first;
    // Caja del primer día: la de hoy hacia atrás (depósitos, dividendos y operaciones posteriores).
    var caja = 0.0, nuevo = 0.0;
    if (usarDeps) {
      caja = m.efectivo - entre(deps, t0, DateTime(2100)) - entre(divs, t0, DateTime(2100));
      for (final o in ops) { caja += o.$3 * o.$4; }
    }
    // Hacia adelante: lo vendido queda como caja hasta reinvertirse; el dinero nuevo no es ganancia.
    final valor = <double>[], nuevos = <double>[], flujosD = <double>[];
    final idx = {for (final t in series.keys) t: 0};
    var j = 0;
    DateTime? prev;
    for (final d in fechas) {
      if (usarDeps) {
        final fl = prev == null ? 0.0 : entre(deps, prev, d);
        caja += fl + (prev == null ? 0.0 : entre(divs, prev, d));
        flujosD.add(fl);
      }
      while (j < ops.length && !ops[j].$1.isAfter(d)) {
        final o = ops[j++];
        final monto = o.$3.abs() * o.$4;
        if (usarDeps) {
          caja -= o.$3 * o.$4;
        } else if (o.$3 > 0) {
          final deCaja = math.min(caja, monto);
          caja -= deCaja; nuevo += monto - deCaja;
        } else {
          caja += monto;
        }
        q[o.$2] = math.max(0, (q[o.$2] ?? 0) + o.$3);
      }
      var v = caja;
      for (final e in q.entries) {
        if (e.value <= 0) continue;
        final s = series[e.key];
        if (s == null) continue;
        var k = idx[e.key]!;
        while (k + 1 < s.t.length && !s.t[k + 1].isAfter(d)) { k++; }
        idx[e.key] = k;
        if (s.t[k].isAfter(d)) continue;
        v += e.value * s.c[k];
      }
      valor.add(v);
      nuevos.add(nuevo);
      prev = d;
    }
    final costoHoy = m.costo;
    if (m.valor > 0) valor[valor.length - 1] = m.valor + (usarDeps ? m.efectivo : caja);
    if (!usarDeps) {
      final flujos = [for (var k = 0; k < nuevos.length; k++) k == 0 ? 0.0 : nuevos[k] - nuevos[k - 1]];
      // Capital invertido: base inicial + dinero nuevo; la base se fija para que hoy la ganancia sea la misma de tu cartera.
      final base0 = math.max(0.0, costoHoy + caja - nuevo);
      final inv = <double>[for (final x in nuevos) base0 + x];
      if (m.valor > 0) inv[inv.length - 1] = costoHoy + caja;
      _ultima = HistoriaCartera(fechas, valor, inv, flujos: flujos);
    } else {
      // Capital invertido = depósitos acumulados. Índice ponderado por tiempo, calzado con el cuadre del bróker.
      final inv = [for (final d in fechas) entre(deps, null, d)];
      final ind = <double>[1.0];
      for (var k = 1; k < valor.length; k++) { ind.add(ind.last * (valor[k - 1] + flujosD[k] > 0 ? valor[k] / (valor[k - 1] + flujosD[k]) : 1)); }
      final cq = pv?['cuadre'] is Map ? Map<String, dynamic>.from(pv!['cuadre'] as Map) : null;
      final previos = <(DateTime, double, double)>[(deps.first.$1.subtract(const Duration(days: 1)), 1.0, 0.0)];
      DateTime? fc = cq == null ? null : DateTime.tryParse('${cq['fecha']}');
      List<double>? indice;
      if (fc != null) {
        final ia = fechas.lastIndexWhere((d) => !DateTime(d.year, d.month, d.day).isAfter(fc));
        final ini = toD((cq!['inicio'] as List?)?[1]);
        if (ia >= 0 && ini != null) {
          final esc = (1 + ini / 100) / ind[ia];
          indice = [for (final x in ind) x * esc];
          // Valor del modelo ese día (mismos precios que el resto del cálculo), para que el cuadre calce al centavo.
          final va = valor[ia];
          final ii = indice[ia];
          // Puntos del bróker antes del registro: inicio del año y hace un año (base = cierre anterior).
          for (final (clave, base) in [
            ('ytd', DateTime(fc.year, 1, 1).subtract(const Duration(days: 1))),
            ('a1', DateTime(fc.year - 1, fc.month, fc.day).subtract(const Duration(days: 1))),
          ]) {
            final l = cq[clave] as List?;
            final gp = toD(l?[0]), rp = toD(l?[1]);
            if (gp == null || rp == null || !base.isBefore(t0)) continue;
            final vb = va - entre(deps, base, fc) - gp;
            previos.add((base, ii / (1 + rp / 100), vb - entre(deps, null, base)));
          }
          previos.sort((a, b) => a.$1.compareTo(b.$1));
        }
      }
      _ultima = HistoriaCartera(fechas, valor, inv, flujos: flujosD, indice: indice, previos: indice == null ? const [] : previos, depositos: deps, cuadre: fc);
    }
    _cuando = DateTime.now();
    _firma = firma;
    return _ultima;
  }
}

/// Gráfico de la cartera: valor (área) y capital neto invertido (línea), con cursor.
class GraficoCartera extends StatefulWidget {
  final HistoriaCartera h;
  final String Function(double) fmt;
  final double alto;
  const GraficoCartera(this.h, {super.key, required this.fmt, this.alto = 230});
  @override
  State<GraficoCartera> createState() => _GraficoCarteraState();
}

class _GraficoCarteraState extends State<GraficoCartera> {
  int? _i;
  final _z = ZoomGrafico();
  // Tramo visible según el zoom.
  HistoriaCartera _vista() {
    final h = widget.h;
    if (!_z.activo) return h;
    return HistoriaCartera(h.t.sublist(_z.a, _z.b), h.valor.sublist(_z.a, _z.b), h.invertido.sublist(_z.a, _z.b), flujos: h.flujos.sublist(_z.a, _z.b), intradia: h.intradia);
  }
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (c, k) {
        _z.ajustar(widget.h.t.length);
        final v = _vista();
        void mover(Offset p) {
          if (_z.pellizcando) return;
          final n = v.t.length;
          final i = ((p.dx - 8) / (k.maxWidth - 64) * (n - 1)).round().clamp(0, n - 1);
          if (i != _i) setState(() => _i = i);
        }
        bool z(PointerEvent e) => _z.puntero(e, k.maxWidth, 8, 56);
        return Listener(
          onPointerDown: z, onPointerUp: z, onPointerCancel: z,
          onPointerMove: (e) { if (z(e)) setState(() => _i = null); },
          onPointerSignal: (e) { if (e is PointerScrollEvent && z(e)) setState(() => _i = null); },
          child: Stack(children: [
            GestureDetector(
              onTapDown: (d) => mover(d.localPosition),
              onHorizontalDragUpdate: (d) => mover(d.localPosition),
              onDoubleTap: () => setState(() { _i = null; _z.reiniciar(); }),
              child: MouseRegion(
                onHover: (e) => mover(e.localPosition),
                onExit: (_) => setState(() => _i = null),
                child: CustomPaint(size: Size(k.maxWidth, widget.alto), painter: _PintaCartera(v, _i, widget.fmt)),
              ),
            ),
            if (_z.activo) etiquetaZoom(_z),
          ]),
        );
      });
}

class _PintaCartera extends CustomPainter {
  final HistoriaCartera h;
  final int? i;
  final String Function(double) fmt;
  _PintaCartera(this.h, this.i, this.fmt);

  void _txt(Canvas cv, String s, Offset o, {Color c = AppColors.mut, double f = 11.5, bool neg = false}) {
    final tp = TextPainter(text: TextSpan(text: s, style: TextStyle(color: c, fontSize: f, fontWeight: neg ? FontWeight.w700 : FontWeight.w400)), textDirection: TextDirection.ltr)..layout();
    tp.paint(cv, o);
  }

  @override
  void paint(Canvas cv, Size sz) {
    final n = h.t.length;
    if (n < 2) return;
    const izq = 8.0, der = 56.0, arriba = 10.0, abajo = 22.0;
    final w = sz.width - izq - der, alto = sz.height - arriba - abajo;
    final todos = [...h.valor, ...h.invertido];
    var mn = todos.reduce(math.min), mx = todos.reduce(math.max);
    if (mx - mn < 1) { mx += 1; mn -= 1; }
    final pad = (mx - mn) * 0.08;
    mn = math.max(0, mn - pad); mx += pad;
    double x(int k) => izq + w * k / (n - 1);
    double y(double v) => arriba + alto * (1 - (v - mn) / (mx - mn));
    // Rejilla y eje.
    final rej = Paint()..color = AppColors.line.withOpacity(0.5)..strokeWidth = 0.6;
    for (var g = 0; g <= 3; g++) {
      final v = mn + (mx - mn) * g / 3;
      cv.drawLine(Offset(izq, y(v)), Offset(izq + w, y(v)), rej);
      _txt(cv, fmt(v), Offset(izq + w + 6, y(v) - 7));
    }
    // Área del valor.
    final gana = h.valor.last >= h.invertido.last;
    final col = gana ? AppColors.up : AppColors.down;
    // Curva suave (sin pasarse de los puntos reales).
    final pv = Path()..moveTo(x(0), y(h.valor[0]));
    for (var k = 1; k < n; k++) {
      final mx = (x(k - 1) + x(k)) / 2;
      pv.cubicTo(mx, y(h.valor[k - 1]), mx, y(h.valor[k]), x(k), y(h.valor[k]));
    }
    final area = Path.from(pv)..lineTo(x(n - 1), arriba + alto)..lineTo(x(0), arriba + alto)..close();
    cv.drawPath(area, Paint()..shader = ui.Gradient.linear(Offset(0, arriba), Offset(0, arriba + alto), [col.withOpacity(0.32), col.withOpacity(0.0)]));
    cv.drawPath(pv, Paint()..color = col..strokeWidth = 2..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round);
    if (h.intradia) {
      // 1D: cierre anterior como línea punteada.
      final yb = y(h.invertido.first);
      for (var xx = izq; xx < izq + w; xx += 8) { cv.drawLine(Offset(xx, yb), Offset(math.min(xx + 4, izq + w), yb), Paint()..color = const Color(0xFFBCCADB)..strokeWidth = 1); }
    } else {
      // Capital invertido (escalones suaves).
      final pi = Path()..moveTo(x(0), y(h.invertido[0]));
      for (var k = 1; k < n; k++) {
        if (h.invertido[k] == h.invertido[k - 1]) { pi.lineTo(x(k), y(h.invertido[k])); continue; }
        final mx = (x(k - 1) + x(k)) / 2;
        pi.cubicTo(mx, y(h.invertido[k - 1]), mx, y(h.invertido[k]), x(k), y(h.invertido[k]));
      }
      cv.drawPath(pi, Paint()..color = const Color(0xFFBCCADB)..strokeWidth = 1.4..style = PaintingStyle.stroke);
    }
    // Fechas.
    for (final k in [0, n ~/ 3, 2 * n ~/ 3, n - 1]) {
      _txt(cv, h.intradia ? '${h.t[k].hour.toString().padLeft(2, '0')}:${h.t[k].minute.toString().padLeft(2, '0')}' : fechaCorta(h.t[k], largo: n > 300),
          Offset(math.min(x(k), izq + w - 40), arriba + alto + 6));
    }
    // Cursor.
    if (i != null && i! < n) {
      final k = i!;
      cv.drawLine(Offset(x(k), arriba), Offset(x(k), arriba + alto), Paint()..color = AppColors.mut.withOpacity(0.6)..strokeWidth = 0.8);
      cv.drawCircle(Offset(x(k), y(h.valor[k])), 4, Paint()..color = col);
      cv.drawCircle(Offset(x(k), y(h.invertido[k])), 3.5, Paint()..color = const Color(0xFFBCCADB));
      final g = h.valor[k] - h.invertido[k];
      final lineas = [
        h.intradia ? 'Hoy ${h.t[k].hour.toString().padLeft(2, '0')}:${h.t[k].minute.toString().padLeft(2, '0')}' : '${h.t[k].day.toString().padLeft(2, '0')}-${h.t[k].month.toString().padLeft(2, '0')}-${h.t[k].year}',
        'Valor ${fmt(h.valor[k])}', h.intradia ? 'Cierre anterior ${fmt(h.invertido[k])}' : 'Invertido ${fmt(h.invertido[k])}',
        '${h.intradia ? 'Hoy' : 'Ganancia'} ${fmt(g)} (${pct(h.invertido[k] == 0 ? null : g / h.invertido[k])})'];
      const anchoT = 186.0;
      final bx = x(k) + 10 + anchoT > izq + w ? x(k) - 10 - anchoT : x(k) + 10;
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(bx, arriba + 4, anchoT, 76), const Radius.circular(8));
      cv.drawRRect(r, Paint()..color = const Color(0xF0151B26));
      cv.drawRRect(r, Paint()..color = AppColors.line..style = PaintingStyle.stroke);
      for (var j = 0; j < lineas.length; j++) {
        _txt(cv, lineas[j], Offset(bx + 9, arriba + 9 + j * 16.5), c: j == 3 ? colorDe(g) : (j == 0 ? AppColors.mut : AppColors.txt), f: 12.5, neg: j > 0);
      }
    }
  }

  @override
  bool shouldRepaint(_PintaCartera o) => o.i != i || o.h != h;
}

// ═════════════════════════ MAPA DE POSICIONES ═════════════════════════
/// Mapa de calor: el tamaño es el peso en la cartera y el color, cómo le va hoy.
class MapaPosiciones extends StatelessWidget {
  final List<Pos> pos;
  final double alto;
  final void Function(String)? alTocar, alMantener;
  const MapaPosiciones(this.pos, {super.key, this.alto = 230, this.alTocar, this.alMantener});

  // Algoritmo «squarified»: rectángulos lo más cuadrados posible.
  static List<Rect> _rects(List<double> pesos, Rect r) {
    final out = List<Rect>.filled(pesos.length, Rect.zero);
    final tot = pesos.fold<double>(0, (a, b) => a + b);
    if (tot <= 0) return out;
    final area = pesos.map((p) => p / tot * r.width * r.height).toList();
    var resto = r;
    var i = 0;
    while (i < area.length) {
      final lado = math.min(resto.width, resto.height);
      var fila = <int>[i];
      double peor(List<int> f) {
        final s = f.fold<double>(0, (a, k) => a + area[k]);
        final mx = f.map((k) => area[k]).reduce(math.max), mn = f.map((k) => area[k]).reduce(math.min);
        return math.max(lado * lado * mx / (s * s), (s * s) / (lado * lado * mn));
      }
      var j = i + 1;
      while (j < area.length && peor([...fila, j]) <= peor(fila)) { fila = [...fila, j]; j++; }
      final s = fila.fold<double>(0, (a, k) => a + area[k]);
      if (resto.width >= resto.height) {
        final ancho = s / resto.height;
        var yy = resto.top;
        for (final k in fila) { final hh = area[k] / ancho; out[k] = Rect.fromLTWH(resto.left, yy, ancho, hh); yy += hh; }
        resto = Rect.fromLTRB(resto.left + ancho, resto.top, resto.right, resto.bottom);
      } else {
        final altoF = s / resto.width;
        var xx = resto.left;
        for (final k in fila) { final ww = area[k] / altoF; out[k] = Rect.fromLTWH(xx, resto.top, ww, altoF); xx += ww; }
        resto = Rect.fromLTRB(resto.left, resto.top + altoF, resto.right, resto.bottom);
      }
      i = j;
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final ps = [...pos]..sort((a, b) => b.valor.compareTo(a.valor));
    final tot = ps.fold<double>(0, (a, p) => a + p.valor);
    return LayoutBuilder(builder: (c, k) {
      final rs = _rects(ps.map((p) => p.valor).toList(), Rect.fromLTWH(0, 0, k.maxWidth, alto));
      return SizedBox(height: alto, child: Stack(children: [
        for (var i = 0; i < ps.length; i++)
          Positioned.fromRect(rect: rs[i].deflate(2), child: GestureDetector(
            onTap: alTocar == null ? null : () => alTocar!(ps[i].tk),
            onLongPress: alMantener == null ? null : () => alMantener!(ps[i].tk),
            child: Container(
              padding: EdgeInsets.all(rs[i].height < 46 ? 2 : 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: Color.lerp(const Color(0xFF1A2230), (ps[i].ch ?? 0) >= 0 ? const Color(0xFF1F7A3A) : const Color(0xFF8B2A2A),
                    ((ps[i].ch ?? 0).abs() / 0.04).clamp(0.15, 1.0))!,
              ),
              child: rs[i].width < 60 || rs[i].height < 46
                  ? (rs[i].height < 22 || rs[i].width < 30
                      ? Tooltip(message: '${ps[i].tk} ${pct(ps[i].ch, 2)} hoy', child: const SizedBox.expand())
                      : FittedBox(fit: BoxFit.scaleDown, child: Text('${ps[i].tk} ${pct(ps[i].ch, 1)}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800))))
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        if (rs[i].width > 110) ...[LogoActivo(ps[i].tk, tam: 22), const SizedBox(width: 6)],
                        Flexible(child: Text(ps[i].tk, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
                      ]),
                      const Spacer(),
                      Text('${pct(ps[i].ch, 2)} hoy', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                      Text('${nf(tot == 0 ? 0 : ps[i].valor / tot * 100, 1)}% de la cartera', style: const TextStyle(fontSize: 13, color: Color(0xFFCAD5E2))),
                    ]),
            ),
          )),
      ]));
    });
  }
}

// ═════════════════════════ TOP 10 DE EE.UU. ═════════════════════════
class Movers {
  static Map<String, dynamic>? _sb;
  static (DateTime, Map<String, List<Map<String, dynamic>>>)? _hoy;

  /// Hoy en vivo (Yahoo: mayores alzas y bajas del día, empresas de más de US$2.000 M).
  static Future<Map<String, List<Map<String, dynamic>>>> hoy() async {
    if (_hoy != null && DateTime.now().difference(_hoy!.$1).inSeconds < 50) return _hoy!.$2;
    Future<List<Map<String, dynamic>>> uno(String id) async {
      try {
        final j = await Mercado.json('https://query1.finance.yahoo.com/v1/finance/screener/predefined/saved?scrIds=$id&count=10');
        final q = (j['finance']['result'][0]['quotes'] as List?) ?? [];
        return [
          for (final x in q)
            {'tk': x['symbol'], 'e': x['shortName'] ?? x['longName'] ?? x['symbol'], 'px': toD(x['regularMarketPrice']),
              'ch': (toD(x['regularMarketChangePercent']) ?? 0) / 100, 'cap': toD(x['marketCap'])}
        ];
      } catch (_) {
        return [];
      }
    }
    final r = await Future.wait([uno('day_gainers'), uno('day_losers')]);
    final out = {'suben': r[0], 'bajan': r[1]};
    if (r[0].isNotEmpty) _hoy = (DateTime.now(), out);
    return out;
  }

  /// 1 semana y 1 mes (calculado cada día hábil en GitHub sobre el S&P 500 y el Nasdaq-100).
  static Future<Map<String, dynamic>?> periodos() async {
    if (_sb != null) return _sb;
    try {
      final r = await Supabase.instance.client.from('vh_movers').select('data').eq('id', 1).maybeSingle();
      _sb = r == null ? null : Map<String, dynamic>.from(r['data'] as Map);
    } catch (_) {}
    return _sb;
  }
}

/// Bloque «Top 10 subidas y bajadas».
class TopMovers extends StatefulWidget {
  final void Function(String) abrir;
  const TopMovers({super.key, required this.abrir});
  @override
  State<TopMovers> createState() => _TopMoversState();
}

class _TopMoversState extends State<TopMovers> {
  String _per = 'Hoy';
  bool _suben = true;
  Map<String, List<Map<String, dynamic>>>? _hoy;
  Map<String, dynamic>? _otros;
  Timer? _reloj;
  @override
  void initState() {
    super.initState();
    _hoyAhora();
    Movers.periodos().then((v) { if (mounted) setState(() => _otros = v); });
    // Las subidas y bajadas de hoy se renuevan cada minuto.
    _reloj = Timer.periodic(const Duration(minutes: 1), (_) => _hoyAhora());
  }
  void _hoyAhora() => Movers.hoy().then((v) { if (mounted) setState(() => _hoy = v); });
  @override
  void dispose() { _reloj?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    List<Map<String, dynamic>> lista;
    String nota;
    if (_per == 'Hoy') {
      lista = (_hoy?[_suben ? 'suben' : 'bajan']) ?? [];
      if (lista.isEmpty && _otros?['1D'] != null) {
        lista = [for (final x in (_otros!['1D'][_suben ? 'suben' : 'bajan'] as List)) Map<String, dynamic>.from(x as Map)];
        nota = 'Última sesión · S&P 500 y Nasdaq-100 · ${_otros?['fecha'] ?? ''}';
      } else {
        nota = 'En vivo · Yahoo Finance · empresas de EE.UU. sobre US\$2.000 M';
      }
    } else {
      final k = _per == '1 semana' ? '1S' : '1M';
      lista = [for (final x in ((_otros?[k]?[_suben ? 'suben' : 'bajan'] as List?) ?? [])) Map<String, dynamic>.from(x as Map)];
      nota = 'S&P 500 y Nasdaq-100 (${_otros?['universo'] ?? '—'} acciones) · al ${_otros?['fecha'] ?? '—'}';
    }
    Colores.asignar(lista.map((x) => '${x['tk']}'));
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: SegmentedButton<bool>(
          segments: const [ButtonSegment(value: true, label: Text('Suben'), icon: Icon(Icons.trending_up, size: 16)),
            ButtonSegment(value: false, label: Text('Bajan'), icon: Icon(Icons.trending_down, size: 16))],
          selected: {_suben}, showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _suben = s.first),
        )),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 6, children: [
        for (final p in ['Hoy', '1 semana', '1 mes']) ChoiceChip(label: Text(p), selected: _per == p, onSelected: (_) => setState(() => _per = p)),
      ]),
      const SizedBox(height: 6),
      if (lista.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Nota('Cargando… (1 semana y 1 mes se calculan cada día hábil)')),
      for (var i = 0; i < lista.length; i++)
        InkWell(
          onTap: () => widget.abrir('${lista[i]['tk']}'),
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Row(children: [
            SizedBox(width: 22, child: Text('${i + 1}', style: const TextStyle(color: AppColors.mut, fontSize: 13))),
            LogoActivo('${lista[i]['tk']}', tam: 30),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${lista[i]['tk']}', style: const TextStyle(fontWeight: FontWeight.w800)),
              Text('${lista[i]['e']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.mut, fontSize: 13)),
            ])),
            Text(usd(toD(lista[i]['px'])), style: const TextStyle(fontSize: 13)),
            const SizedBox(width: 10),
            ChipCambio(toD(lista[i]['ch'])),
          ])),
        ),
      Nota(nota),
    ]));
  }
}

/// Píldora de variación (verde o roja), como en los brókers.
class ChipCambio extends StatelessWidget {
  final double? ch;
  final int d;
  const ChipCambio(this.ch, {super.key, this.d = 2});
  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 70),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: (ch ?? 0) >= 0 ? const Color(0xFF12301D) : const Color(0xFF3A1616), borderRadius: BorderRadius.circular(8)),
        child: Text(pct(ch, d), textAlign: TextAlign.center, style: TextStyle(color: colorDe(ch), fontWeight: FontWeight.w700, fontSize: 12.5)),
      );
}

// ═════════════════════════ ANALISTAS Y PRECIO OBJETIVO ═════════════════════════
/// Medidor de la recomendación de analistas (de Fuerte venta a Fuerte compra).
class MedidorAnalistas extends StatelessWidget {
  final Map<String, dynamic> a;
  const MedidorAnalistas(this.a, {super.key});
  @override
  Widget build(BuildContext context) {
    final fc = toD(a['fuerte_compra']) ?? 0, c = toD(a['compra']) ?? 0, m = toD(a['mantener']) ?? 0, v = toD(a['venta']) ?? 0, fv = toD(a['fuerte_venta']) ?? 0;
    final n = fc + c + m + v + fv;
    // 1 = fuerte compra … 5 = fuerte venta.
    final score = n == 0 ? 3.0 : (fc * 1 + c * 2 + m * 3 + v * 4 + fv * 5) / n;
    final txt = score <= 1.5 ? 'Fuerte compra' : score <= 2.5 ? 'Compra' : score <= 3.5 ? 'Mantener' : score <= 4.5 ? 'Venta' : 'Fuerte venta';
    Widget barra(String t, double x, Color col) => Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Row(children: [
          SizedBox(width: 96, child: Text(t, style: const TextStyle(fontSize: 13, color: AppColors.mut))),
          Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: n == 0 ? 0 : x / n, minHeight: 7, backgroundColor: AppColors.head, color: col))),
          SizedBox(width: 28, child: Text(nf(x, 0), textAlign: TextAlign.right, style: const TextStyle(fontSize: 13))),
        ]));
    return Wrap(spacing: 20, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
      SizedBox(width: 170, height: 104, child: CustomPaint(painter: _PintaMedidor((5 - score) / 4), child: Align(alignment: Alignment.bottomCenter,
          child: Text(txt, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))))),
      SizedBox(width: 260, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        barra('Fuerte compra', fc, AppColors.up), barra('Compra', c, const Color(0xFF56D364)), barra('Mantener', m, AppColors.mut),
        barra('Venta', v, const Color(0xFFFF7B72)), barra('Fuerte venta', fv, AppColors.down),
        Padding(padding: const EdgeInsets.only(top: 4), child: Nota('${nf(n, 0)} analistas · ${a['periodo'] ?? ''} · Finnhub')),
      ])),
    ]);
  }
}

class _PintaMedidor extends CustomPainter {
  final double f;
  _PintaMedidor(this.f);
  @override
  void paint(Canvas cv, Size s) {
    final c = Offset(s.width / 2, s.height - 22), r = math.min(s.width / 2 - 8, s.height - 30);
    final cols = [AppColors.down, const Color(0xFFFF7B72), AppColors.mut, const Color(0xFF56D364), AppColors.up];
    for (var i = 0; i < 5; i++) {
      cv.drawArc(Rect.fromCircle(center: c, radius: r), math.pi + i * math.pi / 5 + 0.04, math.pi / 5 - 0.08, false,
          Paint()..color = cols[i]..strokeWidth = 7..style = PaintingStyle.stroke..strokeCap = StrokeCap.round);
    }
    final a = math.pi + f.clamp(0.0, 1.0) * math.pi;
    cv.drawLine(c, c + Offset(math.cos(a), math.sin(a)) * (r - 12), Paint()..color = AppColors.txt..strokeWidth = 3..strokeCap = StrokeCap.round);
    cv.drawCircle(c, 5, Paint()..color = AppColors.txt);
  }

  @override
  bool shouldRepaint(_PintaMedidor o) => o.f != f;
}

/// Precio de hoy frente al valor esperado del método y los precios de venta.
class PrecioObjetivoVH extends StatelessWidget {
  final double precio, ve;
  const PrecioObjetivoVH(this.precio, this.ve, {super.key});
  @override
  Widget build(BuildContext context) {
    final v1 = ve * 1.35, v2 = ve * 1.55;
    final mn = math.min(precio, ve) * 0.85, mx = math.max(precio, v2) * 1.05;
    double f(double x) => ((x - mn) / (mx - mn)).clamp(0.0, 1.0);
    final pot = ve / precio - 1;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(usd(ve), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(width: 8),
        Padding(padding: const EdgeInsets.only(bottom: 3), child: Text('${pct(pot)} de potencial', style: TextStyle(color: colorDe(pot), fontWeight: FontWeight.w700))),
      ]),
      const SizedBox(height: 14),
      LayoutBuilder(builder: (c, k) {
        final w = k.maxWidth;
        Widget marca(double x, String t, Color col, {bool arriba = false}) => Positioned(
            left: (f(x) * w - 40).clamp(0.0, w - 80), top: arriba ? 0 : 30, width: 80,
            child: Column(children: [
              if (!arriba) Container(width: 2, height: 8, color: col),
              Text(t, textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: col, fontWeight: FontWeight.w700)),
              if (arriba) Container(width: 2, height: 8, color: col),
            ]));
        return SizedBox(height: 62, child: Stack(children: [
          Positioned(left: 0, right: 0, top: 24, child: Container(height: 6, decoration: BoxDecoration(borderRadius: BorderRadius.circular(3),
              gradient: const LinearGradient(colors: [Color(0xFF1F7A3A), Color(0xFF3A4A5E), Color(0xFF8B2A2A)])))),
          marca(precio, 'Hoy ${usd(precio, 0)}', AppColors.txt, arriba: true),
          marca(ve, 'Valor esperado', AppColors.up),
          marca(v1, 'Venta 1', AppColors.warn),
          marca(v2, 'Venta 2', AppColors.down),
        ]));
      }),
      const Nota('Valor esperado del DCF del método V.H. Capital (escenarios 25/50/25). Venta 1 = ×1,35 (mitad) · Venta 2 = ×1,55 (resto). No son alertas.'),
    ]);
  }
}

/// Tarjetas de rendimiento por periodo (verde o roja).
class Rendimientos extends StatelessWidget {
  final Map<String, double?> r;
  const Rendimientos(this.r, {super.key});
  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in r.entries)
          Container(
            width: 96, padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(10),
                color: e.value == null ? AppColors.panel : ((e.value! >= 0 ? AppColors.up : AppColors.down).withOpacity(0.14)),
                border: Border.all(color: e.value == null ? AppColors.line : (e.value! >= 0 ? AppColors.up : AppColors.down).withOpacity(0.35))),
            child: Column(children: [
              Text(pct(e.value), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: colorDe(e.value))),
              Text(e.key, style: const TextStyle(fontSize: 12.5, color: AppColors.mut)),
            ]),
          ),
      ]);
}

/// Avatar de un usuario (foto o inicial).
class AvatarUsuario extends StatelessWidget {
  final String? url, nombre;
  final double tam;
  const AvatarUsuario({super.key, this.url, this.nombre, this.tam = 40});
  @override
  Widget build(BuildContext context) {
    final ini = (nombre ?? '?').trim().isEmpty ? '?' : (nombre ?? '?').trim()[0].toUpperCase();
    final fondo = Container(width: tam, height: tam, alignment: Alignment.center,
        decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFF2F81F7), Color(0xFF3FB950)])),
        child: Text(ini, style: TextStyle(fontSize: tam * 0.42, fontWeight: FontWeight.w800, color: Colors.white)));
    if (url == null || url!.isEmpty) return fondo;
    return ClipOval(child: Image.network(url!, width: tam, height: tam, fit: BoxFit.cover, errorBuilder: (c, e, s) => fondo));
  }
}

/// Botón del Motor V.H. (degradado azul → verde de la app).
class BotonIA extends StatelessWidget {
  final VoidCallback onTap;
  const BotonIA({super.key, required this.onTap});
  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(colors: [Color(0xFF2F81F7), Color(0xFF3FB950)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          boxShadow: [BoxShadow(color: const Color(0xFF2F81F7).withOpacity(0.35), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: Material(color: Colors.transparent, child: InkWell(
          borderRadius: BorderRadius.circular(18), onTap: onTap,
          child: const Padding(padding: EdgeInsets.symmetric(horizontal: 18, vertical: 14), child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.auto_awesome, color: Colors.white, size: 20),
            SizedBox(width: 8),
            Text('Motor V.H.', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: 0.2)),
          ])),
        )),
      );
}

// ═════════════════════════ CABECERA DE LA CARTERA ═════════════════════════
/// Valor de la cartera, ganancia y gráfico valor vs capital invertido (con rangos), al estilo de un bróker.
class CabeceraCartera extends StatefulWidget {
  final VhModelo m;
  const CabeceraCartera(this.m, {super.key});
  @override
  State<CabeceraCartera> createState() => _CabeceraCarteraState();
}

class _CabeceraCarteraState extends State<CabeceraCartera> {
  String _r = 'Inicio';
  Future<HistoriaCartera?>? _f, _f1d;
  String _firma = '';

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final firma = m.pos.map((p) => '${p.tk}${p.acc}').join();
    if (_f == null || firma != _firma) { _firma = firma; _f = HistoriaCartera.calcular(m); _f1d = null; }
    if (_r == '1D') _f1d ??= HistoriaCartera.hoy(m);
    final valor = m.valor, costo = m.costo;
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Text('Mi cartera', style: TextStyle(color: AppColors.mut, fontSize: 13)),
        const SizedBox(width: 10),
        const EstadoMercado(),
        const Spacer(),
        SegmentedButton<String>(
          style: SegmentedButton.styleFrom(visualDensity: VisualDensity.compact, textStyle: const TextStyle(fontSize: 12.5)),
          segments: const [ButtonSegment(value: 'USD', label: Text('USD')), ButtonSegment(value: 'CLP', label: Text('CLP'))],
          selected: {m.moneda}, showSelectedIcon: false, onSelectionChanged: (s) => m.guardarPerfil({'moneda': s.first}),
        ),
      ]),
      const SizedBox(height: 2),
      Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        // El valor «cuenta» hasta la cifra nueva cuando cambia (precios en vivo).
        Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: TweenAnimationBuilder<double>(
            tween: Tween(end: valor + m.efectivo), duration: const Duration(milliseconds: 700), curve: Curves.easeOutCubic,
            builder: (c, v, _) => Text(m.din(v, 2), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -0.5))))),
        IconButton(tooltip: m.ocultar ? 'Mostrar montos' : 'Ocultar montos', visualDensity: VisualDensity.compact, onPressed: m.alternarOcultar,
            icon: Icon(m.ocultar ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20, color: AppColors.mut)),
      ]),
      Text('Acciones ${m.din(valor)}${m.efectivo != 0 ? ' · caja ${m.din(m.efectivo, 2)}' : ''} · costo ${m.din(costo)}', style: const TextStyle(color: AppColors.mut, fontSize: 13)),
      const SizedBox(height: 10),
      FutureBuilder<HistoriaCartera?>(future: _r == '1D' ? _f1d : _f, builder: (c, s) {
        if (s.connectionState != ConnectionState.done) return const SizedBox(height: 280, child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
        final h = s.data;
        if (h == null) return SizedBox(height: 80, child: Center(child: Nota(_r == '1D' ? 'Sin datos de hoy (mercado cerrado o sin conexión).' : 'Aún no hay historia para graficar.')));
        // Rango como el bróker (1D, 1S, MTD, 1M, YTD, 1A, Inicio): base = último cierre antes del inicio del período.
        HistoriaCartera hh = h;
        var desdeInicio = false, aprox = false, previa = false;
        double g; double? r;
        if (_r == '1D') {
          (g, r) = h.rendimiento();
        } else {
          final fin = h.t.last;
          final desde = switch (_r) {
            '1S' => DateTime(fin.year, fin.month, fin.day - 7),
            'MTD' => DateTime(fin.year, fin.month, 1),
            '1M' => DateTime(fin.year, fin.month - 1, fin.day),
            'YTD' => DateTime(fin.year, 1, 1),
            '1A' => DateTime(fin.year - 1, fin.month, fin.day),
            _ => DateTime(1900),
          };
          (g, r, hh, aprox, previa) = h.periodo(desde);
          desdeInicio = !previa && !h.conPrevia && !h.t.first.isBefore(desde);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('${aprox ? '≈ ' : ''}${g >= 0 ? '+' : ''}${m.din(g, 2)}', style: TextStyle(color: colorDe(g), fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(width: 8),
            ChipCambio(r),
            const SizedBox(width: 8),
            Expanded(child: Text(_etiqueta(_r), style: const TextStyle(color: AppColors.mut, fontSize: 13))),
          ]),
          const SizedBox(height: 8),
          AnimatedSwitcher(duration: const Duration(milliseconds: 300), child: KeyedSubtree(key: ValueKey(_r),
              child: GraficoCartera(hh, alto: 250, fmt: (v) => m.ocultar ? '•••' : (m.moneda == 'CLP' ? 'CLP ${_corto(v * m.dolar)}' : 'US\$${_corto(v)}')))),
          const SizedBox(height: 8),
          Center(child: Wrap(spacing: 4, runSpacing: 4, alignment: WrapAlignment.center, children: [
            for (final x in ['1D', '1S', 'MTD', '1M', 'YTD', '1A', 'Inicio'])
              ChoiceChip(visualDensity: VisualDensity.compact, showCheckmark: false, label: Text(x, style: const TextStyle(fontSize: 13)), selected: _r == x,
                  onSelected: (_) => setState(() => _r = x)),
          ])),
          const SizedBox(height: 6),
          Wrap(spacing: 14, runSpacing: 4, children: [
            _ley(g >= 0 ? AppColors.up : AppColors.down, _r == '1D' ? 'Valor de hoy' : 'Valor (acciones + caja)'),
            _ley(const Color(0xFFBCCADB), _r == '1D' ? 'Cierre anterior' : 'Capital invertido'),
            const Text('Toca o arrastra para ver cada día · pellizca (o Ctrl + rueda) para acercar', style: TextStyle(fontSize: 12.5, color: AppColors.mut)),
          ]),
          if (previa) Padding(padding: const EdgeInsets.only(top: 4), child: Nota('Detalle diario desde el ${_dmy(h.t.first)}. Antes: tus depósitos reales y el cuadre del bróker del ${h.cuadre == null ? '' : _dmy(h.cuadre!)}${aprox ? ' (≈ estimado entre esos puntos)' : ''}. El gráfico muestra el tramo con detalle diario.')),
          if (desdeInicio) Padding(padding: EdgeInsets.only(top: 4), child: Nota('Tu registro de operaciones parte el ${h.t.first.day.toString().padLeft(2, '0')}-${h.t.first.month.toString().padLeft(2, '0')}-${h.t.first.year}: este período se calcula desde esa fecha hasta que cargue tu historial completo.')),
        ]);
      }),
    ]));
  }

  static String _dmy(DateTime d) => '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
  static String _etiqueta(String r) => const {
        '1D': 'hoy', '1S': 'última semana', 'MTD': 'en lo que va del mes', '1M': 'último mes', 'YTD': 'en lo que va del año', '1A': 'último año', 'Inicio': 'desde el inicio'}[r] ?? '';

  static String _corto(double v) => v.abs() >= 1e6 ? '${nf(v / 1e6, 1)} M' : v.abs() >= 1e4 ? '${nf(v / 1e3, 0)} k' : nf(v, 0);
  Widget _ley(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 14, height: 3, color: c), const SizedBox(width: 5), Text(t, style: const TextStyle(fontSize: 13, color: AppColors.mut))]);
}

// ═════════════════════════ MIS ACCIONES (tabla ordenable, filas que se abren) ═════════════════════════
class TablaMisAcciones extends StatefulWidget {
  final VhModelo m;
  final void Function(String) abrir;
  final void Function(String, double)? comprar, vender;
  final void Function(String)? menu;
  const TablaMisAcciones(this.m, {super.key, required this.abrir, this.comprar, this.vender, this.menu});
  @override
  State<TablaMisAcciones> createState() => _TablaMisAccionesState();
}

class _TablaMisAccionesState extends State<TablaMisAcciones> {
  // Columna de orden y sentido; filas abiertas.
  String _orden = 'dist';
  bool _desc = true;
  final Set<String> _abiertas = {};

  double _clave(Pos p) => switch (_orden) {
        'tk' => -p.tk.codeUnitAt(0).toDouble(),
        'precio' => p.px,
        'hoy' => p.ch ?? 0,
        'total' => p.pnlPct,
        'costo' => p.costoTotal,
        _ => p.valor,
      };

  void _ordenar(String k) => setState(() { if (_orden == k) { _desc = !_desc; } else { _orden = k; _desc = true; } });

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final tot = m.valor;
    final ps = [...m.pos]..sort((a, b) => _desc ? _clave(b).compareTo(_clave(a)) : _clave(a).compareTo(_clave(b)));
    return LayoutBuilder(builder: (c, k) {
      final ancho = k.maxWidth >= 760;
      Widget cab(String t, String clave, {int f = 2, TextAlign a = TextAlign.right}) => Expanded(flex: f, child: InkWell(
            onTap: () => _ordenar(clave),
            child: Row(mainAxisAlignment: a == TextAlign.left ? MainAxisAlignment.start : MainAxisAlignment.end, children: [
              if (_orden == clave) Icon(_desc ? Icons.arrow_downward : Icons.arrow_upward, size: 12, color: const Color(0xFF6FB3FF)),
              Text(t, style: TextStyle(fontSize: 12.5, color: _orden == clave ? const Color(0xFF6FB3FF) : AppColors.mut)),
            ]),
          ));
      return Column(children: [
        if (!ancho) SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
          const Text('Ordenar: ', style: TextStyle(fontSize: 13, color: AppColors.mut)),
          for (final o in [('dist', 'Peso'), ('hoy', 'Hoy'), ('total', 'Ganancia'), ('precio', 'Precio')])
            Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(visualDensity: VisualDensity.compact, showCheckmark: false,
                label: Row(mainAxisSize: MainAxisSize.min, children: [Text(o.$2, style: const TextStyle(fontSize: 13)),
                  if (_orden == o.$1) Icon(_desc ? Icons.arrow_downward : Icons.arrow_upward, size: 12)]),
                selected: _orden == o.$1, onSelected: (_) => _ordenar(o.$1))),
        ])),
        if (ancho) Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 6), child: Row(children: [
          cab('Activo', 'tk', f: 4, a: TextAlign.left), cab('Distribución', 'dist'), cab('Precio', 'precio'), cab('Valor', 'dist'),
          cab('Costo', 'costo'), cab('Hoy', 'hoy'), cab('Total', 'total'),
        ])),
        for (final p in ps) AnimatedSize(
          duration: const Duration(milliseconds: 220), curve: Curves.easeOut, alignment: Alignment.topCenter,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 2),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), color: _abiertas.contains(p.tk) ? const Color(0xFF151C29) : Colors.transparent),
            child: Column(children: [
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _abiertas.contains(p.tk) ? _abiertas.remove(p.tk) : _abiertas.add(p.tk)),
                onLongPress: widget.menu == null ? null : () => widget.menu!(p.tk),
                child: Padding(padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4), child: ancho ? _filaAncha(p, tot) : _filaAngosta(p, tot)),
              ),
              if (_abiertas.contains(p.tk)) _detalle(p),
            ]),
          ),
        ),
        const Padding(padding: EdgeInsets.only(top: 4), child: Nota('Toca una fila para ver su detalle; toca un encabezado para ordenar.')),
      ]);
    });
  }

  Widget _detalle(Pos p) {
    final fs = ((p.m['spark_f'] as List?) ?? []).map((x) => DateTime.tryParse('$x')).whereType<DateTime>().toList();
    Widget d(String t, String v, {Color? c}) => Padding(padding: const EdgeInsets.only(right: 18, bottom: 6), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t, style: const TextStyle(fontSize: 13, color: AppColors.mut)),
          Text(v, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c)),
        ]));
    final rsi = toD(p.m['rsi']);
    return Padding(padding: const EdgeInsets.fromLTRB(10, 0, 10, 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      GraficoPrecio(t: fs.length == p.spark.length ? fs : null, c: p.spark, ref: p.costo, alto: 140),
      const SizedBox(height: 8),
      Wrap(children: [
        d('RSI (14)', nf(rsi, 1), c: rsi == null ? null : rsi >= 70 ? AppColors.down : rsi <= 50 ? AppColors.up : AppColors.warn),
        d('Volumen', '${nf(toD(p.m['vrel']), 2)}×'),
        d('Valor esperado', usd(p.ve)),
        d('Descuento', pct(p.desc), c: colorDe(p.desc)),
        d('Venta 1 · 2', '${usd(p.venta1, 0)} · ${usd(p.venta2, 0)}'),
        d('Desde máx. 52 sem.', pct(toD(p.m['h52']) == null ? null : p.px / toD(p.m['h52'])! - 1)),
      ]),
      Wrap(spacing: 8, runSpacing: 6, children: [
        FilledButton.tonalIcon(onPressed: () => widget.abrir(p.tk), icon: const Icon(Icons.insights, size: 18), label: const Text('Análisis completo')),
        if (widget.comprar != null) OutlinedButton.icon(onPressed: () => widget.comprar!(p.tk, p.px), icon: const Icon(Icons.add, size: 18), label: const Text('Compra')),
        if (widget.vender != null) OutlinedButton.icon(onPressed: () => widget.vender!(p.tk, p.px), icon: const Icon(Icons.remove, size: 18), label: const Text('Venta')),
      ]),
    ]));
  }

  Widget _activo(Pos p) => Row(children: [
        LogoActivo(p.tk, tam: 34),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p.tk, style: TextStyle(fontWeight: FontWeight.w800, color: p.color)),
          Text(p.e, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.mut, fontSize: 12.5)),
        ])),
      ]);

  Widget _dist(Pos p, double tot) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: p.color.withOpacity(0.18), borderRadius: BorderRadius.circular(8)),
        child: Text('${nf(tot == 0 ? 0 : p.valor / tot * 100, 2)}%', style: TextStyle(color: p.color, fontWeight: FontWeight.w700, fontSize: 13)),
      );

  Widget _dos(String a, String b, {Color? ca, Color? cb}) => Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(a, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: ca)),
        Text(b, style: TextStyle(fontSize: 13, color: cb ?? AppColors.mut)),
      ]);

  Widget _filaAncha(Pos p, double tot) {
    final m = widget.m;
    final hoy = p.valor * (p.ch ?? 0) / (1 + (p.ch ?? 0));
    return Row(children: [
      Expanded(flex: 4, child: _activo(p)),
      Expanded(flex: 2, child: Align(alignment: Alignment.centerRight, child: _dist(p, tot))),
      Expanded(flex: 2, child: _dos(usd(p.px), pct(p.ch, 2), cb: colorDe(p.ch))),
      Expanded(flex: 2, child: _dos(m.din(p.valor, 2), '${nf(p.acc, p.acc % 1 == 0 ? 0 : 4)} acciones')),
      Expanded(flex: 2, child: _dos(m.din(p.costoTotal, 2), '${usd(p.costo)}/acción')),
      Expanded(flex: 2, child: _dos(pct(p.ch, 2), m.din(hoy, 2), ca: colorDe(p.ch), cb: colorDe(hoy))),
      Expanded(flex: 2, child: _dos(pct(p.pnlPct, 2), m.din(p.pnl, 2), ca: colorDe(p.pnl), cb: colorDe(p.pnl))),
    ]);
  }

  Widget _filaAngosta(Pos p, double tot) => Column(children: [
        Row(children: [
          Expanded(child: _activo(p)),
          _dos(widget.m.din(p.valor, 2), '${pct(p.pnlPct, 2)} total', cb: colorDe(p.pnl)),
          Icon(_abiertas.contains(p.tk) ? Icons.expand_less : Icons.expand_more, size: 18, color: AppColors.mut),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          const SizedBox(width: 44),
          Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: tot == 0 ? 0 : p.valor / tot, minHeight: 5, backgroundColor: AppColors.head, color: p.color))),
          const SizedBox(width: 8),
          Text('${nf(tot == 0 ? 0 : p.valor / tot * 100, 1)}%', style: const TextStyle(fontSize: 12.5, color: AppColors.mut)),
          const SizedBox(width: 10),
          Text('${usd(p.px)} · ', style: const TextStyle(fontSize: 12.5, color: AppColors.mut)),
          Text('${pct(p.ch, 2)} hoy', style: TextStyle(fontSize: 12.5, color: colorDe(p.ch), fontWeight: FontWeight.w700)),
        ]),
      ]);
}

/// Tu cartera en dos vistas: mapa de calor o tabla (botón para cambiar).
class VistaCartera extends StatefulWidget {
  final VhModelo m;
  final void Function(String) abrir;
  final void Function(String, double)? comprar, vender;
  // Mantener presionada una posición: menú de acciones rápidas.
  final void Function(String)? menu;
  const VistaCartera(this.m, {super.key, required this.abrir, this.comprar, this.vender, this.menu});
  @override
  State<VistaCartera> createState() => _VistaCarteraState();
}

class _VistaCarteraState extends State<VistaCartera> {
  late bool _mapa = widget.m.local('vh_vista') != 'tabla';
  @override
  Widget build(BuildContext context) => Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('Tu cartera', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
          SegmentedButton<bool>(
            style: SegmentedButton.styleFrom(visualDensity: VisualDensity.compact),
            segments: const [ButtonSegment(value: true, label: Text('Mapa'), icon: Icon(Icons.grid_view_rounded, size: 16)),
              ButtonSegment(value: false, label: Text('Tabla'), icon: Icon(Icons.table_rows_outlined, size: 16))],
            selected: {_mapa}, showSelectedIcon: false,
            onSelectionChanged: (x) { setState(() => _mapa = x.first); widget.m.guardarLocal('vh_vista', _mapa ? 'mapa' : 'tabla'); },
          ),
        ]),
        const SizedBox(height: 10),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SizeTransition(sizeFactor: a, axisAlignment: -1, child: c)),
          child: _mapa
              ? Column(key: const ValueKey('mapa'), crossAxisAlignment: CrossAxisAlignment.start, children: [
                  MapaPosiciones(widget.m.pos, alto: 260, alTocar: widget.abrir, alMantener: widget.menu),
                  const SizedBox(height: 6),
                  const Nota('Tamaño = peso en tu cartera · color = cómo le va hoy · toca un activo para ver su análisis · mantenlo presionado para más acciones.'),
                ])
              : TablaMisAcciones(widget.m, key: const ValueKey('tabla'), abrir: widget.abrir, comprar: widget.comprar, vender: widget.vender, menu: widget.menu),
        ),
      ]));
}

// ═════════════════════════ PRÓXIMOS EVENTOS ═════════════════════════
/// Resultados trimestrales (Finnhub) y dividendos (fecha estimada según su historial en Yahoo) de tus posiciones.
class EventosCartera extends StatefulWidget {
  final List<String> tks;
  const EventosCartera(this.tks, {super.key});
  @override
  State<EventosCartera> createState() => _EventosCarteraState();
}

class _EventosCarteraState extends State<EventosCartera> {
  late Future<List<(DateTime, String, String, String)>> _f = _cargar();

  Future<List<(DateTime, String, String, String)>> _cargar() async {
    final out = <(DateTime, String, String, String)>[];
    final hoy = DateTime.now();
    await Fund.cargar(widget.tks);
    await Future.wait(widget.tks.map((tk) async {
      // Resultados.
      final r = Fund.de(tk)?['resultados'] as Map?;
      final f = DateTime.tryParse('${r?['fecha']}');
      if (f != null && !f.isBefore(DateTime(hoy.year, hoy.month, hoy.day))) {
        final hora = r?['hora'] == 'bmo' ? 'antes de la apertura' : r?['hora'] == 'amc' ? 'después del cierre' : '';
        out.add((f, tk, 'Resultados ${r?['trimestre'] != null ? 'T${r!['trimestre']} ${r['anio']}' : ''}',
            [if (hora.isNotEmpty) hora, if (toD(r?['eps_est']) != null) 'BPA est. ${usd(toD(r?['eps_est']))}'].join(' · ')));
      }
      // Dividendos: próxima fecha ex estimada con el intervalo habitual.
      final s = await Mercado.serie(tk, rango: '5y', intervalo: '1wk', eventos: true);
      final d = s?.div ?? [];
      if (d.length >= 2) {
        final gaps = [for (var i = 1; i < d.length; i++) d[i].$1.difference(d[i - 1].$1).inDays]..sort();
        final gap = gaps[gaps.length ~/ 2];
        var prox = d.last.$1.add(Duration(days: gap));
        while (prox.isBefore(hoy)) { prox = prox.add(Duration(days: gap)); }
        if (prox.difference(hoy).inDays <= 120) out.add((prox, tk, 'Dividendo (fecha ex) [E]', 'último ${usd(d.last.$2, 3)} por acción · ${(365 / gap).round()} pagos al año'));
      }
    }));
    out.sort((a, b) => a.$1.compareTo(b.$1));
    return out;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (c, s) {
          if (!s.hasData) return const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator(minHeight: 2));
          final l = s.data!;
          if (l.isEmpty) return const Panel(child: Nota('Sin eventos en los próximos meses (las fechas de resultados llegan con Finnhub).'));
          const meses = ['ENE', 'FEB', 'MAR', 'ABR', 'MAY', 'JUN', 'JUL', 'AGO', 'SEP', 'OCT', 'NOV', 'DIC'];
          return Panel(child: Column(children: [
            for (final e in l.take(8)) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(children: [
              Container(width: 46, padding: const EdgeInsets.symmetric(vertical: 4), decoration: BoxDecoration(color: AppColors.head, borderRadius: BorderRadius.circular(8)),
                  child: Column(children: [
                    Text(meses[e.$1.month - 1], style: const TextStyle(fontSize: 10, color: AppColors.mut, fontWeight: FontWeight.w700)),
                    Text('${e.$1.day}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  ])),
              const SizedBox(width: 10),
              LogoActivo(e.$2, tam: 28),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${e.$2} · ${e.$3}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                if (e.$4.isNotEmpty) Text(e.$4, style: const TextStyle(fontSize: 12.5, color: AppColors.mut)),
              ])),
            ])),
            const Align(alignment: Alignment.centerRight, child: Nota('Resultados: Finnhub · Dividendos: historial de Yahoo Finance ([E] = fecha estimada)')),
          ]));
        },
      );
}


// ═════════════════════════ ESTADO DEL MERCADO ═════════════════════════
/// ¿Bolsa de EE.UU. abierta? (lunes a viernes 9:30–16:00 hora de Nueva York; no considera feriados).
bool mercadoEEUUAbierto([DateTime? ahora]) {
  final u = (ahora ?? DateTime.now()).toUtc();
  // Horario de verano de EE.UU.: del segundo domingo de marzo al primer domingo de noviembre.
  DateTime domingo(int mes, int n) { var d = DateTime.utc(u.year, mes, 1); while (d.weekday != DateTime.sunday) { d = d.add(const Duration(days: 1)); } return d.add(Duration(days: 7 * (n - 1))); }
  final verano = u.isAfter(domingo(3, 2).add(const Duration(hours: 7))) && u.isBefore(domingo(11, 1).add(const Duration(hours: 6)));
  final ny = u.subtract(Duration(hours: verano ? 4 : 5));
  if (ny.weekday > 5) return false;
  final min = ny.hour * 60 + ny.minute;
  return min >= 570 && min < 960;
}

/// Punto «En vivo» que late cuando la bolsa está abierta.
class EstadoMercado extends StatefulWidget {
  const EstadoMercado({super.key});
  @override
  State<EstadoMercado> createState() => _EstadoMercadoState();
}

class _EstadoMercadoState extends State<EstadoMercado> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);
  @override
  void dispose() { _a.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final abierto = mercadoEEUUAbierto();
    return Tooltip(
      message: abierto ? 'Bolsa de EE.UU. abierta: precios en vivo (cada 30 s)' : 'Bolsa de EE.UU. cerrada: precios del último cierre',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), color: (abierto ? AppColors.up : AppColors.mut).withOpacity(0.12)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          abierto
              ? FadeTransition(opacity: Tween(begin: 0.25, end: 1.0).animate(_a), child: const Icon(Icons.circle, size: 9, color: AppColors.up))
              : const Icon(Icons.circle_outlined, size: 9, color: AppColors.mut),
          const SizedBox(width: 5),
          Text(abierto ? 'En vivo' : 'Mercado cerrado', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: abierto ? AppColors.up : AppColors.mut)),
        ]),
      ),
    );
  }
}
