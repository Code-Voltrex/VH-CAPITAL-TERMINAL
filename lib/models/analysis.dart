// Importa el modelo de cotización que forma parte del análisis.
import 'quote.dart';

/// Resultado del análisis técnico/fundamental de un activo.
class Analysis {
  // Cotización base (precio, cambio, volumen, logo…).
  final Quote quote;
  // RSI(14); null si no hay suficientes datos históricos.
  final double? rsi;
  // Media móvil simple de 50 periodos (null si falta data).
  final double? sma50;
  // Media móvil simple de 200 periodos (null si falta data).
  final double? sma200;
  // Serie de cierres cronológicos (para el mini-gráfico).
  final List<double> closes;
  // Fundamentales clave (pe, roe, deuda, dividendo, graham); pueden ser null.
  final Map<String, double?> fundamentals;
  // Tendencia textual: "Alcista" | "Bajista" | "Neutral".
  final String trend;
  // Texto del veredicto para el usuario.
  final String verdict;
  // Color del veredicto: 1=verde/alcista, -1=rojo/bajista, 0=ámbar/neutral.
  final int verdictColor;
  // Notas explicativas (RSI, volumen, medias, contexto macro).
  final List<String> notes;
  // Marca de tiempo (ms) del dato (viene de FMP); null si no hay.
  final int? dataTime;
  // Validación cruzada: true si el precio coincide entre fuentes (<2%),
  // false si difieren, null si solo hay una fuente.
  final bool? srcAgree;
  // Cantidad de fuentes que confirmaron el precio (1 o 2).
  final int srcCount;

  // Constructor: todos los campos son obligatorios al crear el análisis.
  Analysis({
    // Cotización asociada.
    required this.quote,
    // Valor de RSI.
    required this.rsi,
    // SMA50.
    required this.sma50,
    // SMA200.
    required this.sma200,
    // Cierres históricos.
    required this.closes,
    // Fundamentales.
    required this.fundamentals,
    // Tendencia.
    required this.trend,
    // Veredicto textual.
    required this.verdict,
    // Color del veredicto.
    required this.verdictColor,
    // Notas.
    required this.notes,
    // Marca de tiempo del dato (opcional; por defecto null).
    this.dataTime,
    // Acuerdo entre fuentes (opcional; por defecto null).
    this.srcAgree,
    // Número de fuentes (opcional; por defecto 1).
    this.srcCount = 1,
  });
}
