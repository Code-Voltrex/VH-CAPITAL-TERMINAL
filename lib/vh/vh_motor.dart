// Motor V.H.: la IA propia de V.H. Capital. Sin modelos externos.
// Entiende la pregunta (reglas de lenguaje), calcula con datos del día (Yahoo), aplica el método V.H. Capital
// y suma lo que aprendió de todos: resultados reales de situaciones parecidas, respuestas útiles y tendencias.
import 'dart:math' as math;
// Supabase (aprendizaje compartido).
import 'package:supabase_flutter/supabase_flutter.dart';
// Módulo V.H. Capital.
import 'vh_mercado.dart';
import 'vh_model.dart';
import 'vh_util.dart';

/// Respuesta del motor.
class Respuesta {
  // Texto (Markdown simple), fuentes, tipo de pregunta, si es sobre la cartera propia y activos usados.
  final String texto;
  final List<String> fuentes;
  final String tipo;
  final bool personal;
  final List<String> tickers;
  Respuesta(this.texto, {this.fuentes = const [], this.tipo = 'ayuda', this.personal = false, this.tickers = const []});
}

/// Lectura completa de un activo (lo que el motor sabe de él hoy).
class Lectura {
  final Serie s;
  final Map<String, double?> i;
  // Rasgos para «situaciones parecidas».
  final Map<String, double> feats;
  // Ranking V.H. (null si no está) y posición propia (null si no se tiene).
  final Map<String, dynamic>? rk;
  final Pos? pos;
  // Puerta 4 (técnico) y señal de caída agotada.
  final double? caida52, dist200;
  final bool divergencia, mediaPlana;
  // Veredicto del motor, confianza y motivos.
  String veredicto = 'VIGILAR';
  int confianza = 5;
  final List<String> motivos = [];
  // Lo aprendido (vecinos con resultado real).
  Map<String, dynamic>? aprendido;
  Lectura(this.s, this.i, this.feats, this.rk, this.pos, this.caida52, this.dist200, this.divergencia, this.mediaPlana);
  // Valor esperado del DCF del método y descuento con el precio de hoy.
  double? get ve => toD(rk?['ve']) ?? pos?.ve;
  double? get desc => ve == null || ve == 0 ? null : 1 - s.precio / ve!;
  double? get rsi => i['rsi'];
  bool get p4 => (caida52 ?? 0) >= 0.20 && (rsi ?? 100) < 70 && (divergencia || mediaPlana);
}

/// El motor.
class Motor {
  // ── Lenguaje ──
  static final _noTicker = {'A', 'O', 'Y', 'E', 'U', 'EL', 'LA', 'LO', 'LOS', 'LAS', 'UN', 'UNA', 'DE', 'DEL', 'EN', 'ES', 'SI', 'NO', 'MI', 'MIS', 'TU', 'YO',
    'QUE', 'QUÉ', 'CON', 'POR', 'PARA', 'RSI', 'DCF', 'PEG', 'ETF', 'ETN', 'BDC', 'ROE', 'ROIC', 'WACC', 'EBITDA', 'FCF', 'IA', 'AI', 'EE', 'UU', 'USA', 'USD',
    'CLP', 'PE', 'PER', 'EPS', 'VE', 'SMA', 'EMA', 'ATR', 'OBV', 'MACD', 'ADX', 'VIX', 'DXY', 'FED', 'IPC', 'PCE', 'IGC', 'DCA', 'SEC', 'CEO', 'CFO', 'OK',
    'VS', 'S', 'P', 'TOP', 'GICS', 'EV', 'PIB', 'IPO', 'M', 'B', 'K', 'Q1', 'Q2', 'Q3', 'Q4', 'G4', 'F', 'Z', 'VH', 'V.H', 'V', 'H', 'NYSE', 'CAPITAL', 'NASDAQ', 'ROA', 'YTD', 'MTD', 'ADR', 'REIT', 'KPI'};
  static const _nombres = {
    'bitcoin': 'BTC-USD', 'ethereum': 'ETH-USD', 'solana': 'SOL-USD', 'nvidia': 'NVDA', 'apple': 'AAPL', 'microsoft': 'MSFT', 'google': 'GOOGL', 'alphabet': 'GOOGL',
    'amazon': 'AMZN', 'tesla': 'TSLA', 'netflix': 'NFLX', 'tsmc': 'TSM', 'taiwan semiconductor': 'TSM', 'broadcom': 'AVGO', 'intel': 'INTC', 'oro': 'GC=F',
    'petróleo': 'CL=F', 'petroleo': 'CL=F', 'berkshire': 'BRK-B', 'visa': 'V', 'mastercard': 'MA', 'coca cola': 'KO', 'booking': 'BKNG', 'borgwarner': 'BWA',
    'sp500': '^GSPC', 's&p 500': '^GSPC', 's&p': '^GSPC', 'nasdaq': '^IXIC',
  };

  // Tickers escritos (mayúsculas o nombres comunes) + los de tu cartera escritos en minúscula.
  static List<String> tickers(String t0, VhModelo m) {
    // El nombre del método no es un ticker («V.H. Capital», «VH Capital»).
    final t = t0.replaceAll(RegExp(r'V\.?\s?H\.?\s*Capital', caseSensitive: false), ' ');
    final out = <String>{};
    for (final x in RegExp(r'(?<![A-Za-z0-9ÁÉÍÓÚÑÜáéíóúñü^])(\^?[A-Z]{1,5}(?:[.-][A-Z]{1,3})?)(?![A-Za-z0-9ÁÉÍÓÚÑÜáéíóúñü])').allMatches(t)) {
      final k = x.group(1)!;
      if (!_noTicker.contains(k)) out.add(k);
    }
    final bajo = t.toLowerCase();
    for (final e in _nombres.entries) {
      if (RegExp('(^|[^a-záéíóúñ])${RegExp.escape(e.key)}([^a-záéíóúñ]|\$)').hasMatch(bajo)) out.add(e.value);
    }
    for (final p in m.pos) {
      if (RegExp('(^|[^a-z])${p.tk.toLowerCase()}([^a-z]|\$)').hasMatch(bajo)) out.add(p.tk);
    }
    return out.take(4).toList();
  }

  // ¿Sobre la cartera propia? (esas respuestas no se comparten)
  static bool esPersonal(String t) => RegExp(r'\b(mi|mis|tengo|mía|mío|aporte|efectivo|posici[oó]n(es)?|cartera|portafolio|compr[eé]|vend[ií])\b', caseSensitive: false).hasMatch(t);

  // Tipo de pregunta.
  static String tipo(String t, List<String> tks) {
    final q = t.toLowerCase();
    bool h(String r) => RegExp(r, caseSensitive: false).hasMatch(q);
    if (h(r'(qu[eé] (has )?aprendi|qu[eé] sabes|estad[ií]stic|c[oó]mo aprendes|resultados del motor)')) return 'aprendizaje';
    if (h(r'(tendencia|m[aá]s buscad|qu[eé] (est[aá]n )?busca|popular|qu[eé] miran)')) return 'tendencias';
    if (h(r'(aporte|invierto este mes|qu[eé] compro|d[oó]nde invierto|en qu[eé] invierto|asignaci)')) return 'aporte';
    if (h(r'(gatillo|tesis)')) return 'gatillos';
    if (tks.length >= 2 && h(r'(compar|\bvs\.?\b|versus|mejor entre|cu[aá]l (es )?mejor)')) return 'comparar';
    if (h(r'(qu[eé] (es|son|significa)|explica|c[oó]mo se (calcula|usa|lee)|c[oó]mo (lo )?uso|para qu[eé] sirve|definici)') && _glosarioDe(q) != null) return 'concepto';
    if (tks.isEmpty && h(r'(mi cartera|mi portafolio|c[oó]mo va|mis posiciones|mi rentabilidad|cu[aá]nto (gano|pierdo|tengo))')) return 'cartera';
    if (tks.isEmpty && h(r'(mercado|macro|\bfed\b|tasas|inflaci|d[oó]lar|\bvix\b|geopol|aranceles|bolsa hoy)')) return 'mercado';
    if (tks.isNotEmpty) return tks.length >= 2 ? 'comparar' : 'analizar';
    if (_glosarioDe(q) != null) return 'concepto';
    if (h(r'(cartera|portafolio|posiciones)')) return 'cartera';
    return 'memoria';
  }

