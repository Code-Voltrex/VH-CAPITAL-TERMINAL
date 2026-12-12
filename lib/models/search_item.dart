/// Un elemento del historial de búsqueda (acción o cripto) con su icono.
class SearchItem {
  // Símbolo buscado (en mayúsculas).
  final String symbol;
  // Tipo de activo: 'stock' o 'crypto'.
  final String type;
  // URL del logo del activo (opcional; se muestra en el chip del historial).
  final String? logo;
  // Marca de tiempo (ms) de cuándo se buscó, para ordenar por recientes.
  final int ts;

  // Constructor: symbol y type son obligatorios; logo y ts opcionales.
  SearchItem({
    // Asigna el símbolo.
    required this.symbol,
    // Asigna el tipo.
    required this.type,
    // Logo opcional.
    this.logo,
    // Timestamp opcional…
    int? ts,
  }) : ts = ts ?? DateTime.now().millisecondsSinceEpoch; // …por defecto, ahora.

  // Serializa el objeto a un Map para guardarlo como JSON.
  Map<String, dynamic> toJson() =>
      // Devuelve un mapa con todos los campos.
      {'symbol': symbol, 'type': type, 'logo': logo, 'ts': ts};

  // Crea un SearchItem a partir de un Map (al leer del almacenamiento).
  factory SearchItem.fromJson(Map<String, dynamic> j) => SearchItem(
        // Lee el símbolo (o cadena vacía si falta).
        symbol: (j['symbol'] ?? '').toString(),
        // Lee el tipo (o 'stock' por defecto).
        type: (j['type'] ?? 'stock').toString(),
        // Lee el logo (puede ser null).
        logo: j['logo']?.toString(),
        // Lee el timestamp si es entero; si no, null (se pondrá "ahora").
        ts: (j['ts'] is int) ? j['ts'] as int : null,
      );
}
