// Widgets de Material Design.
import 'package:flutter/material.dart';
// Reutilizamos la pantalla de análisis en modo cripto.
import 'stock_screen.dart';

/// Pantalla de cripto: delega en StockScreen con crypto=true.
/// (StockScreen -> MarketService.analyzeCrypto usa CryptoCompare vía proxy.)
class CryptoScreen extends StatelessWidget {
  // Símbolo de la cripto (BTC, ETH…).
  final String symbol;
  // Constructor.
  const CryptoScreen({super.key, required this.symbol});

  // Construye la UI delegando en la pantalla de análisis.
  @override
  Widget build(BuildContext context) {
    // Devuelve StockScreen marcando crypto=true (misma UI, otra fuente).
    return StockScreen(symbol: symbol.toUpperCase(), crypto: true);
  }
}
