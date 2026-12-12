// Modelo y servicio del módulo VH Capital.
// Lee el paquete de datos que sube «_build app vh.py» a Supabase (tabla vh_snapshot),
// lo guarda en el teléfono para verlo sin conexión y refresca precios en vivo de Yahoo.
// Codificación/decodificación JSON.
import 'dart:convert';
// ChangeNotifier para avisar a las pantallas cuando cambian los datos.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
// Cliente HTTP (precios en vivo).
import 'package:http/http.dart' as http;
// Almacenamiento local (caché, gatillos marcados, pausa de 48 h).
import 'package:shared_preferences/shared_preferences.dart';
// Cliente de Supabase ya inicializado.
import 'package:supabase_flutter/supabase_flutter.dart';
// Proxy de datos de la Terminal (respaldo para la web).
import '../services/api_client.dart';
// Utilidades de números.
import 'vh_util.dart';

/// Una posición de la cartera con sus cifras calculadas.
class Pos {
  // Datos crudos del paquete.
  final Map<String, dynamic> m;
  // Constructor desde el mapa JSON.
  Pos(this.m);
  // Ticker.
  String get tk => m['tk'] as String;
  // Empresa.
  String get e => (m['e'] ?? '') as String;
  // Acciones que tienes (de operaciones.csv).
  double get acc => toD(m['acc']) ?? 0;
  // Costo promedio.
  double get costo => toD(m['costo']) ?? 0;
  // Precio (lo actualiza el modo en vivo; si no, el del paquete).
  double get px => toD(m['px']) ?? 0;
  // Cambio del día.
  double? get ch => toD(m['ch']);
  // Valor de mercado.
  double get valor => acc * px;
  // Costo total.
  double get costoTotal => acc * costo;
  // Ganancia en US$.
  double get pnl => valor - costoTotal;
  // Ganancia en %.
  double get pnlPct => costo == 0 ? 0 : px / costo - 1;
  // Valor esperado del DCF del método.
  double? get ve => toD(m['ve']);
  // Descuento frente al valor esperado.
  double? get desc => ve == null ? null : 1 - px / ve!;
  // Precio de venta 1 (VE × 1,35) y 2 (VE × 1,55).
  double? get venta1 => ve == null ? null : ve! * 1.35;
  double? get venta2 => ve == null ? null : ve! * 1.55;
  // Color de marca del ticker.
  Color get color => hexColor(m['color'] as String?);
  // Serie de cierres para el mini gráfico.
  List<double> get spark =>
      ((m['spark'] as List?) ?? []).map((x) => toD(x) ?? 0).toList();
  // Acceso rápido a cualquier campo numérico.
  double? n(String k) => toD(m[k]);
  // Acceso rápido a cualquier campo de texto.
  String? s(String k) => m[k]?.toString();
}

/// Estado compartido del módulo (lo escuchan todas las pestañas).
class VhModelo extends ChangeNotifier {
  // Paquete de datos completo (null mientras carga).
  Map<String, dynamic>? d;
  // Fecha de subida a Supabase.
  DateTime? subido;
  // ¿Se mostró desde la copia guardada por falta de conexión?
  bool sinConexion = false;
  // ¿Está cargando?
  bool cargando = false;
  // Mensaje de error, si lo hay.
  String? error;
  // Posiciones calculadas.
  List<Pos> pos = [];
  // Hora de los precios en vivo (null = precios del paquete).
  DateTime? horaVivo;
  // Preferencias locales.
  SharedPreferences? _sp;

  // Clave de la caché local.
  static const _kCache = 'vh_cache_v1';

  // Valor total en acciones.
  double get valor => pos.fold(0, (a, p) => a + p.valor);
  // Costo total.
  double get costo => pos.fold(0, (a, p) => a + p.costoTotal);
  // Efectivo estimado [E].
  double get efectivo => toD(d?['efectivo']) ?? 0;

  // Lista de mapas de una clave del paquete.
  List<Map<String, dynamic>> lista(String k) => ((d?[k] as List?) ?? [])
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();
  // Mapa de una clave del paquete.
  Map<String, dynamic> mapa(String k) =>
      Map<String, dynamic>.from((d?[k] as Map?) ?? {});