  /// Responde una pregunta.
  static Future<Respuesta> responder(VhModelo m, String pregunta, {String? ticker}) async {
    var tks = tickers(pregunta, m);
    if (ticker != null && !tks.contains(ticker)) tks = [ticker, ...tks].take(4).toList();
    var t = tipo(pregunta, tks);
    // Sin ticker reconocible pero pide analizar algo: lo busca por nombre en Yahoo.
    if (t == 'memoria' && RegExp(r'(analiza|opinas|qu[eé] tal|conviene|comprar|vender|acci[oó]n de)', caseSensitive: false).hasMatch(pregunta)) {
      final limpio = pregunta.replaceAll(RegExp(r'(analiza(me)?|qu[eé] opinas de|qu[eé] tal|me conviene|comprar|vender|la acci[oó]n de|[¿?¡!])', caseSensitive: false), ' ').trim();
      final r = await Mercado.buscar(limpio);
      final x = r.where((e) => const ['Acción', 'ETF', 'Cripto'].contains(e['tipo'])).firstOrNull;
      if (x != null) { tks = [x['sym']!]; t = 'analizar'; }
    }
    final personal = esPersonal(pregunta) || t == 'cartera' || t == 'aporte' || t == 'gatillos';
    try {
      final r = switch (t) {
        'analizar' => await _analizar(m, tks.first),
        'comparar' => await _comparar(m, tks),
        'cartera' => await _cartera(m),
        'aporte' => await _aporte(m),
        'gatillos' => _gatillos(m),
        'concepto' => await _concepto(pregunta),
        'mercado' => _mercado(m),
        'tendencias' => await _tendencias(m),
        'aprendizaje' => await _aprendizaje(),
        _ => await _memoria(pregunta),
      };
      return Respuesta(r.texto, fuentes: r.fuentes, tipo: t, personal: personal, tickers: r.tickers);
    } catch (e) {
      return Respuesta('No pude completar esta respuesta ahora (sin conexión con el servidor o sin datos). Intenta de nuevo en un momento.', tipo: t, personal: personal);
    }
  }

  // ── Datos de un activo ──
  static Future<Lectura?> leer(VhModelo m, String sym) async {
    final s = await Mercado.serie(sym, rango: '2y', intervalo: '1d');
    if (s == null || s.c.length < 30) return null;
    final i = Mercado.indicadores(s);
    final c = s.c, n = c.length;
    // Caída desde el máximo de 52 semanas y distancia a la media de 200.
    final caida = i['h52'] == null || i['h52'] == 0 ? null : 1 - s.precio / i['h52']!;
    final d200 = i['sma200'] == null ? null : s.precio / i['sma200']! - 1;
    // Divergencia alcista del RSI: nuevo mínimo de precio (10 sesiones) con RSI más alto que en el mínimo anterior (sesiones 11–40).
    final rs = _rsiSerie(c);
    var diverg = false;
    if (n > 45) {
      int idxMin(int a, int b) { var k = a; for (var j = a; j < b; j++) { if (c[j] < c[k]) k = j; } return k; }
      final k1 = idxMin(n - 10, n), k0 = idxMin(n - 40, n - 10);
      diverg = c[k1] < c[k0] && rs[k1] != null && rs[k0] != null && rs[k1]! > rs[k0]! + 2;
    }
    // Media de 30 semanas (≈150 sesiones) que deja de caer (fin de la fase 4 de Weinstein).
    var plana = false;
    if (n > 165) {
      double sma(int fin) => c.sublist(fin - 150, fin).reduce((a, b) => a + b) / 150;
      plana = sma(n) >= sma(n - 10) * 0.998;
    }
    final rk = _ranking(m, s.sym);
    final pos = m.pos.where((p) => p.tk == s.sym).firstOrNull;
    final feats = <String, double>{
      if (i['rsi'] != null) 'rsi': _r(i['rsi']!, 2),
      if (caida != null) 'caida52': _r(caida, 4),
      if (d200 != null) 'dist200': _r(d200, 4),
      if (i['vrel'] != null) 'vrel': _r(i['vrel']!, 3),
    };
    final l = Lectura(s, i, feats, rk, pos, caida, d200, diverg, plana);
    if (l.desc != null) feats['desc'] = _r(l.desc!, 4);
    if (toD(rk?['ap']) != null) feats['ap'] = toD(rk!['ap'])!;
    _juzgar(m, l);
    // Lo aprendido de situaciones parecidas (anónimo, de todos).
    try {
      final r = await Supabase.instance.client.rpc('motor_similares', params: {'p_feats': feats, 'p_k': 150, 'p_ticker': s.sym});
      if (r is Map && (toD(r['n']) ?? 0) >= 20) l.aprendido = Map<String, dynamic>.from(r);
    } catch (_) {}
    _ajustarConAprendido(l);
    // Deja la señal para medir su resultado (aprende de sí mismo).
    try {
      if (!m.demo) await Supabase.instance.client.rpc('motor_senal', params: {'p_ticker': s.sym, 'p_precio': s.precio, 'p_origen': 'motor', 'p_veredicto': l.veredicto, 'p_feats': feats});
    } catch (_) {}
    return l;
  }

  // Fecha dd-mm-aaaa.
  static String _f(DateTime d) => '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';

  static double _r(double x, int d) => double.parse(x.toStringAsFixed(d));

  static List<double?> _rsiSerie(List<double> c) {
    final out = List<double?>.filled(c.length, null);
    if (c.length < 16) return out;
    var g = 0.0, p = 0.0;
    for (var i = 1; i <= 14; i++) { final d = c[i] - c[i - 1]; if (d > 0) { g += d; } else { p -= d; } }
    g /= 14; p /= 14;
    out[14] = p == 0 ? 100 : 100 - 100 / (1 + g / p);
    for (var i = 15; i < c.length; i++) {
      final d = c[i] - c[i - 1];
      g = (g * 13 + math.max(d, 0)) / 14; p = (p * 13 + math.max(-d, 0)) / 14;
      out[i] = p == 0 ? 100 : 100 - 100 / (1 + g / p);
    }
    return out;
  }

  static Map<String, dynamic>? _ranking(VhModelo m, String tk) {
    final r = m.lista('ranking').where((x) => '${x['tk']}' == tk).firstOrNull;
    final t = m.lista('top10').where((x) => '${x['tk']}' == tk).firstOrNull;
    if (r == null && t == null) return null;
    return {...?r, ...?t};
  }

