/// Cotización de un activo (acción o cripto), agnóstica de la fuente.
/// La llena `MarketService` a partir de Finnhub / Yahoo / CryptoCompare.
class Quote {
  // Símbolo del activo (p.ej. AAPL, BTCUSD).
  final String symbol;
  // Nombre legible de la empresa/cripto.
  final String name;
  // Precio actual.
  final double price;
  // Cambio absoluto del día.
  final double change;
  // Cambio porcentual del día.
  final double changePct;
  // Volumen negociado (del día).
  final double volume;
  // URL del logo (Finnhub para acciones, CoinCap para cripto); puede ser null.
  final String? logo;
  // Mínimo del día (opcional).
  final double? dayLow;
  // Máximo del día (opcional).
  final double? dayHigh;
  // Mínimo de 52 semanas (opcional).
  final double? yearLow;
  // Máximo de 52 semanas (opcional).
  final double? yearHigh;

  // Constructor: symbol/name/price/change/changePct/volume son obligatorios.
  Quote({
    // Asigna el símbolo.
    required this.symbol,
    // Asigna el nombre.
    required this.name,
    // Asigna el precio.
    required this.price,
    // Asigna el cambio absoluto.
    required this.change,
    // Asigna el cambio porcentual.
    required this.changePct,
    // Asigna el volumen.
    required this.volume,
    // Logo opcional.
    this.logo,
    // Mínimo del día opcional.
    this.dayLow,
    // Máximo del día opcional.
    this.dayHigh,
    // Mínimo anual opcional.
    this.yearLow,
    // Máximo anual opcional.
    this.yearHigh,
  });

  // Devuelve true si el activo sube (cambio >= 0), para colorear en la UI.
  bool get up => change >= 0;
}
