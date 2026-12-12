// Para codificar/decodificar la lista como JSON.
import 'dart:convert';
// ChangeNotifier: permite avisar a la UI cuando cambia el historial.
import 'package:flutter/foundation.dart';
// Almacenamiento clave-valor local en el dispositivo.
import 'package:shared_preferences/shared_preferences.dart';
// Modelo de cada elemento del historial.
import '../models/search_item.dart';

/// Historial de búsqueda persistente (por dispositivo).
/// Cada activo buscado se guarda con su icono y puede borrarse con la "×".
class SearchHistory extends ChangeNotifier {
  // Constructor privado (patrón singleton).
  SearchHistory._();
  // Única instancia compartida en toda la app.
  static final SearchHistory instance = SearchHistory._();

  // Clave con la que se guarda el historial en el almacenamiento local.
  static const _key = 'tan_search_hist_v1';
  // Máximo de elementos que se conservan.
  static const _max = 30;
  // Lista interna de elementos del historial.
  List<SearchItem> _items = [];
  // Getter de solo lectura para que la UI lea la lista sin modificarla.
  List<SearchItem> get items => List.unmodifiable(_items);

  // Carga el historial guardado al iniciar la app.
  Future<void> load() async {
    // Obtiene la instancia de SharedPreferences.
    final prefs = await SharedPreferences.getInstance();
    // Lee la cadena JSON guardada (o null si no hay).
    final raw = prefs.getString(_key);
    // Si existe algo guardado, intenta parsearlo.
    if (raw != null) {
      // Protege el parseo con try/catch por si el dato está corrupto.
      try {
        // Decodifica el JSON a una lista dinámica.
        final list = jsonDecode(raw) as List;
        // Convierte cada elemento en SearchItem.
        _items = list
            .map((e) => SearchItem.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        // Si falla, deja el historial vacío.
      } catch (_) {
        // Reinicia a lista vacía.
        _items = [];
      }
    }
    // Avisa a la UI que hay datos (para redibujar).
    notifyListeners();
  }

  // Guarda la lista actual en el almacenamiento local.
  Future<void> _persist() async {
    // Obtiene SharedPreferences.
    final prefs = await SharedPreferences.getInstance();
    // Serializa la lista a JSON y la guarda bajo la clave.
    await prefs.setString(
        _key, jsonEncode(_items.map((e) => e.toJson()).toList()));
  }

  /// Añade (o mueve al frente) un símbolo buscado, con su tipo y logo.
  Future<void> add(String symbol, String type, {String? logo}) async {
    // Normaliza el símbolo a mayúsculas.
    final s = symbol.toUpperCase();
    // Quita cualquier repetido para no duplicar en el historial.
    _items.removeWhere((e) => e.symbol == s);
    // Inserta el nuevo elemento al principio (el más reciente primero).
    _items.insert(0, SearchItem(symbol: s, type: type, logo: logo));
    // Si se pasa del máximo, recorta la lista.
    if (_items.length > _max) _items = _items.sublist(0, _max);
    // Persiste el cambio.
    await _persist();
    // Notifica a la UI.
    notifyListeners();
  }

  /// Elimina UN solo elemento del historial (al pulsar la "×").
  Future<void> remove(String symbol) async {
    // Quita el elemento cuyo símbolo coincide.
    _items.removeWhere((e) => e.symbol == symbol.toUpperCase());
    // Persiste el cambio.
    await _persist();
    // Notifica a la UI.
    notifyListeners();
  }

  /// Borra todo el historial (botón "Borrar todo").
  Future<void> clear() async {
    // Vacía la lista.
    _items = [];
    // Persiste el cambio.
    await _persist();
    // Notifica a la UI.
    notifyListeners();
  }
}