  // ── El método V.H. Capital aplicado hoy ──
  static void _juzgar(VhModelo m, Lectura l) {
    final rsi = l.rsi, desc = l.desc, ap = toD(l.rk?['ap']), px = l.s.precio, ve = l.ve;
    final tengo = l.pos != null;
    final cupo = m.pos.length < (toD(m.d?['max_pos'])?.toInt() ?? 10);
    final esAccion = l.s.tipo == 'EQUITY' || l.s.tipo.isEmpty;
    var conf = 5;
    if (!esAccion) {
      l.veredicto = 'EVITAR';
      l.motivos.add('No es una acción ordinaria (${l.s.tipo}): el método solo compra acciones de empresas (puerta 1).');
      l.confianza = 8;
      return;
    }
    if (ve == null) {
      l.veredicto = tengo ? 'MANTENER' : 'VIGILAR';
      l.motivos.add('No está en el ranking V.H. Capital: sin DCF del método no hay valor esperado ni descuento, así que no puede ser COMPRAR ni ACUMULAR.');
      l.confianza = 4;
      return;
    }
    conf += 2;
    if (tengo) {
      final v1 = ve * 1.35, v2 = ve * 1.55;
      if (px >= v2 && (rsi ?? 0) >= 70) {
        l.veredicto = 'VENDER';
        l.motivos.add('Precio sobre la venta 2 (${usd(v2)}) con RSI ≥ 70: toca vender el resto (en pares), tras recalcular el DCF del día.');
      } else if (px >= v1 && (rsi ?? 0) >= 70) {
        l.veredicto = 'VENDER';
        l.motivos.add('Precio sobre la venta 1 (${usd(v1)}) con RSI ≥ 70: toca vender la mitad (en pares), tras recalcular el DCF del día.');
      } else if (px >= v1) {
        l.veredicto = 'MANTENER';
        l.motivos.add('Llegó a la venta 1 (${usd(v1)}) pero falta la confirmación técnica (RSI ≥ 70 o fase 3 de Weinstein).');
      } else if ((desc ?? 0) >= 0.20 && (ap ?? 0) >= 1 && l.p4) {
        l.veredicto = 'ACUMULAR';
        l.motivos.add('Pasa el filtro, descuento de ${pct(desc, 1, false)} frente al valor esperado y el técnico dice «ahora».');
      } else {
        l.veredicto = 'MANTENER';
        if ((ap ?? 0) < 1) {
          l.motivos.add('Hoy aprueba ${pct(ap, 0, false)} del filtro: no se acumula hasta que pase completo; se mantiene y se revisa contra sus gatillos.');
        } else if ((desc ?? 0) >= 0.20) {
          l.motivos.add('Tiene descuento para acumular (${pct(desc, 1, false)}), pero el técnico (puerta 4) aún dice «esperar»: ${_esperar(l)}.');
        } else {
          l.motivos.add('Descuento de ${pct(desc, 1, false)}: bajo el 20% que pide un refuerzo; se mantiene.');
        }
      }
      if (m.admin && l.pos!.acc % 2 != 0) l.motivos.add('Tienes un par a medias: el aporte va primero a cerrarlo, salvo que un gatillo esté en revisión.');
    } else {
      if ((ap ?? 0) < 1) {
        l.veredicto = (ap ?? 0) < 0.6 ? 'EVITAR' : 'VIGILAR';
        l.motivos.add('No pasa el filtro completo: aprueba ${pct(ap, 0, false)} de las métricas (${((l.rk?['q'] as List?) ?? []).join(' · ')}).');
      } else if ((desc ?? 0) < 0.10) {
        l.veredicto = (desc ?? 0) < -0.10 ? 'EVITAR' : 'VIGILAR';
        l.motivos.add('Pasa el filtro, pero el precio está ${(desc ?? 0) < 0 ? 'sobre' : 'muy cerca de'} su valor esperado (${usd(ve)}): falta margen de seguridad (puerta 3).');
      } else if ((desc ?? 0) < 0.20) {
        l.veredicto = 'VIGILAR';
        l.motivos.add('Descuento de ${pct(desc, 1, false)}: bajo el 20% exigido (el 10% solo vale con PEG ≤ 1,5, que no tengo en estos datos).');
      } else if (!l.p4) {
        l.veredicto = 'VIGILAR';
        l.motivos.add('Pasa las puertas 1 a 3 con ${pct(desc, 1, false)} de descuento, pero la puerta 4 dice «esperar»: ${_esperar(l)}.');
      } else if (!cupo) {
        l.veredicto = 'VIGILAR';
        l.motivos.add('Pasa las 4 puertas, pero no hay cupo (10 posiciones): solo entraría cambiando una posición por esta (diferencia de potencial ≥ 25 puntos).');
      } else {
        l.veredicto = 'COMPRAR';
        l.motivos.add('Pasa las 4 puertas: filtro completo, ${pct(desc, 1, false)} de descuento y técnico a favor.');
        if (m.admin && (desc ?? 0) < 0.30) l.motivos.add('Ojo: una posición nueva se abre solo si es joya oculta (descuento ≥ 30%, F ≥ 8, M ≤ −2,22).');
      }
      if ((desc ?? 0) >= 0.30 && (ap ?? 0) >= 1) l.motivos.add('Candidata a joya oculta por descuento (falta confirmar Piotroski F ≥ 8 y Beneish M ≤ −2,22 en el análisis completo).');
    }
    if (rsi != null && rsi >= 70) l.motivos.add('RSI ${nf(rsi, 1)}: sobrecompra, no se compra con RSI ≥ 70.');
    if (l.veredicto == 'COMPRAR' || l.veredicto == 'ACUMULAR') l.motivos.add('Antes de ejecutar: DCF del día y ficha ética (sección 8).');
    if (rsi != null && l.caida52 != null) conf += 1;
    l.confianza = conf;
  }

  static String _esperar(Lectura l) {
    final r = <String>[];
    if ((l.caida52 ?? 0) < 0.20) r.add('cae solo ${pct(l.caida52, 0, false)} desde su máximo (se exige ≥ 20%)');
    if ((l.rsi ?? 0) >= 70) r.add('RSI ≥ 70');
    if (!l.divergencia && !l.mediaPlana) r.add('sin señal de caída agotada (divergencia alcista del RSI o media de 30 semanas plana)');
    return r.isEmpty ? 'sin datos técnicos suficientes' : r.join('; ');
  }

  // Lo aprendido sube o baja la confianza (nunca cambia el veredicto: las reglas mandan).
  static void _ajustarConAprendido(Lectura l) {
    final a = l.aprendido;
    if (a == null) return;
    final r90 = toD(a['r90']) ?? 0, gana = toD(a['gana90']) ?? 0.5;
    final alcista = l.veredicto == 'COMPRAR' || l.veredicto == 'ACUMULAR';
    final bajista = l.veredicto == 'EVITAR' || l.veredicto == 'VENDER';
    if ((alcista && r90 > 0.02 && gana > 0.55) || (bajista && r90 < 0 && gana < 0.5)) l.confianza += 1;
    if ((alcista && (r90 < 0 || gana < 0.45)) || (bajista && r90 > 0.04 && gana > 0.6)) {
      l.confianza -= 1;
      l.motivos.add('Ojo: en situaciones parecidas los resultados a 90 días no acompañan este veredicto (ver «Lo que aprendió el motor»).');
    }
    l.confianza = l.confianza.clamp(2, 9);
  }

  // ── Bloques de texto ──
  static String _tecnico(Lectura l) {
    final i = l.i, s = l.s;
    String zona(double? r) => r == null ? '' : r >= 70 ? ' → sobrecompra' : r < 30 ? ' → sobreventa' : r <= 50 ? ' → zona de compra preferida (30–50)' : ' → neutral';
    return [
      '- **RSI (14):** ${nf(i['rsi'], 1)}${zona(i['rsi'])}',
      '- **Volumen:** ${i['vrel'] == null ? 's/d' : '${nf(i['vrel'], 2)}× su promedio de 50 sesiones'}${s.abierto ? ' (día en curso)' : ''}',
      '- **Medias:** ${i['sma50'] == null ? 's/d' : '${s.precio >= i['sma50']! ? 'sobre' : 'bajo'} la de 50 días (${pct(s.precio / i['sma50']! - 1)})'} · ${i['sma200'] == null ? 'sin 200 sesiones' : '${s.precio >= i['sma200']! ? 'sobre' : 'bajo'} la de 200 (${pct(l.dist200)})'}',
      '- **52 semanas:** ${pct(-(l.caida52 ?? 0))} desde el máximo (${nf(i['h52'])}) · mínimo ${nf(i['l52'])}',
      '- **ATR (14):** ${i['atr'] == null ? 's/d' : '${nf(i['atr'])} (${pct(i['atr']! / s.precio, 1, false)} diario)'}',
      '- **Rendimiento:** 1 mes ${pct(i['r1m'])} · 6 meses ${pct(i['r6m'])} · 1 año ${pct(i['r1a'])}',
      '- **Caída agotada:** ${l.divergencia ? 'divergencia alcista del RSI ✓' : 'sin divergencia del RSI'} · ${l.mediaPlana ? 'media de 30 semanas plana o subiendo ✓' : 'media de 30 semanas aún cae'}',
    ].join('\n');
  }