  /// Carga el paquete: primero la copia local (instantáneo), luego Supabase.
  Future<void> cargar() async {
    // Marca carga.
    cargando = true;
    error = null;
    notifyListeners();
    // Abre las preferencias locales.
    _sp ??= await SharedPreferences.getInstance();
    // Si hay copia local y aún no hay datos, la muestra de inmediato.
    final cache = _sp!.getString(_kCache);
    if (d == null && cache != null) _aplicar(jsonDecode(cache), local: true);
    try {
      // Pide la fila única de vh_snapshot (RLS: solo la ve el admin).
      final fila = await Supabase.instance.client
          .from('vh_snapshot')
          .select('data, actualizado')
          .eq('id', 1)
          .maybeSingle();
      // Sin fila: aún no se subió nada.
      if (fila == null) {
        error = 'Todavía no hay datos subidos. Pide en el chat «actualiza la app».';
      } else {
        // Guarda la copia local con su fecha.
        final paquete = {'data': fila['data'], 'actualizado': fila['actualizado']};
        await _sp!.setString(_kCache, jsonEncode(paquete));
        // Aplica los datos nuevos.
        _aplicar(paquete, local: false);
      }
    } catch (e) {
      // Sin conexión: queda la copia local, si existe.
      sinConexion = d != null;
      error = d == null ? 'No se pudo leer Supabase: $e' : null;
    }
    // Termina la carga.
    cargando = false;
    notifyListeners();
  }

  // Aplica un paquete (de Supabase o de la caché).
  void _aplicar(dynamic paquete, {required bool local}) {
    // Datos del paquete.
    d = Map<String, dynamic>.from(paquete['data'] as Map);
    // Fecha de subida.
    subido = DateTime.tryParse('${paquete['actualizado']}')?.toLocal();
    // ¿Viene de la copia local?
    sinConexion = local;
    // Reconstruye las posiciones ordenadas por valor.
    pos = lista('posiciones').map((m) => Pos(m)).toList()
      ..sort((a, b) => b.valor.compareTo(a.valor));
    // Los precios en vivo se pierden al recargar el paquete.
    horaVivo = null;
  }

  /// Solo para la vista de prueba (sin Supabase): carga un paquete local.
  void cargarDemo(Map<String, dynamic> data) {
    // Aplica el paquete como si viniera de Supabase.
    _aplicar({'data': data, 'actualizado': DateTime.now().toIso8601String()}, local: false);
    // Avisa a las pestañas.
    notifyListeners();
  }

  // Símbolos de Yahoo de cada indicador de mercado (mismas claves que el paquete).
  static const _macro = {'S&P 500': '^GSPC', 'Nasdaq Composite': '^IXIC', 'VIX': '^VIX', 'DXY': 'DX-Y.NYB',
      'Bono EE.UU. 10 años': '^TNX', 'USD/CLP': 'CLP=X'};
  // Evita dos actualizaciones a la vez.
  bool _enCurso = false;
  // Cuenta de actualizaciones (las candidatas se refrescan 1 de cada 5).
  int _vuelta = 0;

