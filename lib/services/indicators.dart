/// Cálculo de indicadores técnicos a partir de cierres cronológicos.
class Indicators {
  /// RSI de Wilder (por defecto de 14 periodos). Devuelve null si faltan datos.
  static double? rsi(List<double> closes, [int period = 14]) {
    // Necesitamos al menos period+1 cierres para calcular el primer promedio.
    if (closes.length < period + 1) return null;
    // Acumulador de ganancias del primer tramo.
    double gain = 0;
    // Acumulador de pérdidas del primer tramo.
    double loss = 0;
    // Recorre los primeros 'period' cambios para el promedio inicial.
    for (var i = 1; i <= period; i++) {
      // Diferencia entre el cierre actual y el anterior.
      final ch = closes[i] - closes[i - 1];
      // Si sube, suma a ganancias; si baja, suma su valor absoluto a pérdidas.
      if (ch >= 0) {
        // Acumula ganancia.
        gain += ch;
      } else {
        // Acumula pérdida (positiva).
        loss -= ch;
      }
    }
    // Promedio inicial de ganancias.
    double avgGain = gain / period;
    // Promedio inicial de pérdidas.
    double avgLoss = loss / period;
    // Suaviza los promedios con el resto de la serie (método de Wilder).
    for (var i = period + 1; i < closes.length; i++) {
      // Cambio del día.
      final ch = closes[i] - closes[i - 1];
      // Ganancia del día (0 si bajó).
      final g = ch >= 0 ? ch : 0.0;
      // Pérdida del día (0 si subió).
      final l = ch < 0 ? -ch : 0.0;
      // Nuevo promedio de ganancias suavizado.
      avgGain = (avgGain * (period - 1) + g) / period;
      // Nuevo promedio de pérdidas suavizado.
      avgLoss = (avgLoss * (period - 1) + l) / period;
    }
    // Si no hubo pérdidas, el RSI es 100 (evita división por cero).
    if (avgLoss == 0) return 100;
    // Fuerza relativa = ganancia media / pérdida media.
    final rs = avgGain / avgLoss;
    // Fórmula del RSI a partir de RS.
    return 100 - (100 / (1 + rs));
  }

  /// Media móvil simple de los últimos [n] cierres (o menos si no hay tantos).
  static double? sma(List<double> closes, int n) {
    // Sin datos no hay media.
    if (closes.isEmpty) return null;
    // Usa n, pero no más que la cantidad disponible.
    final k = n > closes.length ? closes.length : n;
    // Acumulador de la suma.
    double s = 0;
    // Suma los últimos k cierres.
    for (var i = closes.length - k; i < closes.length; i++) {
      // Agrega el cierre i.
      s += closes[i];
    }
    // Divide por la cantidad para obtener el promedio.
    return s / k;
  }
}
