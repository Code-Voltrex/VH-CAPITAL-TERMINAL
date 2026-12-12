/// Una compra del Journal DCA (mapea la tabla `transactions`).
class Tx {
  // Ticker comprado.
  final String ticker;
  // Fecha de la compra (texto ISO yyyy-MM-dd).
  final String fecha;
  // Cantidad de pares/acciones compradas.
  final double pares;
  // Precio al que se compró.
  final double precio;
  // Nota opcional.
  final String? nota;

  // Constructor.
  Tx({
    // Ticker.
    required this.ticker,
    // Fecha.
    required this.fecha,
    // Pares.
    required this.pares,
    // Precio.
    required this.precio,
    // Nota opcional.
    this.nota,
  });

  // Crea una Tx a partir de la fila de Supabase.
  factory Tx.fromJson(Map<String, dynamic> j) => Tx(
        // Ticker.
        ticker: (j['ticker'] ?? '').toString(),
        // Fecha (texto).
        fecha: (j['fecha'] ?? '').toString(),
        // Pares (num -> double, o 0).
        pares: (j['pares'] is num) ? (j['pares'] as num).toDouble() : 0,
        // Precio (num -> double, o 0).
        precio: (j['precio'] is num) ? (j['precio'] as num).toDouble() : 0,
        // Nota (o null).
        nota: j['nota']?.toString(),
      );

  // Monto total de la compra (pares * precio).
  double get monto => pares * precio;
}