  static String _filtro(Lectura l) {
    final rk = l.rk;
    final p4 = (l.caida52 ?? 0) >= 0.20;
    final r = <String>[];
    if (rk == null) {
      r.add('- **Puertas 1 a 3:** sin análisis V.H. Capital (no está en el ranking).');
    } else {
      r.add('- **Puertas 1 y 2 (encaje y calidad):** aprueba ${pct(toD(rk['ap']), 0, false)} del filtro · ${((rk['q'] as List?) ?? []).join(' · ')}${rk['filtro'] != null ? ' · ${rk['filtro']}' : ''}');
      r.add('- **Puerta 3 (valoración):** valor esperado del DCF ${usd(l.ve)} → ${(l.desc ?? 0) >= 0 ? 'descuento' : 'prima'} de ${pct((l.desc ?? 0).abs(), 1, false)} hoy ${(l.desc ?? 0) >= 0.20 ? '✓' : '✗ (se exige 20%)'}');
    }
    r.add('- **Puerta 4 (cuándo):** caída ≥ 20% ${p4 ? '✓' : '✗'} · RSI < 70 ${(l.rsi ?? 100) < 70 ? '✓' : '✗'} · zona 30–50 ${(l.rsi ?? 0) >= 30 && (l.rsi ?? 100) <= 50 ? '✓' : '✗ (informativa)'} · caída agotada ${l.divergencia || l.mediaPlana ? '✓' : '✗'}');
    return r.join('\n');
  }

  static String _aprendidoTxt(Lectura l) {
    final a = l.aprendido;
    if (a == null) return '- Todavía no hay suficientes situaciones parecidas con resultado (mínimo 20).';
    final mismo = a['mismo'] as Map?;
    return [
      '- En **${nf(toD(a['n']), 0)} situaciones parecidas** (RSI, caída, distancia a la media de 200${l.feats.containsKey('desc') ? ', descuento' : ''}${l.feats.containsKey('ap') ? ', filtro' : ''}), a 90 días: media **${pct(toD(a['r90']))}**, mediana ${pct(toD(a['mediana90']))}, **ganaron ${pct(toD(a['gana90']), 0, false)}** (peor ${pct(toD(a['peor90']))}, mejor ${pct(toD(a['mejor90']))}).',
      if (toD(a['n180']) != null && toD(a['n180'])! > 0) '- A 180 días: media ${pct(toD(a['r180']))} · a 30 días: ${pct(toD(a['r30']))}.',
      if (mismo != null && (toD(mismo['n']) ?? 0) > 0) '- En este mismo activo: ${nf(toD(mismo['n']), 0)} señales, media a 90 días ${pct(toD(mismo['r90']))}.',
      '- De ellas, ${nf(toD(a['reales']), 0)} son señales reales (ranking, compras y ventas) y el resto historia de mercado. [E] El pasado no garantiza el futuro.',
    ].join('\n');
  }

  static String _macro(VhModelo m, {bool geo = true}) {
    final mac = (m.d?['macro'] as Map?) ?? {};
    final x = <String>[];
    for (final k in ['S&P 500', 'Nasdaq Composite', 'VIX', 'DXY', 'Bono EE.UU. 10 años', 'USD/CLP']) {
      final v = mac[k] as Map?;
      if (v != null) x.add('$k ${nf(toD(v['px']), k == 'USD/CLP' ? 1 : 2)} (${pct(toD(v['ch']), 2)})');
    }
    final ctx = (m.d?['ctx'] as Map?) ?? {};
    String corto(Object? t) {
      final s = '${t ?? ''}'.trim();
      final i = s.indexOf('. ');
      return i > 0 && i < 260 ? s.substring(0, i + 1) : (s.length > 260 ? '${s.substring(0, 260)}…' : s);
    }
    final fd = DateTime.tryParse('${(mac.values.isNotEmpty ? (mac.values.first as Map)['fecha'] : null) ?? ''}');
    final fecha = fd == null ? '' : _f(fd);
    return [
      if (x.isNotEmpty) '- **Mercado** (Yahoo, $fecha): ${x.join(' · ')}',
      if (ctx['fed'] != null) '- **Fed y tasas** (${ctx['fecha']}): ${corto(ctx['fed'])}',
      if (ctx['inflacion'] != null) '- **Inflación:** ${corto(ctx['inflacion'])}',
      if (geo && ctx['geopolitica'] != null) '- **Geopolítica** (${ctx['fecha']}): ${corto(ctx['geopolitica'])}',
    ].join('\n');
  }

  static List<String> _fuentesBase(VhModelo m, List<Lectura> ls) => [
        for (final l in ls) 'Yahoo Finance · ${l.s.sym} · ${_f(l.s.t.last)}',
        if (ls.any((l) => l.rk != null)) 'Ranking V.H. Capital · ${m.d?['corte_rk'] ?? ''}',
        if (ls.any((l) => l.aprendido != null)) 'Motor V.H. · situaciones parecidas con resultado real',
        if ((m.d?['ctx'] as Map?)?['fecha'] != null) 'Contexto macro V.H. Capital · ${(m.d!['ctx'] as Map)['fecha']}',
      ];

  // ── Analizar ──
  static Future<Respuesta> _analizar(VhModelo m, String sym) async {
    final l = await leer(m, sym);
    if (l == null) return Respuesta('No encontré datos de **$sym** en Yahoo Finance. Revisa el ticker (en cripto usa el formato BTC-USD).');
    final s = l.s, rk = l.rk;
    final b = StringBuffer();
    b.writeln('## ${s.sym} · ${s.nombre}');
    b.writeln('Precio **${s.moneda == 'USD' ? 'US\$' : '${s.moneda} '}${nf(s.precio)}** (${pct(s.cambioDia, 2)} ${s.abierto ? 'hoy, en vivo' : 'en la última sesión'}) · ${_f(s.t.last)}');
    b.writeln();
    b.writeln('**Lectura del motor hoy: ${l.veredicto}** · confianza ${l.confianza}/10');
    for (final x in l.motivos) { b.writeln('- $x'); }
    if (rk?['ver'] != null) b.writeln('- Veredicto oficial del último análisis V.H. Capital (${m.d?['corte_rk'] ?? ''}): **${rk!['ver']}**${rk['tec'] != null ? ' · técnico ${rk['tec']}' : ''}.');
    b.writeln('\n## Filtro V.H. Capital\n${_filtro(l)}');
    b.writeln('\n## Técnico [H]\n${_tecnico(l)}');
    if (l.pos != null) {
      final p = l.pos!;
      b.writeln('\n## Tu posición');
      b.writeln('- ${nf(p.acc, p.acc % 1 == 0 ? 0 : 4)} acciones a ${usd(p.costo)} → ${pct(s.precio / p.costo - 1)} (${usd(p.acc * (s.precio - p.costo), 0)})');
      if (l.ve != null) b.writeln('- Precios de venta: venta 1 ${usd(l.ve! * 1.35)} (mitad) · venta 2 ${usd(l.ve! * 1.55)} (resto). No son alertas.');
      final f = m.lista('fichas').where((x) => '${x['tk']}' == s.sym).firstOrNull;
      if (f != null) b.writeln('- Tesis: ${f['tesis']}');
    }
    b.writeln('\n## Lo que aprendió el motor [E]\n${_aprendidoTxt(l)}');
    b.writeln('\n## Contexto macro y geopolítico\n${_macro(m)}');
    if (s.tipo == 'EQUITY') b.writeln('- País de ingresos y producción, aranceles y controles de exportación de esta empresa: no están en mis datos; revísalos en su análisis completo.');
    return Respuesta(b.toString().trim(), fuentes: _fuentesBase(m, [l]), tickers: [s.sym]);
  }