  /// Actualiza en vivo (Yahoo): precio, cambio y técnico de tus posiciones, el mercado y, a veces, las candidatas.
  /// Mismo cálculo que el generador: RSI 14 de Wilder, medias 50/200, ATR 14, volumen frente a 50 días, OBV, 52 semanas.
  Future<void> enVivo({bool forzarCandidatas = false}) async {
    // Sin paquete o con otra actualización en curso, no hace nada.
    if (d == null || _enCurso) return;
    _enCurso = true;
    try {
      // Candidatas solo en la primera vuelta, cada 5 o cuando se pide.
      final conTop = forzarCandidatas || _vuelta % 5 == 0;
      _vuelta++;
      // Posiciones.
      final tareas = <Future<void>>[
        for (final p in pos) _tecnico(p.tk).then((t) { if (t != null) p.m.addAll(t); }),
      ];
      // Indicadores de mercado (se escriben en el paquete original).
      final macro = d!['macro'] as Map?;
      if (macro != null) {
        _macro.forEach((nombre, sym) => tareas.add(_tecnico(sym).then((t) {
              if (t != null) macro[nombre] = {'px': t['px'], 'ch': t['ch'], 'fecha': t['fecha'], 'parcial': t['parcial'],
                  'spark': (t['spark'] as List).length > 60 ? (t['spark'] as List).sublist((t['spark'] as List).length - 60) : t['spark']};
            })));
      }
      // Top 10 del ranking.
      if (conTop) {
        for (final t in ((d!['top10'] as List?) ?? [])) {
          final mt = t as Map;
          tareas.add(_tecnico('${mt['tk']}').then((x) {
            if (x == null) return;
            mt['px'] = x['px']; mt['rsi'] = x['rsi']; mt['vrel'] = x['vrel'];
            final sp = x['spark'] as List; mt['spark'] = sp.length > 60 ? sp.sublist(sp.length - 60) : sp;
          }));
        }
      }
      // Espera todas las consultas (en paralelo).
      await Future.wait(tareas);
      // Reordena por valor con los precios nuevos y marca la hora.
      pos.sort((a, b) => b.valor.compareTo(a.valor));
      horaVivo = DateTime.now();
      notifyListeners();
    } finally {
      _enCurso = false;
    }
  }

  // Dos dígitos para fechas.
  static String _dd(int n) => n.toString().padLeft(2, '0');

