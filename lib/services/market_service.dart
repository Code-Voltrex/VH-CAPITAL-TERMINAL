// Cliente que llama al proxy (oculta las API keys en el servidor).
import 'api_client.dart';
// Cálculo de RSI y medias móviles.
import 'indicators.dart';
// Configuración (logos de cripto).
import '../config.dart';
// Modelo de cotización.
import '../models/quote.dart';
// Modelo de análisis.
import '../models/analysis.dart';

/// Servicio de datos de mercado. Usa LAS MISMAS fuentes del terminal web
/// (Finnhub para acciones, Yahoo para históricos, CryptoCompare para cripto),
/// todas a través del proxy. No usa datos mock.
class MarketService {
  // Convierte cualquier valor dinámico a double (0 si no se puede).
  static double _d(dynamic v) =>
      // Si es número lo pasa a double; si es texto intenta parsear; si no, 0.
      v == null ? 0 : (v is num ? v.toDouble() : double.tryParse('$v') ?? 0);

  // Igual que _d pero devuelve null en vez de 0 cuando no hay valor.
  static double? _dn(dynamic v) =>
      // Null si no hay dato; número o parseo si lo hay.
      v == null ? null : (v is num ? v.toDouble() : double.tryParse('$v'));

  // ===================== ACCIONES (Finnhub + Yahoo) =====================