  // ── Comparar ──
  static Future<Respuesta> _comparar(VhModelo m, List<String> tks) async {
    final ls = (await Future.wait(tks.take(3).map((t) => leer(m, t)))).whereType<Lectura>().toList();
    // Con un solo activo válido no se responde con un error: se analiza ese.
    if (ls.length == 1) return _analizar(m, ls.first.s.sym);
    if (ls.isEmpty) return Respuesta('No encontré esos activos en Yahoo Finance. Escribe el ticker exacto (ej. «Compara TSM con NVDA») o el nombre de la empresa.');
    const orden = ['COMPRAR', 'ACUMULAR', 'MANTENER', 'VIGILAR', 'EVITAR', 'VENDER'];
    final b = StringBuffer('## Comparación: ${ls.map((l) => l.s.sym).join(' vs ')}\n');
    for (final l in ls) {
      final a = l.aprendido;
      b.writeln('\n**${l.s.sym}** · ${l.s.nombre}');
      b.writeln('- Lectura del motor: **${l.veredicto}** (${l.confianza}/10)${l.rk?['ver'] != null ? ' · oficial ${l.rk!['ver']}' : ''}');
      b.writeln('- Precio ${nf(l.s.precio)} (${pct(l.s.cambioDia, 2)} hoy) · 1 año ${pct(l.i['r1a'])}');
      b.writeln('- Descuento vs valor esperado: ${l.desc == null ? 'sin DCF del método' : pct(l.desc)} · filtro ${l.rk == null ? 's/d' : pct(toD(l.rk!['ap']), 0, false)}');
      b.writeln('- RSI ${nf(l.rsi, 1)} · volumen ${nf(l.i['vrel'], 2)}× · caída desde máximo ${pct(-(l.caida52 ?? 0))} · media 200 ${pct(l.dist200)}');
      b.writeln('- Situaciones parecidas a 90 días: ${a == null ? 'sin datos suficientes' : '${pct(toD(a['r90']))} de media, ganaron ${pct(toD(a['gana90']), 0, false)} (${nf(toD(a['n']), 0)} casos)'}');
    }
    Lectura? mejor(double? Function(Lectura) f, {bool menor = false}) {
      final c = ls.where((l) => f(l) != null).toList();
      if (c.isEmpty) return null;
      c.sort((a, b) => menor ? f(a)!.compareTo(f(b)!) : f(b)!.compareTo(f(a)!));
      return c.first;
    }
    b.writeln('\n## Quién gana cada punto');
    final d = mejor((l) => l.desc), r = mejor((l) => l.rsi == null ? null : (l.rsi! - 40).abs(), menor: true),
        c = mejor((l) => l.caida52), a = mejor((l) => toD(l.aprendido?['r90']));
    if (d != null) b.writeln('- Mayor descuento: **${d.s.sym}** (${pct(d.desc)})');
    if (r != null) b.writeln('- RSI más cerca de la zona 30–50: **${r.s.sym}** (${nf(r.rsi, 1)})');
    if (c != null) b.writeln('- Mayor caída desde el máximo: **${c.s.sym}** (${pct(-(c.caida52 ?? 0))})');
    if (a != null) b.writeln('- Mejor historial en situaciones parecidas: **${a.s.sym}** (${pct(toD(a.aprendido?['r90']))} a 90 días)');
    final orden2 = [...ls]..sort((x, y) {
        final k = orden.indexOf(x.veredicto).compareTo(orden.indexOf(y.veredicto));
        return k != 0 ? k : (y.desc ?? -9).compareTo(x.desc ?? -9);
      });
    final top = orden2.first;
    if (top.veredicto == 'COMPRAR' || top.veredicto == 'ACUMULAR') {
      b.writeln('\n**Para tu cartera hoy, primero ${top.s.sym}** (${top.veredicto}): ${top.motivos.isEmpty ? '' : top.motivos.first}');
    } else {
      b.writeln('\n**Hoy ninguna da para comprar.** La más cerca es **${top.s.sym}** (${top.veredicto}${top.desc == null ? '' : ', descuento ${pct(top.desc)}'}): ${top.motivos.isEmpty ? '' : top.motivos.first}');
    }
    b.writeln('\n## Contexto\n${_macro(m)}');
    return Respuesta(b.toString().trim(), fuentes: _fuentesBase(m, ls), tickers: ls.map((l) => l.s.sym).toList());
  }

  // ── Cartera ──
  static Future<Respuesta> _cartera(VhModelo m) async {
    if (m.pos.isEmpty) return Respuesta('Todavía no tienes posiciones. Registra tu primera compra desde Cartera → Compra, o pregúntame «¿qué compro con mi aporte?».');
    final tot = m.valor, costo = m.costo;
    final dia = tot == 0 ? null : m.pos.fold<double>(0, (a, p) => a + p.valor * (p.ch ?? 0)) / tot;
    final sp = toD(((m.d?['macro'] as Map?)?['S&P 500'] as Map?)?['ch']);
    final b = StringBuffer('## Tu cartera hoy\n');
    b.writeln('- Valor en acciones **${m.din(tot)}** · ganancia ${pct(costo == 0 ? null : tot / costo - 1)} (${m.din(tot - costo)})${m.admin ? ' · efectivo declarado ${m.din(m.efectivo)}' : ''}');
    b.writeln('- Hoy: cartera ${pct(dia, 2)} vs S&P 500 ${pct(sp, 2)} · ${m.pos.length} de ${toD(m.d?['max_pos'])?.toInt() ?? 10} posiciones');
    b.writeln('\n## Posición por posición');
    final ps = [...m.pos]..sort((a, b) => b.valor.compareTo(a.valor));
    final avisos = <String>[];
    for (final p in ps) {
      final rsi = toD(p.m['rsi']);
      final flags = <String>[
        if (m.admin && p.acc % 2 != 0) 'par a medias',
        if (p.venta1 != null && p.px >= p.venta1!) 'en venta 1',
        if (rsi != null && rsi >= 70) 'RSI ≥ 70',
      ];
      b.writeln('- **${p.tk}** ${pct(tot == 0 ? null : p.valor / tot, 1, false)} del total · ${pct(p.pnlPct)} · hoy ${pct(p.ch, 2)} · RSI ${nf(rsi, 1)} · vol ${nf(toD(p.m['vrel']), 2)}× · ${p.ve == null ? 'sin DCF' : 'descuento ${pct(p.desc)}'}${flags.isEmpty ? '' : ' · ${flags.join(', ')}'}');
      if (m.admin && p.acc % 2 != 0) avisos.add('Cerrar el par de ${p.tk} va primero en el próximo aporte.');
      if (p.venta1 != null && p.px >= p.venta1!) avisos.add('${p.tk} está sobre su venta 1: revisa la confirmación técnica (RSI ≥ 70) y recalcula el DCF.');
    }
    // Concentración (informativa).
    final top2 = ps.take(2).fold<double>(0, (a, p) => a + p.valor) / (tot == 0 ? 1 : tot);
    final sec = <String, double>{};
    for (final p in ps) { sec['${p.m['sec'] ?? 's/d'}'] = (sec['${p.m['sec'] ?? 's/d'}'] ?? 0) + p.valor; }
    final sl = sec.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    b.writeln('\n## Riesgo (informativo, sin topes)');
    b.writeln('- Top 2: ${pct(top2, 1, false)} · sectores: ${sl.map((e) => '${e.key} ${pct(e.value / (tot == 0 ? 1 : tot), 0, false)}').join(', ')}');
    final n = m.d?['notas'];
    if (n is Map && n['ver'] != null) b.writeln('- Último veredicto oficial de cartera: **${n['ver']}** (confianza ${n['conf']}, ${n['fecha']}).');
    if (avisos.isNotEmpty) { b.writeln('\n## Lo que toca'); for (final a in avisos) { b.writeln('- $a'); } }
    b.writeln('- Revisa tus gatillos contra hechos del negocio, no contra el precio. Ante pánico: 48 horas.');
    b.writeln('\n## Contexto macro y geopolítico\n${_macro(m)}');
    return Respuesta(b.toString().trim(), fuentes: ['Tu cartera · ${m.d?['fuente_pos'] ?? 'registro de operaciones'}', 'Yahoo Finance · precios en vivo', if ((m.d?['ctx'] as Map?)?['fecha'] != null) 'Contexto macro V.H. Capital · ${(m.d!['ctx'] as Map)['fecha']}'],
        tickers: ps.map((p) => p.tk).toList());
  }