  // Descarga 1 año de velas diarias de Yahoo y calcula el técnico de un símbolo.
  Future<Map<String, dynamic>?> _tecnico(String sym) async {
    try {
      // Gráfico diario de 1 año.
      final url = 'https://query1.finance.yahoo.com/v8/finance/chart/${Uri.encodeComponent(sym)}?range=1y&interval=1d';
      dynamic j;
      if (kIsWeb) {
        // En la web el navegador bloquea Yahoo: usa el proxy de la Terminal.
        j = await ApiClient.passthrough(url);
      } else {
        // En Android y Windows se llama directo.
        final r = await http.get(Uri.parse(url), headers: {'User-Agent': 'Mozilla/5.0'}).timeout(const Duration(seconds: 15));
        if (r.statusCode != 200) return null;
        j = jsonDecode(r.body);
      }
      final res = j['chart']['result'][0];
      final q = res['indicators']['quote'][0];
      final ts = (res['timestamp'] as List?) ?? [];
      final meta = res['meta'];
      final off = toD(meta['gmtoffset'])?.toInt() ?? 0;
      // Velas completas (cierre, máximo, mínimo, volumen y fecha de la bolsa).
      final c = <double>[], h = <double>[], l = <double>[], v = <double>[], f = <String>[];
      String fecha(int seg) { final x = DateTime.fromMillisecondsSinceEpoch((seg + off) * 1000, isUtc: true); return '${x.year}-${_dd(x.month)}-${_dd(x.day)}'; }
      for (var i = 0; i < ts.length; i++) {
        final cc = toD(q['close'][i]), hh = toD(q['high'][i]), ll = toD(q['low'][i]);
        if (cc == null || hh == null || ll == null) continue;
        c.add(cc); h.add(hh); l.add(ll); v.add(toD(q['volume'][i]) ?? 0); f.add(fecha((ts[i] as num).toInt()));
      }
      // Precio de este momento: reemplaza o agrega la vela del día.
      final pxm = toD(meta['regularMarketPrice']), tm = toD(meta['regularMarketTime'])?.toInt();
      if (pxm != null && tm != null && c.isNotEmpty) {
        final fm = fecha(tm);
        if (fm.compareTo(f.last) > 0) {
          c.add(pxm); h.add(toD(meta['regularMarketDayHigh']) ?? pxm); l.add(toD(meta['regularMarketDayLow']) ?? pxm);
          v.add(toD(meta['regularMarketVolume']) ?? 0); f.add(fm);
        } else if (fm == f.last) {
          c[c.length - 1] = pxm;
        }
      }
      if (c.length < 2) return null;
      final n = c.length;
      // ¿Mercado abierto ahora? (vela del día incompleta).
      final per = meta['currentTradingPeriod']?['regular'];
      final ahora = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final parcial = per != null && (toD(per['start']) ?? 0) <= ahora && ahora < (toD(per['end']) ?? 0);
      // RSI 14 de Wilder.
      double? rsi;
      if (n > 15) {
        var ag = 0.0, ap = 0.0;
        for (var i = 1; i <= 14; i++) { final dlt = c[i] - c[i - 1]; if (dlt > 0) { ag += dlt; } else { ap -= dlt; } }
        ag /= 14; ap /= 14;
        for (var i = 15; i < n; i++) { final dlt = c[i] - c[i - 1]; ag = (ag * 13 + (dlt > 0 ? dlt : 0)) / 14; ap = (ap * 13 + (dlt < 0 ? -dlt : 0)) / 14; }
        rsi = ap == 0 ? 100 : 100 - 100 / (1 + ag / ap);
      }
      // Media simple de los últimos k cierres.
      double? sma(int k) => n >= k ? c.sublist(n - k).reduce((a, b) => a + b) / k : null;
      // Máximo y mínimo de 52 semanas.
      final i52 = n > 252 ? n - 252 : 0;
      final h52 = h.sublist(i52).reduce((a, b) => a > b ? a : b), l52 = l.sublist(i52).reduce((a, b) => a < b ? a : b);
      // ATR 14 (promedio simple del rango verdadero).
      double? atr;
      if (n > 15) {
        var s = 0.0;
        for (var i = n - 14; i < n; i++) { s += [h[i] - l[i], (h[i] - c[i - 1]).abs(), (l[i] - c[i - 1]).abs()].reduce((a, b) => a > b ? a : b); }
        atr = s / 14;
      }
      // Volumen de hoy frente al promedio de 50 días (sin la vela incompleta).
      final vp = parcial ? v.sublist(0, n - 1) : v;
      final base = vp.length > 50 ? vp.sublist(vp.length - 50) : vp;
      final prom = base.isEmpty ? 0 : base.reduce((a, b) => a + b) / base.length;
      // OBV y divergencia de 20 días frente al precio.
      final obv = <double>[0];
      for (var i = 1; i < n; i++) { obv.add(obv.last + (c[i] > c[i - 1] ? v[i] : c[i] < c[i - 1] ? -v[i] : 0)); }
      double pend(List<double> x) => x.length > 21 ? x.last - x[x.length - 21] : 0;
      String? div;
      if (pend(c) < 0 && pend(obv) > 0) div = 'alcista (OBV sube con precio que cae)';
      if (pend(c) > 0 && pend(obv) < 0) div = 'bajista (OBV cae con precio que sube)';
      return {
        'px': c.last, 'ch': c[n - 1] / c[n - 2] - 1, 'fecha': f.last, 'parcial': parcial, 'vparcial': parcial,
        'rsi': rsi, 'sma50': sma(50), 'sma200': sma(200), 'h52': h52, 'l52': l52, 'atr': atr,
        'vrel': prom == 0 ? null : v.last / prom, 'obv': div,
        'spark': c.length > 130 ? c.sublist(n - 130) : c,
      };
    } catch (_) {
      // Si falla un símbolo, se queda con el dato del paquete.
      return null;
    }
  }

  // ───────── Datos locales del teléfono ─────────

  // Lee un valor guardado.
  String? local(String k) => _sp?.getString(k);
  // Guarda (o borra con null) un valor y avisa a la UI.
  Future<void> guardarLocal(String k, String? v) async {
    _sp ??= await SharedPreferences.getInstance();
    if (v == null) {
      await _sp!.remove(k);
    } else {
      await _sp!.setString(k, v);
    }
    notifyListeners();
  }
}

/// ¿El usuario actual es el administrador (Victor)? Mira la columna `rol` de profiles.
Future<bool> esAdmin() async {
  try {
    // Usuario logueado.
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return false;
    // Lee solo el rol de su perfil.
    final p = await Supabase.instance.client
        .from('profiles')
        .select('rol')
        .eq('id', uid)
        .maybeSingle();
    // Admin solo si el rol es exactamente «admin».
    return p != null && p['rol'] == 'admin';
  } catch (_) {
    // Ante cualquier error, no muestra VH Capital.
    return false;
  }
}
