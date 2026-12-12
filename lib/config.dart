// Importa el paquete que lee variables desde el archivo .env.
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Configuración central de la app, leída del archivo .env.
/// Centraliza URLs y claves PÚBLICAS (Supabase anon + URL del proxy de datos).
class Config {
  // Lee un valor del .env por su clave; si no existe, devuelve cadena vacía.
  static String _get(String key) => dotenv.env[key] ?? '';

  // URL del proyecto Supabase (Back del diagrama). Viene de SUPABASE_URL.
  static String get supabaseUrl => _get('SUPABASE_URL');

  // Clave pública anon de Supabase. Viene de SUPABASE_ANON_KEY.
  static String get supabaseAnonKey => _get('SUPABASE_ANON_KEY');

  // Base del proxy de datos de mercado (caja "API"). Viene de MARKET_PROXY_BASE.
  static String get proxyBase => _get('MARKET_PROXY_BASE');

  // Construye la URL del logo de una cripto usando el símbolo (sin sufijo USD).
  static String cryptoLogo(String symbol) {
    // Quita un posible sufijo "USD" y pasa a minúsculas para el CDN de íconos.
    final s = symbol.toUpperCase().replaceAll('USD', '').toLowerCase();
    // Devuelve la URL del ícono en el CDN público de CoinCap.
    return 'https://assets.coincap.io/assets/icons/$s@2x.png';
  }
}