  // ── Aporte del mes ──
  static Future<Respuesta> _aporte(VhModelo m) async {
    final clp = double.tryParse(m.local('vh_clp')?.replaceAll('.', '') ?? '') ?? m.aporteClp ?? toD(m.d?['aporte_clp']) ?? 400000;
    final dol = toD(((m.d?['macro'] as Map?)?['USD/CLP'] as Map?)?['px']) ?? toD(m.d?['dolar']) ?? 1000;
    final inv = clp / dol / (1 + (toD(m.d?['comision']) ?? 0.0049));
    final b = StringBuffer('## Tu aporte de este mes\n');
    b.writeln('- CLP ${nf(clp, 0)} ÷ dólar ${nf(dol, 2)} ÷ 1,0049 = **${usd(inv)} invertibles**${m.admin ? ' (+ efectivo declarado ${usd(m.efectivo, 0)} si lo sumas)' : ''}.');
    // 1) Par a medias.
    final medias = m.pos.where((p) => m.admin && p.acc % 2 != 0).toList();
    final cand = <Lectura>[];
    // 2) Refuerzos y 3) nuevas del Top 10: se leen con el motor.
    final tks = <String>{...medias.map((p) => p.tk), ...m.pos.map((p) => p.tk), ...m.lista('top10').take(5).map((t) => '${t['tk']}')};
    final ls = (await Future.wait(tks.map((t) => leer(m, t)))).whereType<Lectura>().toList();
    Lectura? de(String tk) => ls.where((l) => l.s.sym == tk).firstOrNull;
    String costo(Lectura l, int n) {
      final c = l.s.precio * n;
      return c <= inv ? '${usd(c)} (alcanza)' : '${usd(c)} (requiere ${(c / inv).ceil()} meses de aporte)';
    }
    if (medias.isNotEmpty) {
      b.writeln('\n## 1. Cerrar el par (va primero)');
      for (final p in medias) {
        final l = de(p.tk);
        b.writeln('- **${p.tk}**: 1 acción · ${l == null ? usd(p.px) : costo(l, 1)}${l != null && l.veredicto == 'VENDER' ? ' · ojo: el motor marca VENDER, revisa antes' : ''}');
      }
    }
    final ref = ls.where((l) => l.pos != null && l.pos!.acc % 2 == 0).toList()
      ..sort((a, b) => (b.veredicto == 'ACUMULAR' ? 1 : 0).compareTo(a.veredicto == 'ACUMULAR' ? 1 : 0) != 0
          ? (b.veredicto == 'ACUMULAR' ? 1 : 0).compareTo(a.veredicto == 'ACUMULAR' ? 1 : 0)
          : (b.desc ?? -9).compareTo(a.desc ?? -9));
    b.writeln('\n## 2. Refuerzos (posiciones que ya tienes)');
    for (final l in ref) {
      b.writeln('- **${l.s.sym}** · ${l.veredicto} · descuento ${l.desc == null ? 's/d' : pct(l.desc)} · RSI ${nf(l.rsi, 1)} · par ${costo(l, 2)}${l.veredicto == 'ACUMULAR' ? ' ✓' : (l.p4 ? '' : ' · técnico: esperar')}');
      cand.add(l);
    }
    final nuevas = ls.where((l) => l.pos == null).toList()..sort((a, b) => (b.desc ?? -9).compareTo(a.desc ?? -9));
    if (nuevas.isNotEmpty) {
      b.writeln('\n## 3. Nuevas (Top 10 del ranking${m.admin ? '; solo si es joya oculta y hay cupo' : ''})');
      for (final l in nuevas) {
        b.writeln('- **${l.s.sym}** · ${l.veredicto} · descuento ${pct(l.desc)} · RSI ${nf(l.rsi, 1)} · par ${costo(l, 2)}');
      }
    }
    // Decisión.
    String dec;
    if (medias.isNotEmpty) {
      dec = 'Cerrar el par de ${medias.first.tk}${de(medias.first.tk) != null && de(medias.first.tk)!.s.precio > inv ? ' (acumula el aporte hasta completar 1 acción)' : ''}.';
    } else {
      final ok = [...ref.where((l) => l.veredicto == 'ACUMULAR'), ...nuevas.where((l) => l.veredicto == 'COMPRAR')];
      dec = ok.isEmpty
          ? 'Ninguna opción pasa las 4 puertas hoy: el aporte se guarda como efectivo declarado hasta que alguna pase.'
          : '${ok.first.s.sym}: ${ok.first.s.precio <= inv ? (ok.first.s.precio * 2 <= inv ? 'alcanza para el par' : 'compra 1 acción este mes y la segunda con el próximo aporte') : 'acumula ${(ok.first.s.precio / inv).ceil()} meses para la primera acción'}.';
    }
    b.writeln('\n**Lectura del motor para este mes:** $dec');
    b.writeln('- Antes de comprar: DCF del día y ficha ética. Esto es la lectura automática del método, no el plan oficial del cierre.');
    b.writeln('\n## Contexto macro y geopolítico\n${_macro(m)}');
    return Respuesta(b.toString().trim(), fuentes: _fuentesBase(m, ls), tickers: ls.map((l) => l.s.sym).toList());
  }

  // ── Gatillos ──
  static Respuesta _gatillos(VhModelo m) {
    final f = m.lista('fichas').where((x) => m.pos.any((p) => p.tk == '${x['tk']}')).toList();
    if (f.isEmpty) return Respuesta('No tienes tesis ni gatillos escritos. Agrégalos en la pestaña Gatillos: «sin plan de salida escrito no hay entrada».');
    final b = StringBuffer('## Tus gatillos\nSe revisan contra **hechos del negocio**, no contra el precio. El motor no puede verificar estos hechos solo: revisa cada uno con la última noticia o informe (10-Q, 8-K).\n');
    for (final x in f) {
      b.writeln('\n**${x['tk']}** · ${x['estado'] ?? ''}');
      if (x['tesis'] != null) b.writeln('- Tesis: ${x['tesis']}');
      var i = 1;
      for (final g in ((x['g'] as List?) ?? [])) {
        final t = '$g';
        b.writeln(t.startsWith('G4') ? '- G4 · integridad contable y de gestión (común a todas)' : '- G${i++}: $t');
      }
    }
    return Respuesta(b.toString().trim(), fuentes: ['Diario de decisiones / tus tesis'], tickers: f.map((x) => '${x['tk']}').toList());
  }

  // ── Mercado ──
  static Respuesta _mercado(VhModelo m) {
    final top = m.lista('top10').take(5).map((t) => '${t['tk']} (${t['ver']}, ${pct(toD(t['desc']))})').join(', ');
    final b = StringBuffer('## Mercado y macro\n${_macro(m)}\n');
    final ctx = (m.d?['ctx'] as Map?) ?? {};
    if (ctx['spread'] != null) b.writeln('- **Crédito:** ${ctx['spread']}');
    if (top.isNotEmpty) b.writeln('\n**Top 5 del ranking V.H. Capital (${m.d?['corte_rk'] ?? ''}):** $top');
    return Respuesta(b.toString().trim(), fuentes: ['Yahoo Finance · indicadores', if (ctx['fecha'] != null) 'Contexto macro V.H. Capital · ${ctx['fecha']}']);
  }

