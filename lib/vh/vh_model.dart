// Modelo y servicio del módulo VH Capital.
// Lee el paquete de datos que sube «_build app vh.py» a Supabase (tabla vh_snapshot),
// lo guarda en el teléfono para verlo sin conexión y refresca precios en vivo de Yahoo.
// Codificación/decodificación JSON.
import 'dart:convert';
// ChangeNotifier para avisar a las pantallas cuando cambian los datos.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
// Cliente HTTP (precios en vivo).
import 'package:http/http.dart' as http;
// Almacenamiento local (caché, gatillos marcados, pausa de 48 h).
import 'package:shared_preferences/shared_preferences.dart';
// Cliente de Supabase ya inicializado.
import 'package:supabase_flutter/supabase_flutter.dart';
// Proxy de datos de la Terminal (respaldo para la web).
import '../services/api_client.dart';
// Utilidades de números.
import 'vh_util.dart';

/// Una posición de la cartera con sus cifras calculadas.
class Pos {
  // Datos crudos del paquete.
  final Map<String, dynamic> m;
  // Precio en vivo (si se pidió) y su cambio del día.
  double? vivo, vivoCh;
  // Constructor desde el mapa JSON.
  Pos(this.m);
  // Ticker.
  String get tk => m['tk'] as String;
  // Empresa.
  String get e => (m['e'] ?? '') as String;
  // Acciones que tienes (de operaciones.csv).
  double get acc => toD(m['acc']) ?? 0;
  // Costo promedio.
  double get costo => toD(m['costo']) ?? 0;
  // Precio: en vivo si existe; si no, el del paquete.
  double get px => vivo ?? toD(m['px']) ?? 0;
  // Cambio del día.
  double? get ch => vivo != null ? vivoCh : toD(m['ch']);
  // Valor de mercado.
  double get valor => acc * px;
  // Costo total.
  double get costoTotal => acc * costo;
  // Ganancia en US$.
  double get pnl => valor - costoTotal;
  // Ganancia en %.
  double get pnlPct => costo == 0 ? 0 : px / costo - 1;
  // Valor esperado del DCF del método.
  double? get ve => toD(m['ve']);
  // Descuento frente al valor esperado.
  double? get desc => ve == null ? null : 1 - px / ve!;
  // Precio de venta 1 (VE × 1,35) y 2 (VE × 1,55).
  double? get venta1 => ve == null ? null : ve! * 1.35;
  double? get venta2 => ve == null ? null : ve! * 1.55;
  // Color de marca del ticker.
  Color get color => hexColor(m['color'] as String?);
  // Serie de cierres para el mini gráfico.
  List<double> get spark =>
      ((m['spark'] as List?) ?? []).map((x) => toD(x) ?? 0).toList();
  // Acceso rápido a cualquier campo numérico.
  double? n(String k) => toD(m[k]);
  // Acceso rápido a cualquier campo de texto.
  String? s(String k) => m[k]?.toString();
}

/// Estado compartido del módulo (lo escuchan todas las pestañas).
class VhModelo extends ChangeNotifier {
  // Paquete de datos completo (null mientras carga).
  Map<String, dynamic>? d;
  // Fecha de subida a Supabase.
  DateTime? subido;
  // ¿Se mostró desde la copia guardada por falta de conexión?
  bool sinConexion = false;
  // ¿Está cargando?
  bool cargando = false;
  // Mensaje de error, si lo hay.
  String? error;
  // Posiciones calculadas.
  List<Pos> pos = [];
  // Hora de los precios en vivo (null = precios del paquete).
  DateTime? horaVivo;
  // Preferencias locales.
  SharedPreferences? _sp;

  // Clave de la caché local.
  static const _kCache = 'vh_cache_v1';

  // Valor total en acciones.
  double get valor => pos.fold(0, (a, p) => a + p.valor);
  // Costo total.
  double get costo => pos.fold(0, (a, p) => a + p.costoTotal);
  // Efectivo estimado [E].
  double get efectivo => toD(d?['efectivo']) ?? 0;

  // Lista de mapas de una clave del paquete.
  List<Map<String, dynamic>> lista(String k) => ((d?[k] as List?) ?? [])
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();
  // Mapa de una clave del paquete.
  Map<String, dynamic> mapa(String k) =>
      Map<String, dynamic>.from((d?[k] as Map?) ?? {});