  /// Obtiene el análisis completo de una ACCIÓN por su ticker.
  static Future<Analysis> analyzeStock(String symbol) async {
    // Normaliza el símbolo a mayúsculas.
    final sym = symbol.toUpperCase();
    // Pide en paralelo cotización, perfil, métricas y gráfico (más rápido).
    final results = await Future.wait([
      // Cotización en vivo de Finnhub.
      ApiClient.provider('finnhub', 'quote?symbol=$sym'),
      // Perfil (nombre, logo, industria) de Finnhub.
      ApiClient.provider('finnhub', 'stock/profile2?symbol=$sym'),
      // Métricas fundamentales de Finnhub.
      ApiClient.provider('finnhub', 'stock/metric?symbol=$sym&metric=all'),
      // Serie histórica + volumen desde Yahoo (passthrough).
      ApiClient.passthrough(
          'https://query1.finance.yahoo.com/v8/finance/chart/$sym?range=1y&interval=1d'),
      // FMP: cotización exacta (precio + timestamp) para la validación cruzada.
      ApiClient.provider('fmp', 'stable/quote?symbol=$sym'),
      // FMP: métricas TTM (nos da el Número de Graham).
      ApiClient.provider('fmp', 'stable/key-metrics-ttm?symbol=$sym'),
    ]);
    // Cotización (mapa con c,d,dp,h,l,o,pc).
    final q = (results[0] as Map?) ?? {};
    // Perfil (mapa con name, logo, finnhubIndustry).
    final p = (results[1] as Map?) ?? {};
    // Métricas (dentro de 'metric').
    final m = ((results[2] as Map?)?['metric'] as Map?) ?? {};
    // Respuesta de Yahoo (para closes, volumen y máx/mín anuales).
    final yahoo = results[3];
    // FMP cotización: viene como lista con un objeto (o vacía).
    final fq = (results[4] is List && (results[4] as List).isNotEmpty)
        // Toma el primer objeto de la lista.
        ? Map<String, dynamic>.from((results[4] as List).first)
        // Si no hay, mapa vacío.
        : <String, dynamic>{};
    // FMP métricas TTM: también viene como lista con un objeto.
    final fm = (results[5] is List && (results[5] as List).isNotEmpty)
        // Primer objeto.
        ? Map<String, dynamic>.from((results[5] as List).first)
        // Vacío si no hay.
        : <String, dynamic>{};
    // Precio según FMP (puede ser null si no vino).
    final fmpPrice = _dn(fq['price']);
    // Marca de tiempo de FMP en ms (el campo timestamp viene en segundos).
    final fmpTime =
        fq['timestamp'] is num ? (fq['timestamp'] as num).toInt() * 1000 : null;
    // Número de Graham (valor intrínseco aproximado) desde FMP.
    final graham = _dn(fm['grahamNumberTTM'] ?? fm['grahamNumber']);
    // Precio de Finnhub (para comparar con el de FMP).
    final finnhubPrice = _d(q['c']);
    // Resultado de la validación cruzada (null si solo hay una fuente).
    bool? srcAgree;
    // Cantidad de fuentes que confirmaron el precio (por defecto 1).
    int srcCount = 1;
    // Si ambos precios existen, evaluamos si coinciden dentro del 2%.
    if (fmpPrice != null && fmpPrice > 0 && finnhubPrice > 0) {
      // Acuerdo si la diferencia relativa es menor al 2%.
      srcAgree = ((finnhubPrice - fmpPrice).abs() / finnhubPrice) < 0.02;
      // Dos fuentes (Finnhub + FMP) confirmaron el precio.
      srcCount = 2;
    }
    // Marca de tiempo del dato: la de FMP si existe, si no la hora actual.
    final dataTime = fmpTime ?? DateTime.now().millisecondsSinceEpoch;

    // Extrae el bloque principal del chart de Yahoo (si existe).
    final res = (((yahoo?['chart']?['result']) as List?)?.isNotEmpty ?? false)
        // Toma el primer resultado del array.
        ? yahoo['chart']['result'][0]
        // Si no hay, null.
        : null;
    // Metadatos del chart (precio, volumen, máximos anuales).
    final meta = (res?['meta'] as Map?) ?? {};
    // Lista de cierres del último año (puede tener nulos que filtramos).
    final closes = <double>[];
    // Intenta leer el array de cierres de la estructura de Yahoo.
    final rawCloses =
        res?['indicators']?['quote']?[0]?['close'] as List?; // cierres crudos
    // Si hay cierres, los limpia (quita nulos) y los agrega como double.
    if (rawCloses != null) {
      // Recorre cada cierre.
      for (final c in rawCloses) {
        // Solo agrega los que sean numéricos (descarta nulos).
        if (c is num) closes.add(c.toDouble());
      }
    }

    // Precio: usa el de Finnhub 'c'; si es 0, cae al último cierre de Yahoo.
    final price = _d(q['c']) != 0
        // Precio de Finnhub.
        ? _d(q['c'])
        // Último cierre disponible o 0.
        : (closes.isNotEmpty ? closes.last : 0);
    // Construye la cotización combinando Finnhub (precio/cambio) y Yahoo (volumen/rango).
    final quote = Quote(
      // Símbolo consultado.
      symbol: sym,
      // Nombre de la empresa (perfil) o el símbolo si falta.
      name: (p['name'] ?? sym).toString(),
      // Precio calculado arriba.
      price: price.toDouble(),
      // Cambio absoluto del día (Finnhub 'd').
      change: _d(q['d']),
      // Cambio porcentual del día (Finnhub 'dp').
      changePct: _d(q['dp']),
      // Volumen: de los metadatos de Yahoo.
      volume: _d(meta['regularMarketVolume']),
      // Logo de la empresa (Finnhub); puede ser null.
      logo: (p['logo'] != null && '${p['logo']}'.isNotEmpty)
          ? p['logo'].toString()
          : null,
      // Mínimo del día (Finnhub 'l').
      dayLow: _dn(q['l']),
      // Máximo del día (Finnhub 'h').
      dayHigh: _dn(q['h']),
      // Mínimo de 52 semanas (Yahoo meta).
      yearLow: _dn(meta['fiftyTwoWeekLow']),
      // Máximo de 52 semanas (Yahoo meta).
      yearHigh: _dn(meta['fiftyTwoWeekHigh']),
    );

    // Fundamentales seleccionados desde las métricas de Finnhub.
    final fundamentals = <String, double?>{
      // P/E TTM.
      'pe': _dn(m['peTTM'] ?? m['peBasicExclExtraTTM']),
      // ROE TTM.
      'roe': _dn(m['roeTTM']),
      // Deuda/Patrimonio.
      'deuda': _dn(m['totalDebt/totalEquityQuarterly'] ??
          m['longTermDebt/equityQuarterly']),
      // Rendimiento por dividendo.
      'dividendo': _dn(m['currentDividendYieldTTM'] ??
          m['dividendYieldIndicatedAnnual']),
      // Número de Graham (valor intrínseco aproximado), desde FMP.
      'graham': graham,
    };

    // Construye y devuelve el análisis (indicadores + veredicto + validación FMP).
    return _buildAnalysis(quote, closes, fundamentals,
        // Marca de tiempo del dato (FMP).
        dataTime: dataTime,
        // Acuerdo entre fuentes.
        srcAgree: srcAgree,
        // Cantidad de fuentes.
        srcCount: srcCount);
  }