  // ── Tendencias ──
  static Future<Respuesta> _tendencias(VhModelo m) async {
    final r = await Supabase.instance.client.rpc('ia_trending', params: {'limite': 10});
    final l = (r as List? ?? []);
    if (l.isEmpty) return Respuesta('Aún no hay suficientes búsquedas para mostrar tendencias (cuentan las de los últimos 30 días de quienes comparten datos).');
    final b = StringBuffer('## Lo más buscado por los inversores V.H. Capital (30 días)\n');
    var i = 1;
    for (final x in l) {
      final rk = _ranking(m, '${x['ticker']}');
      b.writeln('${i++}. **${x['ticker']}** · ${x['busquedas']} búsquedas${rk?['ver'] != null ? ' · ranking: ${rk!['ver']}' : ''}');
    }
    b.writeln('\nPopular no es lo mismo que buena compra: cada una igual debe pasar las 4 puertas.');
    return Respuesta(b.toString().trim(), fuentes: ['Motor V.H. · tendencias anónimas']);
  }

  // ── Qué aprendió ──
  static Future<Respuesta> _aprendizaje() async {
    final r = Map<String, dynamic>.from((await Supabase.instance.client.rpc('motor_aprendizaje')) as Map);
    final g = (r['grupos'] as List? ?? []).cast<Map>();
    final b = StringBuffer('## Lo que ha aprendido el motor\n');
    b.writeln('- **${nf(toD(r['evaluadas']), 0)} situaciones con resultado real** a 90 días (de ${nf(toD(r['total']), 0)} registradas desde ${r['desde'] ?? 's/d'}); ${nf(toD(r['reales']), 0)} son señales reales y el resto historia de mercado de las acciones del ranking.');
    const titulos = {'veredicto': 'Según el veredicto', 'rsi': 'Según el RSI', 'caida': 'Según la caída desde el máximo de 52 semanas', 'descuento': 'Según el descuento vs valor esperado', 'origen': 'Según el origen'};
    for (final k in titulos.keys) {
      final x = g.where((e) => e['grupo'] == k).toList();
      if (x.isEmpty) continue;
      b.writeln('\n**${titulos[k]}**');
      for (final e in x) {
        final tramo = '${e['tramo']}'.replaceFirst(RegExp(r'^\d · '), '');
        b.writeln('- $tramo: media ${pct(toD(e['r90']))} a 90 días · ganaron ${pct(toD(e['gana']), 0, false)} · ${nf(toD(e['n']), 0)} casos');
      }
    }
    final u = (r['utilidad'] as List? ?? []).cast<Map>();
    if (u.isNotEmpty) {
      b.writeln('\n**Utilidad de mis respuestas (👍/👎)**');
      for (final e in u) { b.writeln('- ${e['tipo']}: ${pct((toD(e['utiles']) ?? 0) / math.max(1, toD(e['n']) ?? 1), 0, false)} útiles (${e['n']} votos)'); }
    }
    b.writeln('\n[E] Sesgo a tener en cuenta: la historia usa acciones que existen hoy (las que quebraron no están), así que los promedios tienden a verse mejores que la realidad.');
    return Respuesta(b.toString().trim(), fuentes: ['Motor V.H. · ${nf(toD(r['evaluadas']), 0)} resultados reales']);
  }

  // ── Conceptos ──
  static Future<Respuesta> _concepto(String q) async {
    final g = _glosarioDe(q.toLowerCase());
    if (g == null) return _memoria(q);
    final b = StringBuffer('## ${g.$1}\n${g.$2}');
    return Respuesta(b.toString(), fuentes: ['Glosario del motor V.H.']);
  }

  // ── Memoria compartida ──
  static Future<Respuesta> _memoria(String q) async {
    try {
      final r = (await Supabase.instance.client.rpc('motor_memoria', params: {'p_texto': q, 'p_k': 3})) as List? ?? [];
      if (r.isNotEmpty) {
        final b = StringBuffer('Esto es lo que encontré en la memoria V.H. Capital:\n');
        for (final x in r) {
          final c = '${x['contenido']}';
          b.writeln('\n**${x['titulo'] ?? x['fuente']}**\n${c.length > 900 ? '${c.substring(0, 900)}…' : c}');
        }
        return Respuesta(b.toString().trim(), fuentes: ['Memoria compartida · ${r.length} resultados']);
      }
    } catch (_) {}
    return Respuesta('No entendí la pregunta o no tengo datos de eso todavía. Prueba con:\n'
        '- «Analiza NVDA» o «¿Qué opinas de Booking?»\n- «Compara TSM con AVGO»\n- «¿Cómo va mi cartera?» · «¿Qué hago con el aporte de este mes?»\n'
        '- «¿Mis gatillos?» · «¿Cómo está el mercado?» · «¿Qué es el PEG?»\n- «¿Qué has aprendido?» · «¿Qué están buscando?»');
  }

  static (String, String)? _glosarioDe(String q) {
    for (final e in _glosario.entries) {
      if (RegExp('(^|[^a-záéíóúñ])(${e.key})([^a-záéíóúñ]|\$)').hasMatch(q)) return e.value;
    }
    return null;
  }

