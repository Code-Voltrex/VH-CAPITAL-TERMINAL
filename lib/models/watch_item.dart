/// Un elemento de la watchlist (candidata a comprar), mapea la tabla `watchlist`.
class WatchItem {
  // Ticker de la acción candidata (p.ej. NVDA).
  final String ticker;
  // Precio objetivo de entrada (columna precio_objetivo); opcional.
  final double? target;
  // Alerta de RSI ≤ este valor (columna alerta_rsi); opcional.
  final double? rsiAlert;

  // Constructor: ticker obligatorio; objetivo y alerta opcionales.
  WatchItem({
    // Asigna el ticker.
    required this.ticker,
    // Precio objetivo (opcional).
    this.target,
    // Alerta de RSI (opcional).
    this.rsiAlert,
  });

  // Crea un WatchItem a partir de la fila de Supabase.
  factory WatchItem.fromJson(Map<String, dynamic> j) => WatchItem(
        // Lee el ticker.
        ticker: (j['ticker'] ?? '').toString(),
        // Lee el precio objetivo (num -> double, o null).
        target: j['precio_objetivo'] is num
            ? (j['precio_objetivo'] as num).toDouble()
            : null,
        // Lee la alerta de RSI (num -> double, o null).
        rsiAlert: j['alerta_rsi'] is num
            ? (j['alerta_rsi'] as num).toDouble()
            : null,
      );
}