  // ===================== CRIPTO (CryptoCompare) =====================

  /// Obtiene el análisis completo de una CRIPTO por su símbolo (BTC, ETH…).
  static Future<Analysis> analyzeCrypto(String symbol) async {
    // Normaliza y quita un posible sufijo USD (CryptoCompare usa solo BTC).
    final sym = symbol.toUpperCase().replaceAll('USD', '');
    // Pide en paralelo la cotización y el histórico diario.
    final results = await Future.wait([
      // Precio/cambio/volumen 24h.
      ApiClient.provider('crypto', 'data/pricemultifull?fsyms=$sym&tsyms=USD'),
      // Histórico de 200 días para RSI/medias.
      ApiClient.provider('crypto', 'data/v2/histoday?fsym=$sym&tsym=USD&limit=200'),
    ]);
    // Bloque RAW con los datos de la moneda en USD.
    final raw = (((results[0] as Map?)?['RAW'] as Map?)?[sym] as Map?)?['USD']
            as Map? ?? // intenta navegar RAW[sym][USD]
        {}; // si algo falta, mapa vacío
    // Array de datos históricos (cada elemento tiene 'close').
    final hist = ((results[1] as Map?)?['Data'] as Map?)?['Data'] as List?; // días
    // Lista de cierres cronológicos.
    final closes = <double>[];
    // Si hay histórico, agrega los cierres positivos.
    if (hist != null) {
      // Recorre cada día.
      for (final e in hist) {
        // Lee el cierre del día.
        final c = (e as Map)['close'];
        // Solo agrega cierres numéricos > 0.
        if (c is num && c > 0) closes.add(c.toDouble());
      }
    }
    // Precio actual (RAW PRICE) o último cierre si falta.
    final price = _d(raw['PRICE']) != 0
        ? _d(raw['PRICE'])
        : (closes.isNotEmpty ? closes.last : 0);
    // Construye la cotización de la cripto.
    final quote = Quote(
      // Símbolo (BTC, ETH…).
      symbol: sym,
      // Nombre = símbolo (CryptoCompare no da nombre aquí).
      name: sym,
      // Precio.
      price: price.toDouble(),
      // Cambio absoluto 24h.
      change: _d(raw['CHANGE24HOUR']),
      // Cambio porcentual 24h.
      changePct: _d(raw['CHANGEPCT24HOUR']),
      // Volumen 24h (en USD).
      volume: _d(raw['VOLUME24HOURTO']),
      // Logo desde el CDN de CoinCap.
      logo: Config.cryptoLogo(sym),
      // Mínimo 24h.
      dayLow: _dn(raw['LOW24HOUR']),
      // Máximo 24h.
      dayHigh: _dn(raw['HIGH24HOUR']),
      // CryptoCompare no da rango anual en esta llamada.
      yearLow: null,
      // Idem máximo anual.
      yearHigh: null,
    );
    // Construye el análisis (sin fundamentales en cripto).
    return _buildAnalysis(quote, closes, <String, double?>{});
  }

  // ===================== CONSULTA LIGERA (para listas) =====================

