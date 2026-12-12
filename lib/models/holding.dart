/// Una posición de la cartera (mapea la tabla `holdings`).
class Holding {
  // Ticker de la posición (p.ej. NVDA).
  final String ticker;
  // Nombre de la empresa (opcional).
  final String? nombre;
  // Sector (opcional).
  final String? sector;
  // Cantidad de acciones que tienes.
  final double cantidad;
  // Precio promedio de compra (costo promedio).
  final double precioCompra;

  // Constructor: ticker/cantidad/precioCompra son los esenciales.
  Holding({
    // Ticker.
    required this.ticker,
    // Cantidad de acciones.
    required this.cantidad,
    // Costo promedio.
    required this.precioCompra,
    // Nombre (opcional).
    this.nombre,
    // Sector (opcional).
    this.sector,
  });

  // Crea un Holding a partir de la fila de Supabase.
  factory Holding.fromJson(Map<String, dynamic> j) => Holding(
        // Ticker.
        ticker: (j['ticker'] ?? '').toString(),
        // Nombre (o null).
        nombre: j['nombre']?.toString(),
        // Sector (o null).
        sector: j['sector']?.toString(),
        // Cantidad (num -> double, o 0).
        cantidad: (j['cantidad'] is num) ? (j['cantidad'] as num).toDouble() : 0,
        // Precio de compra (num -> double, o 0).
        precioCompra: (j['precio_compra'] is num)
            ? (j['precio_compra'] as num).toDouble()
            : 0,
      );

  // Costo total invertido en esta posición (cantidad * costo promedio).
  double get invertido => cantidad * precioCompra;

  // Precio objetivo de consolidación al +[pct]% sobre el costo promedio.
  double objetivo(double pct) => precioCompra * (1 + pct / 100);
}