  /// Carga el paquete: primero la copia local (instantáneo), luego Supabase.
  Future<void> cargar() async {
    // Marca carga.
    cargando = true;
    error = null;
    notifyListeners();
    // Abre las preferencias locales.
    _sp ??= await SharedPreferences.getInstance();
    // Si hay copia local y aún no hay datos, la muestra de inmediato.
    final cache = _sp!.getString(_kCache);
    if (d == null && cache != null) _aplicar(jsonDecode(cache), local: true);
    try {
      // Pide la fila única de vh_snapshot (RLS: solo la ve el admin).
      final fila = await Supabase.instance.client
          .from('vh_snapshot')
          .select('data, actualizado')
          .eq('id', 1)
          .maybeSingle();
      // Sin fila: aún no se subió nada.
      if (fila == null) {
        error = 'Todavía no hay datos subidos. Pide en el chat «actualiza la app».';
      } else {
        // Guarda la copia local con su fecha.
        final paquete = {'data': fila['data'], 'actualizado': fila['actualizado']};
        await _sp!.setString(_kCache, jsonEncode(paquete));
        // Aplica los datos nuevos.
        _aplicar(paquete, local: false);
      }
    } catch (e) {
      // Sin conexión: queda la copia local, si existe.
      sinConexion = d != null;
      error = d == null ? 'No se pudo leer Supabase: $e' : null;
    }
    // Termina la carga.
    cargando = false;
    notifyListeners();
  }

  // Aplica un paquete (de Supabase o de la caché).
  void _aplicar(dynamic paquete, {required bool local}) {
    // Datos del paquete.
    d = Map<String, dynamic>.from(paquete['data'] as Map);
    // Fecha de subida.
    subido = DateTime.tryParse('${paquete['actualizado']}')?.toLocal();
    // ¿Viene de la copia local?
    sinConexion = local;
    // Reconstruye las posiciones ordenadas por valor.
    pos = lista('posiciones').map((m) => Pos(m)).toList()
      ..sort((a, b) => b.valor.compareTo(a.valor));
    // Los precios en vivo se pierden al recargar el paquete.
    horaVivo = null;
  }

  /// Solo para la vista de prueba (sin Supabase): carga un paquete local.
  void cargarDemo(Map<String, dynamic> data) {
    // Aplica el paquete como si viniera de Supabase.
    _aplicar({'data': data, 'actualizado': DateTime.now().toIso8601String()}, local: false);
    // Avisa a las pestañas.
    notifyListeners();
  }

  /// Pide a Yahoo el precio actual de cada posición (en paralelo).
  Future<void> preciosEnVivo() async {
    // Sin posiciones no hay nada que pedir.
    if (pos.isEmpty) return;
    cargando = true;
    notifyListeners();
    // Una petición por ticker, todas a la vez.
    await Future.wait(pos.map((p) async {
      try {
        // URL del gráfico de 1 día de Yahoo.
        final url = 'https://query1.finance.yahoo.com/v8/finance/chart/${p.tk}?range=1d&interval=1d';
        dynamic j;
        if (kIsWeb) {
          // En la web el navegador bloquea Yahoo: usa el proxy de la Terminal.
          j = await ApiClient.passthrough(url);
        } else {
          // En Android y Windows se llama directo.
          final r = await http.get(Uri.parse(url), headers: {'User-Agent': 'Mozilla/5.0'})
              .timeout(const Duration(seconds: 15));
          j = jsonDecode(r.body);
        }
        // Metadatos del resultado.
        final meta = j['chart']['result'][0]['meta'];
        // Precio actual y cierre anterior.
        final px = toD(meta['regularMarketPrice']);
        final prev = toD(meta['chartPreviousClose']) ?? toD(meta['previousClose']);
        // Guarda el precio en vivo y el cambio del día.
        if (px != null) {
          p.vivo = px;
          p.vivoCh = prev == null || prev == 0 ? null : px / prev - 1;
        }
      } catch (_) {
        // Si falla un ticker se queda con el precio del paquete.
      }
    }));
    // Hora de la consulta.
    horaVivo = DateTime.now();
    // Reordena por valor con los precios nuevos.
    pos.sort((a, b) => b.valor.compareTo(a.valor));
    cargando = false;
    notifyListeners();
  }

  // ───────── Datos locales del teléfono ─────────

  // Lee un valor guardado.
  String? local(String k) => _sp?.getString(k);
  // Guarda (o borra con null) un valor y avisa a la UI.
  Future<void> guardarLocal(String k, String? v) async {
    _sp ??= await SharedPreferences.getInstance();
    if (v == null) {
      await _sp!.remove(k);
    } else {
      await _sp!.setString(k, v);
    }
    notifyListeners();
  }
}

/// ¿El usuario actual es el administrador (Victor)? Mira la columna `rol` de profiles.
Future<bool> esAdmin() async {
  try {
    // Usuario logueado.
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return false;
    // Lee solo el rol de su perfil.
    final p = await Supabase.instance.client
        .from('profiles')
        .select('rol')
        .eq('id', uid)
        .maybeSingle();
    // Admin solo si el rol es exactamente «admin».
    return p != null && p['rol'] == 'admin';
  } catch (_) {
    // Ante cualquier error, no muestra VH Capital.
    return false;
  }
}