  /// Devuelve precio, cambio% y RSI de una acción (rápido, para la watchlist).
  static Future<Map<String, double?>> priceAndRsi(String symbol) async {
    // Normaliza el símbolo.
    final sym = symbol.toUpperCase();
    // Pide en paralelo la cotización (Finnhub) y 6 meses de cierres (Yahoo).
    final results = await Future.wait([
      // Cotización actual.
      ApiClient.provider('finnhub', 'quote?symbol=$sym'),
      // Cierres de 6 meses para calcular el RSI.
      ApiClient.passthrough(
          'https://query1.finance.yahoo.com/v8/finance/chart/$sym?range=6mo&interval=1d'),
    ]);
    // Mapa de la cotización.
    final q = (results[0] as Map?) ?? {};
    // Respuesta de Yahoo.
    final yahoo = results[1];
    // Bloque principal del chart (o null).
    final res = (((yahoo?['chart']?['result']) as List?)?.isNotEmpty ?? false)
        // Primer resultado.
        ? yahoo['chart']['result'][0]
        // Null si no hay.
        : null;
    // Lista de cierres.
    final closes = <double>[];
    // Array crudo de cierres de Yahoo.
    final rawCloses = res?['indicators']?['quote']?[0]?['close'] as List?;
    // Limpia y agrega los cierres numéricos.
    if (rawCloses != null) {
      // Recorre los cierres.
      for (final c in rawCloses) {
        // Agrega solo los numéricos.
        if (c is num) closes.add(c.toDouble());
      }
    }
    // Devuelve precio, cambio% y RSI.
    return {
      // Precio actual (Finnhub 'c').
      'price': _d(q['c']),
      // Cambio porcentual del día (Finnhub 'dp').
      'changePct': _d(q['dp']),
      // RSI(14) calculado con los cierres.
      'rsi': Indicators.rsi(closes, 14),
    };
  }

  /// Top del día: mayores subidas o caídas (screener predefinido de Yahoo).
  /// [scrId] = 'day_gainers' (subidas) o 'day_losers' (caídas).
  static Future<List<Map<String, dynamic>>> movers(String scrId) async {
    // Llama al screener predefinido de Yahoo (passthrough).
    final j = await ApiClient.passthrough(
        'https://query1.finance.yahoo.com/v1/finance/screener/predefined/saved?count=25&scrIds=$scrId');
    // Extrae el array de cotizaciones (o null).
    final quotes = (((j?['finance']?['result']) as List?)?.isNotEmpty ?? false)
        // Primer resultado -> lista de quotes.
        ? (j['finance']['result'][0]['quotes'] as List?)
        // Null si no vino.
        : null;
    // Si no hay quotes, lista vacía.
    if (quotes == null) return [];
    // Acumulador de resultados.
    final out = <Map<String, dynamic>>[];
    // Recorre cada cotización.
    for (final e in quotes) {
      // Mapa de la cotización.
      final m = Map<String, dynamic>.from(e as Map);
      // Solo acciones (descarta ETFs/otros).
      if (m['quoteType'] != 'EQUITY') continue;
      // Agrega los campos útiles.
      out.add({
        // Símbolo.
        'symbol': (m['symbol'] ?? '').toString(),
        // Nombre corto (o largo, o el símbolo).
        'name': (m['shortName'] ?? m['longName'] ?? m['symbol'] ?? '').toString(),
        // Precio actual.
        'price': _d(m['regularMarketPrice']),
        // Cambio porcentual del día.
        'changePct': _d(m['regularMarketChangePercent']),
      });
    }
    // Devuelve como máximo 15.
    return out.take(15).toList();
  }

  // ===================== LÓGICA DE ANÁLISIS COMÚN =====================