  // Glosario (clave = expresión regular sobre la pregunta en minúsculas).
  static const _glosario = <String, (String, String)>{
    r'rsi|fuerza relativa': ('RSI (Índice de Fuerza Relativa)', 'Mide de 0 a 100 la fuerza de las subidas frente a las bajadas de los últimos 14 días (método de Wilder).\n- Sobre 70: sobrecompra; el método **no compra** con RSI ≥ 70.\n- Bajo 30: sobreventa.\n- Zona de compra preferida del método: **30–50**.\n- Una **divergencia alcista** (precio hace un mínimo más bajo y el RSI uno más alto) es una de las señales de «caída agotada» de la puerta 4.'),
    r'descuento|margen de seguridad': ('Descuento (margen de seguridad)', 'Cuánto está el precio de hoy **bajo** el valor esperado del método: (valor esperado − precio) ÷ valor esperado. Un descuento de +30% significa que la acción cotiza 30% bajo lo que debería valer según el DCF. El método exige **≥ 20%** para comprar (o PEG ≤ 1,5 con descuento ≥ 10%).'),
    r'peg': ('PEG', 'Es el P/E (precio ÷ utilidad por acción) dividido por el crecimiento anual esperado de la utilidad en %.\n- PEG 1 = pagas el crecimiento a precio «justo»; bajo 1, barato para lo que crece.\n- En la puerta 3 del método vale **PEG ≤ 1,5 con descuento ≥ 10%** como alternativa al descuento del 20% (si crece más de 30% al año se exige el 20%).'),
    r'dcf|flujos? (de caja )?descontados?|valor intr[ií]nseco|valor esperado': ('DCF y valor esperado', 'El DCF valora una empresa sumando el flujo de caja libre que generará, traído a hoy con su costo de capital (WACC).\n- El método usa un DCF por drivers con 3 escenarios: **pesimista, base y optimista (25/50/25)**; su promedio ponderado es el **valor esperado (VE)**.\n- **Descuento** = 1 − precio ÷ VE. La puerta 3 exige **≥ 20%**.\n- Precios de venta: **VE × 1,35** (vende la mitad) y **VE × 1,55** (el resto), con confirmación técnica.'),
    r'wacc|costo de capital': ('WACC', 'Costo promedio ponderado del capital: lo que le cuesta a la empresa financiarse con deuda y con acciones. Es la tasa de descuento del DCF y la vara del ROIC: una empresa crea valor si **ROIC > WACC** (puerta 2).'),
    r'roic': ('ROIC', 'Retorno sobre el capital invertido: utilidad operativa después de impuestos ÷ (deuda + patrimonio usados en el negocio). El método exige **ROIC > WACC** (o un cruce creíble en ≤ 3 años).'),
    r'roe': ('ROE', 'Utilidad neta ÷ patrimonio. Informativo en el método: ≥ 15% (financieras ≥ 10%), leído junto a la deuda para que no esté inflado por apalancamiento.'),
    r'piotroski|f-score': ('Piotroski F-Score', 'Puntaje de 0 a 9 que suma señales de rentabilidad, deuda y eficiencia del último año. El método exige **F ≥ 6**; una joya oculta o una empresa mediana, **F ≥ 8**.'),
    r'beneish|m-score': ('Beneish M-Score', 'Modelo que detecta probable manipulación contable con 8 ratios. El método exige **M ≤ −1,78** (joya oculta: **≤ −2,22**). Más negativo = más confiable.'),
    r'altman|z-score': ('Altman Z-Score', 'Mide el riesgo de quiebra. El método exige **Z ≥ 3** en tecnología y **≥ 1,8** en industriales y consumo; no aplica a financieras, BDC, utilities ni REIT.'),
    r'ebitda|deuda neta': ('Deuda neta / EBITDA', 'Años de EBITDA (ganancia operativa antes de depreciación) que tomaría pagar la deuda neta. El método exige **≤ 3x** (utilities y REIT ≤ 5,5x con cobertura de intereses ≥ 2,5x).'),
    r'flujo de caja libre|fcf': ('Flujo de caja libre', 'Caja que genera el negocio después de invertir en mantenerlo y crecer (flujo operativo − capex). El método exige que sea **positivo en los últimos 12 meses y en 3 de los últimos 5 años**.'),
    r'media m[oó]vil|sma|ema|media de 200|media de 50': ('Medias móviles', 'Promedio del precio de los últimos N días. La de 200 días marca la tendencia de largo plazo; la de 50, la de mediano.\n- En la puerta 4, lo ideal (informativo) es comprar **bajo las medias** de 20, 50 y 200.\n- La media de 30 semanas que deja de caer marca el fin de la fase 4 de Weinstein (una señal de caída agotada).'),
    r'atr|rango verdadero': ('ATR (Rango Verdadero Promedio)', 'Movimiento diario típico de una acción en dinero (promedio de 14 días). Sirve para saber cuánto «se mueve» normalmente y no asustarse por ruido.'),
    r'obv|on.balance': ('OBV (On-Balance Volume)', 'Suma el volumen de los días de subida y resta el de los de bajada. Si el precio cae pero el OBV sube (divergencia alcista), hay compradores entrando: señal de caída agotada.'),
    r'volumen relativo|volumen': ('Volumen relativo', 'Volumen de hoy ÷ su promedio de 50 sesiones. Sobre 1,5×, el movimiento del día tiene más convicción; bajo 0,7×, poca participación.'),
    r'divergencia': ('Divergencia alcista', 'El precio marca un mínimo más bajo, pero el RSI (o el OBV) marca uno más alto: la caída pierde fuerza. Es una de las señales de «caída agotada» que exige la puerta 4.'),
    r'weinstein|fase 4|fase 3': ('Fases de Weinstein', 'Ciclo de 4 fases según la media de 30 semanas: 1 base, 2 alza, 3 techo, 4 caída. El método compra cuando la fase 4 termina (media que deja de caer) y confirma ventas por precio con la fase 3.'),
    r'wyckoff|spring': ('Spring de Wyckoff', 'Rotura falsa bajo un soporte que se recupera rápido: atrapa a los vendedores y suele marcar el fin de una caída. Es otra señal de caída agotada de la puerta 4.'),
    r'joya oculta': ('Joya oculta', 'Candidata que pasa el filtro completo **con margen**: capitalización ≥ US\$2.000 M, Piotroski F ≥ 8, Beneish M ≤ −2,22 y **descuento ≥ 30%**. Tiene prioridad en el aporte y es la única forma de abrir una posición nueva, pero no salta el máximo de 10 posiciones ni la puerta 4.'),
    r'puertas?|embudo|filtro': ('Filtro único de compra (4 puertas)', '1. **Encaje:** acción ordinaria, cupo, capitalización ≥ US\$10.000 M, volumen ≥ US\$20 M diarios.\n2. **Calidad:** Piotroski, Beneish, Altman, ROIC > WACC, deuda/EBITDA ≤ 3x, flujo de caja libre.\n3. **Valoración:** descuento ≥ 20% vs el valor esperado del DCF (o PEG ≤ 1,5 con ≥ 10%) y asimetría ≥ 2:1.\n4. **Técnico (cuándo):** caída ≥ 20% desde el máximo, causa diagnosticada, caída agotada y RSI < 70.\nSi falla una métrica que bloquea, no se compra.'),
    r'pares?\b|en pares': ('Compras en pares', 'La meta de cada compra son **2 acciones**. Si el aporte alcanza para 1, se compra 1 y la segunda con el siguiente aporte; mientras un par está a medias, el aporte va primero a cerrarlo. Las ventas también son en pares.'),
    r'gatillos?': ('Gatillos de tesis', 'Cada posición tiene 3 gatillos medibles del **negocio** (hechos, no precio) más el G4 de integridad contable. Si uno se cumple, se revisa la tesis y puede tocar vender. Un stop de pérdida no es un motivo de venta del método.'),
    r'dca|costo promedio': ('DCA (aporte mensual)', 'Invertir un monto fijo cada mes sin importar el precio. Reduce el riesgo de entrar todo en un mal momento. En el método: CLP 400.000 ideal al mes ÷ dólar ÷ 1,0049 (comisión de compra de dólares).'),
    r'vix': ('VIX', 'Índice del miedo: volatilidad esperada del S&P 500 a 30 días. Bajo 15, calma; sobre 30, pánico (que suele dar oportunidades si la tesis sigue intacta). Ante pánico, el método espera 48 horas.'),
    r'dxy|[ií]ndice del d[oó]lar': ('DXY', 'Valor del dólar frente a 6 monedas fuertes. Un dólar fuerte suele pesar sobre las ganancias de empresas de EE.UU. que venden afuera y sobre los mercados emergentes.'),
    r'spread|cr[eé]dito': ('Spreads de crédito', 'Diferencia de tasa entre bonos de empresas y bonos del Tesoro. Si se ensancha, el mercado ve más riesgo de impagos: suele anticipar caídas de la bolsa.'),
    r'\bfed\b|tasa de inter[eé]s|tasas': ('Fed y tasas', 'La Reserva Federal fija la tasa de corto plazo de EE.UU. Tasas más bajas suelen subir las valoraciones (el DCF descuenta a menor tasa); tasas altas las bajan.'),
    r'beta': ('Beta', 'Cuánto se mueve una acción frente al mercado: beta 1,5 = se mueve 50% más que el S&P 500. En la puerta 4 la caída mínima exigida se ajusta por la beta de su sector (20% a 35%).'),
    r'dividendo|yield|retenci[oó]n|igc': ('Dividendos e impuestos', 'Los dividendos de EE.UU. pagan retención en origen (normalmente 15% con formulario W-8BEN para Chile) y en Chile tributan en el Impuesto Global Complementario, donde la retención puede usarse como crédito según tu caso. **Yield on cost** = dividendo anual ÷ tu costo promedio.'),
    r'p/e|per\b|precio.utilidad': ('P/E (precio / utilidad)', 'Cuántos años de utilidad pagas por la acción. En el método es informativo: no debe superar el percentil 80 de su historia de 5 años ni de su sector.'),
    r'ev/ebitda': ('EV/EBITDA', 'Valor de la empresa (acciones + deuda neta) ÷ EBITDA. Compara empresas con distinta deuda. Informativo en el método: ≤ percentil 80 de su historia y sector.'),
    r'asimetr[ií]a|pabrai': ('Asimetría (Pabrai)', '(Escenario optimista − precio) ÷ (precio − pesimista). El método exige **≥ 2 : 1**: que lo que puedes ganar sea al menos el doble de lo que puedes perder.'),
  };
}
