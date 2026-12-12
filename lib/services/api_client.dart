// Utilidades para codificar/decodificar JSON.
import 'dart:convert';
// Cliente HTTP para hacer peticiones GET.
import 'package:http/http.dart' as http;
// Configuración (nos da la URL base del proxy desde el .env).
import '../config.dart';

/// Cliente que habla con el PROXY de datos (mismo contrato que /api/market).
/// El proxy oculta las API keys reales del lado del servidor.
class ApiClient {
  // Timeout máximo por petición para no colgar la UI.
  static const _timeout = Duration(seconds: 20);

  /// Modo "provider": /api/market?provider=<finnhub|crypto>&path=<ruta>
  /// [provider] es el proveedor (finnhub, crypto) y [path] la ruta sin la key.
  static Future<dynamic> provider(String provider, String path) {
    // Arma la URL del proxy con el proveedor y la ruta codificada.
    final url =
        '${Config.proxyBase}?provider=$provider&path=${Uri.encodeComponent(path)}';
    // Reutiliza el método interno de GET+JSON.
    return _getJson(url);
  }

  /// Modo "passthrough": /api/market?u=<URL completa permitida (Yahoo)>
  /// Se usa para Yahoo Finance (sin key), pasando la URL completa.
  static Future<dynamic> passthrough(String fullUrl) {
    // Arma la URL del proxy con la URL destino codificada en el parámetro u.
    final url = '${Config.proxyBase}?u=${Uri.encodeComponent(fullUrl)}';
    // Reutiliza el método interno de GET+JSON.
    return _getJson(url);
  }

  // Hace la petición GET, valida el estado y decodifica el cuerpo JSON.
  static Future<dynamic> _getJson(String url) async {
    // Ejecuta el GET pidiendo respuesta JSON, con timeout.
    final res = await http
        .get(Uri.parse(url), headers: {'Accept': 'application/json'})
        .timeout(_timeout);
    // Si el servidor no respondió 200, lanzamos un error legible.
    if (res.statusCode != 200) {
      // Excepción con el código de estado para depurar.
      throw Exception('Error ${res.statusCode} al consultar datos');
    }
    // Convierte el texto de respuesta en objetos Dart (Map/List).
    return jsonDecode(res.body);
  }
}