  // Calcula indicadores y arma el veredicto a partir de la cotización y cierres.
  // dataTime/srcAgree/srcCount vienen de FMP (validación cruzada); opcionales.
  static Analysis _buildAnalysis(
      Quote q, List<double> closes, Map<String, double?> fundamentals,
      {int? dataTime, bool? srcAgree, int srcCount = 1}) {
    // RSI de 14 periodos (o null si faltan datos).
    final rsi = Indicators.rsi(closes, 14);
    // Media móvil de 50.
    final sma50 = Indicators.sma(closes, 50);
    // Media móvil de 200.
    final sma200 = Indicators.sma(closes, 200);
    // Precio actual (para comparar con las medias).
    final p = q.price;
    // Tendencia por defecto: neutral.
    var trend = 'Neutral';
    // Color del veredicto por defecto: 0 (ámbar/neutral).
    var vc = 0;
    // Si tenemos ambas medias, evaluamos el cruce precio/medias.
    if (sma50 != null && sma200 != null) {
      // Precio sobre ambas y 50>200 => tendencia alcista.
      if (p > sma50 && sma50 > sma200) {
        // Marca alcista.
        trend = 'Alcista';
        // Color verde.
        vc = 1;
        // Precio bajo ambas y 50<200 => tendencia bajista.
      } else if (p < sma50 && sma50 < sma200) {
        // Marca bajista.
        trend = 'Bajista';
        // Color rojo.
        vc = -1;
      }
    }
    // Lista de notas explicativas para el usuario.
    final notes = <String>[];
    // Nota de RSI según zona (sobrecompra/sobreventa/neutral).
    if (rsi != null) {
      // Sobrecompra.
      if (rsi >= 70) {
        // Agrega nota de riesgo de corrección.
        notes.add('RSI ${rsi.toStringAsFixed(0)}: sobrecompra — riesgo de corrección.');
        // Sobreventa.
      } else if (rsi <= 30) {
        // Agrega nota de posible acumulación.
        notes.add('RSI ${rsi.toStringAsFixed(0)}: sobreventa — posible zona de acumulación.');
        // Zona media.
      } else {
        // Agrega nota de RSI neutral.
        notes.add('RSI ${rsi.toStringAsFixed(0)}: zona neutral.');
      }
    }
    // Nota de volumen (tu preferencia fija de incluir volumen).
    notes.add('Volumen: ${_fmtVol(q.volume)} — compáralo con su promedio para validar el movimiento.');
    // Nota de precio vs medias, si existen.
    if (sma50 != null && sma200 != null) {
      // Agrega la comparación de precio con SMA50/200.
      notes.add('Precio \$${p.toStringAsFixed(2)} vs SMA50 \$${sma50.toStringAsFixed(2)} y SMA200 \$${sma200.toStringAsFixed(2)}.');
    }
    // Nota de contexto macro (tu preferencia fija de incluir macro).
    notes.add('Contexto macro: revisa Fed, inflación, DXY y VIX antes de asignar el DCA del mes.');
    // Nota del Número de Graham (valor intrínseco) y margen vs precio, si existe.
    final gr = fundamentals['graham'];
    // Solo si hay un Graham válido y positivo.
    if (gr != null && gr > 0 && q.price > 0) {
      // Margen de seguridad = (Graham - precio) / precio, en %.
      final ms = ((gr - q.price) / q.price) * 100;
      // Agrega la nota con el valor de Graham y el margen.
      notes.add(
          'Número de Graham \$${gr.toStringAsFixed(2)} — margen ${ms >= 0 ? '+' : ''}${ms.toStringAsFixed(0)}% vs precio.');
    }
    // Texto del veredicto según la tendencia detectada.
    final verdict = vc > 0
        // Caso alcista.
        ? 'Tendencia alcista. Si tu tesis a 20 años sigue intacta, es candidata para el DCA en pares.'
        // Casos bajista o neutral.
        : vc < 0
            // Bajista.
            ? 'Tendencia bajista. Prudencia: espera estabilización o zona de sobreventa antes de acumular.'
            // Neutral.
            : 'Sin tendencia clara. Observa RSI y volumen; decide con el contexto macro.';
    // Devuelve el objeto Analysis con todo calculado.
    return Analysis(
      // Cotización.
      quote: q,
      // RSI.
      rsi: rsi,
      // SMA50.
      sma50: sma50,
      // SMA200.
      sma200: sma200,
      // Cierres (para el gráfico).
      closes: closes,
      // Fundamentales (incluye el Número de Graham).
      fundamentals: fundamentals,
      // Tendencia.
      trend: trend,
      // Veredicto textual.
      verdict: verdict,
      // Color del veredicto.
      verdictColor: vc,
      // Notas.
      notes: notes,
      // Marca de tiempo del dato (FMP) o ahora.
      dataTime: dataTime,
      // Acuerdo entre fuentes (null en cripto).
      srcAgree: srcAgree,
      // Cantidad de fuentes que confirmaron el precio.
      srcCount: srcCount,
    );
  }

  // Formatea un volumen grande a K/M/B para mostrarlo compacto.
  static String _fmtVol(double v) {
    // Miles de millones.
    if (v >= 1e9) return '${(v / 1e9).toStringAsFixed(2)} B';
    // Millones.
    if (v >= 1e6) return '${(v / 1e6).toStringAsFixed(2)} M';
    // Miles.
    if (v >= 1e3) return '${(v / 1e3).toStringAsFixed(1)} K';
    // Valor tal cual.
    return v.toStringAsFixed(0);
  }
}
