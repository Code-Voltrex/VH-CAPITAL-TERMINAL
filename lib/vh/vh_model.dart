// Modelo y servicio del módulo VH Capital.
// Lee el paquete de datos que sube «_build app vh.py» a Supabase (tabla vh_snapshot),
// lo guarda en el teléfono para verlo sin conexión y refresca precios en vivo de Yahoo.
// Codificación/decodificación JSON.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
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
// Registro de compras de la Terminal (cartera de cada usuario).
import '../services/portfolio_service.dart';
// Registro anónimo de eventos para la IA.
import '../services/ai_service.dart';
// Colores y fundamentos por activo.
import 'vh_visual.dart';
// Utilidades de números.
import 'vh_util.dart';

/// Una posición de la cartera con sus cifras calculadas.
class Pos {
  // Datos crudos del paquete.
  final Map<String, dynamic> m;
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
  // Precio (lo actualiza el modo en vivo; si no, el del paquete).
  double get px => toD(m['px']) ?? 0;
  // Cambio del día.
  double? get ch => toD(m['ch']);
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
  Color get color => Colores.de(tk);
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
  // ¿Es la cuenta de Victor (rol admin)? Su V.H. Capital sale de sus archivos; la de los demás, de sus operaciones en la app.
  final bool admin;
  // Constructor.
  VhModelo({this.admin = true});
  // Usuario público y si muestra su cartera en el buscador (solo cuentas no admin; el admin también puede cambiarlo).
  String? usuario;
  bool carteraPublica = false;
  // Perfil: nombre visible, foto, bio, desde cuándo invierte, correo, moneda principal, montos ocultos y aporte.
  String? nombre, avatarUrl, bio, email;
  DateTime? desde;
  String moneda = 'USD';
  bool ocultar = false;
  double? aporteClp;

  /// Dólar del día (USD/CLP) para mostrar montos en pesos.
  double get dolar => toD(((d?['macro'] as Map?)?['USD/CLP'] as Map?)?['px']) ?? toD(d?['dolar']) ?? 1000;

  /// Monto de la cartera en la moneda elegida, o oculto (••••) si el usuario lo pidió.
  String din(double? x, [int dec = 0]) {
    if (x == null) return '—';
    if (ocultar) return '••••••';
    if (moneda == 'CLP') return '${x < 0 ? '−' : ''}CLP ${nf((x * dolar).abs(), 0)}';
    return usd(x, dec);
  }

  /// Muestra u oculta los montos (se recuerda en el perfil).
  Future<void> alternarOcultar() async {
    ocultar = !ocultar;
    notifyListeners();
    await guardarPerfil({'ocultar_montos': ocultar});
  }

  /// Guarda cambios del perfil en Supabase.
  Future<String?> guardarPerfil(Map<String, dynamic> cambios) async {
    final uid = demo ? null : Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) { _perfilDe(cambios); notifyListeners(); return null; }
    try {
      await Supabase.instance.client.from('profiles').update({...cambios, 'actualizado': DateTime.now().toIso8601String()}).eq('id', uid);
      _perfilDe(cambios);
      notifyListeners();
      return null;
    } catch (e) {
      return 'No se pudo guardar: $e';
    }
  }

  // Aplica a la memoria los campos del perfil.
  void _perfilDe(Map p) {
    if (p.containsKey('usuario')) usuario = p['usuario'] as String?;
    if (p.containsKey('cartera_publica')) carteraPublica = p['cartera_publica'] == true;
    if (p.containsKey('nombre')) nombre = p['nombre'] as String?;
    if (p.containsKey('avatar_url')) avatarUrl = p['avatar_url'] as String?;
    if (p.containsKey('bio')) bio = p['bio'] as String?;
    if (p.containsKey('desde')) desde = DateTime.tryParse('${p['desde']}');
    if (p.containsKey('moneda')) moneda = p['moneda'] == 'CLP' ? 'CLP' : 'USD';
    if (p.containsKey('ocultar_montos')) ocultar = p['ocultar_montos'] == true;
    if (p.containsKey('aporte_clp')) aporteClp = toD(p['aporte_clp']);
  }

  /// Sube la foto de perfil (Supabase Storage) y guarda su dirección.
  Future<String?> subirFoto(List<int> bytes, String ext) async {
    final c = Supabase.instance.client;
    final uid = c.auth.currentUser?.id;
    if (uid == null) return 'Inicia sesión';
    if (bytes.length > 4 * 1024 * 1024) return 'La foto pesa más de 4 MB: elige una más liviana.';
    try {
      final e = ext.toLowerCase().replaceAll('jpeg', 'jpg');
      final ruta = '$uid/perfil.$e';
      await c.storage.from('avatars').uploadBinary(ruta, Uint8List.fromList(bytes),
          fileOptions: FileOptions(upsert: true, contentType: e == 'png' ? 'image/png' : e == 'webp' ? 'image/webp' : 'image/jpeg'));
      final url = '${c.storage.from('avatars').getPublicUrl(ruta)}?v=${DateTime.now().millisecondsSinceEpoch}';
      return await guardarPerfil({'avatar_url': url});
    } catch (e) {
      return 'No se pudo subir la foto: $e';
    }
  }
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
  /// Revisa (con una consulta mínima) si hay datos nuevos en Supabase y, si los hay, los carga al instante.
  DateTime? _ultimaMarca;
  Future<void> revisarCambios() async {
    if (demo || cargando) return;
    try {
      final c = Supabase.instance.client;
      final t = admin ? 'vh_snapshot' : 'vh_publico';
      final r = await c.from(t).select('actualizado').eq('id', 1).maybeSingle();
      var marca = DateTime.tryParse('${r?['actualizado']}');
      if (admin) {
        // Compras y ventas registradas en la app (pendientes de anotar) también cuentan como cambio.
        try {
          final o = await c.from('vh_ops_app').select('creado').order('creado', ascending: false).limit(1).maybeSingle();
          final f = DateTime.tryParse('${o?['creado']}');
          if (f != null && (marca == null || f.isAfter(marca))) marca = f;
        } catch (_) {}
      }
      if (marca == null) return;
      if (_ultimaMarca == null) { _ultimaMarca = marca; return; }
      if (marca.isAfter(_ultimaMarca!)) {
        _ultimaMarca = marca;
        await cargar();
        await enVivo();
      }
    } catch (_) {}
  }

  Future<void> cargar() async {
    // Marca carga.
    cargando = true;
    error = null;
    notifyListeners();
    // Abre las preferencias locales.
    _sp ??= await SharedPreferences.getInstance();
    // Si hay copia local y aún no hay datos, la muestra de inmediato.
    final uid = Supabase.instance.client.auth.currentUser?.id ?? 'demo';
    // Caché propia de cada cuenta (dos personas en el mismo teléfono no se mezclan).
    final kCache = '${_kCache}_$uid';
    final cache = _sp!.getString(kCache);
    if (d == null && cache != null) _aplicar(jsonDecode(cache), local: true);
    try {
      // Perfil público (usuario y visibilidad).
      await _leerPerfil(uid);
      // Admin: paquete de sus archivos; resto: armado con sus operaciones en la app.
      final paquete = admin ? await _paqueteAdmin() : await _paqueteUsuario(uid);
      // Sin datos: aún no se subió nada.
      if (paquete == null) {
        error = 'Todavía no hay datos subidos. Pide en el chat «actualiza la app».';
      } else {
        // Guarda la copia local con su fecha.
        await _sp!.setString(kCache, jsonEncode(paquete));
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

  // Paquete del admin: fila única de vh_snapshot (RLS: solo la ve el admin).
  Future<Map<String, dynamic>?> _paqueteAdmin() async {
    final c = Supabase.instance.client;
    final fila = await c.from('vh_snapshot').select('data, actualizado').eq('id', 1).maybeSingle();
    if (fila == null) return null;
    final data = Map<String, dynamic>.from(fila['data'] as Map);
    // Compras y ventas hechas en la app que aún no están en operaciones.csv: se aplican encima, marcadas como pendientes.
    try {
      final ops = (await c.from('vh_ops_app').select().eq('registrada', false).order('creado')) as List;
      if (ops.isNotEmpty) _aplicarPendientes(data, ops);
    } catch (_) {
      // Sin la tabla (SQL sin correr): se muestra solo lo oficial.
    }
    // Depósitos importados desde la app (historial de depósitos del bróker): reemplazan a los del paquete si llegan más lejos.
    try {
      final uid = c.auth.currentUser?.id;
      final imp = uid == null ? null : await c.from('vh_importacion').select('depositos').eq('user_id', uid).maybeSingle();
      final dep = (imp?['depositos'] as List?) ?? const [];
      final pv = Map<String, dynamic>.from((data['previa'] as Map?) ?? {});
      final ant = (pv['depositos'] as List?) ?? const [];
      String ult(List l) => l.isEmpty ? '' : '${(l.last as List)[0]}';
      if (dep.isNotEmpty && ult(dep).compareTo(ult(ant)) >= 0) {
        pv['depositos'] = dep;
        data['previa'] = pv;
      }
    } catch (_) {}
    return {'data': data, 'actualizado': fila['actualizado']};
  }

  // Aplica operaciones pendientes a posiciones, efectivo e historial del paquete del admin.
  void _aplicarPendientes(Map<String, dynamic> d, List ops) {
    final pos = ((d['posiciones'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final hist = ((d['historial'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final rk = {for (final r in ((d['ranking'] as List?) ?? [])) (r as Map)['tk']: r};
    var efectivo = toD(d['efectivo']) ?? 0;
    for (final o in ops) {
      final m = o as Map;
      final tk = '${m['ticker']}'.toUpperCase(), n = toD(m['acciones']) ?? 0, px = toD(m['precio']) ?? 0;
      final compra = m['tipo'] == 'COMPRA';
      final f = _dmy('${m['fecha']}');
      var p = pos.where((x) => x['tk'] == tk).firstOrNull;
      if (compra) {
        if (p == null) {
          p = {'tk': tk, 'e': rk[tk]?['e'] ?? '', 'acc': 0.0, 'costo': px, 'color': _paleta[pos.length % _paleta.length], 'sec': '', 'factor': '',
               've': rk[tk]?['ve'], 've_fecha': rk[tk] != null ? 'ranking ${d['corte_rk'] ?? ''}' : null};
          pos.add(p);
        }
        final a0 = toD(p['acc']) ?? 0, c0 = toD(p['costo']) ?? 0;
        // Costo promedio ponderado.
        p['costo'] = (a0 * c0 + n * px) / (a0 + n);
        p['acc'] = a0 + n;
        efectivo -= n * px;
      } else if (p != null) {
        // Venta: el costo promedio no cambia.
        p['acc'] = math.max(0, (toD(p['acc']) ?? 0) - n);
        efectivo += n * px;
      }
      if (p != null) p['pendiente'] = true;
      hist.insert(0, {'f': f, 't': compra ? 'COMPRA' : 'VENTA', 'd': 'pendiente de anotar', 'tk': tk, 'n': n, 'p': px, 'm': compra ? -n * px : n * px,
        'inc': '', 'nota': 'Registrada en la app el $f. Pendiente de anotar en tu registro oficial (operaciones.csv).', 'mes': f.length >= 10 ? f.substring(3) : '', 'pendiente': true});
    }
    d['posiciones'] = pos.where((x) => (toD(x['acc']) ?? 0) > 0).toList();
    d['historial'] = hist;
    d['efectivo'] = efectivo;
    d['pendientes'] = ops.length;
  }

  // Lee usuario y visibilidad del perfil propio.
  Future<void> _leerPerfil(String uid) async {
    try {
      email = Supabase.instance.client.auth.currentUser?.email;
      Map? p;
      try {
        p = await Supabase.instance.client.from('profiles').select('usuario, cartera_publica, nombre, avatar_url, bio, desde, moneda, ocultar_montos, aporte_clp').eq('id', uid).maybeSingle();
      } catch (_) {
        // Sin las columnas nuevas del perfil (SQL sin correr): lo básico.
        p = await Supabase.instance.client.from('profiles').select('usuario, cartera_publica').eq('id', uid).maybeSingle();
      }
      if (p != null) _perfilDe(p);
    } catch (_) {
      // Sin columnas nuevas (SQL sin correr): el buscador queda oculto.
    }
  }

  // Fecha AAAA-MM-DD → DD-MM-AAAA.
  static String _dmy(String iso) { final x = iso.split('-'); return x.length == 3 ? '${x[2]}-${x[1]}-${x[0]}' : iso; }
  // Colores para las posiciones de otros usuarios (los de Victor vienen de sus archivos).
  static const _paleta = ['#6FB3FF', '#E3B341', '#3FB950', '#C724B1', '#00BCD4', '#F85149', '#A67C52', '#8ED1FC', '#9CC9FF', '#B8860B'];

  // Paquete de otro usuario: ranking compartido + su cartera, operaciones y tesis guardadas en la app.
  Future<Map<String, dynamic>?> _paqueteUsuario(String uid) async {
    final c = Supabase.instance.client;
    // Ranking, macro y contexto compartidos por V.H. Capital.
    final pub = await c.from('vh_publico').select('data, actualizado').eq('id', 1).maybeSingle();
    final dp = Map<String, dynamic>.from((pub?['data'] as Map?) ?? {});
    // Sus posiciones, operaciones y tesis.
    final hs = (await c.from('holdings').select().eq('user_id', uid)) as List;
    final txs = (await c.from('transactions').select().eq('user_id', uid).order('fecha', ascending: false)) as List;
    final tes = (await c.from('vh_tesis').select().eq('user_id', uid)) as List;
    // Lo importado de los archivos del bróker (depósitos, dividendos y caja), si lo subió.
    Map? imp;
    try { imp = await c.from('vh_importacion').select().eq('user_id', uid).maybeSingle(); } catch (_) {}
    // Valor esperado: el del DCF de Victor si la tiene en cartera; si no, el del ranking.
    final veV = Map<String, dynamic>.from((dp['ve'] as Map?) ?? {});
    final rk = {for (final r in ((dp['ranking'] as List?) ?? [])) (r as Map)['tk']: r};
    final posiciones = <Map<String, dynamic>>[];
    var i = 0;
    for (final h in hs) {
      final m = h as Map;
      final acc = toD(m['cantidad']) ?? 0;
      if (acc <= 0) continue;
      final tk = '${m['ticker']}'.toUpperCase();
      final vv = veV[tk] as Map?;
      posiciones.add({
        'tk': tk, 'e': m['nombre'] ?? rk[tk]?['e'] ?? '', 'acc': acc, 'costo': toD(m['precio_compra']) ?? 0,
        'color': _paleta[i++ % _paleta.length], 'sec': m['sector'] ?? '', 'factor': '',
        've': vv?['ve'] ?? rk[tk]?['ve'], 've_fecha': vv?['fecha'] ?? (rk[tk] != null ? 'ranking ${dp['corte_rk'] ?? ''}' : null),
      });
    }
    // Operaciones con el mismo formato del historial de Victor.
    final historial = [for (final t in txs) () {
      final m = t as Map; final n = toD(m['pares']) ?? 0, px = toD(m['precio']) ?? 0, f = _dmy('${m['fecha']}');
      return {'f': f, 't': n < 0 ? 'VENTA' : 'COMPRA', 'd': n < 0 ? 'venta' : 'compra', 'tk': m['ticker'], 'n': n.abs(), 'p': px,
              'm': -n * px, 'inc': '', 'nota': m['nota'] ?? '', 'mes': f.length >= 10 ? f.substring(3) : ''};
    }()];
    // Dividendos importados (netos de retención) como filas del historial.
    for (final e in ((imp?['dividendos'] as List?) ?? const [])) {
      final l = e as List; final f = _dmy('${l[0]}'); final v = toD(l[1]) ?? 0;
      historial.add({'f': f, 't': 'DIVIDENDO', 'd': 'dividendo', 'tk': l.length > 2 ? l[2] : '', 'n': 0, 'p': 0, 'm': v, 'inc': '',
          'nota': 'FinTrans (neto de retención)', 'mes': f.length >= 10 ? f.substring(3) : ''});
    }
    historial.sort((a, b) => (dmy('${b['f']}') ?? DateTime(2000)).compareTo(dmy('${a['f']}') ?? DateTime(2000)));
    final depsImp = (imp?['depositos'] as List?) ?? const [];
    // Tesis y gatillos: una ficha por posición (vacía si aún no la escribe).
    final tmap = {for (final t in tes) (t as Map)['ticker']: t};
    final fichas = [for (final p in posiciones) {
      'tk': p['tk'], 'e': p['e'], 'estado': 'ABIERTA', 'tesis': tmap[p['tk']]?['tesis'],
      'g': (tmap[p['tk']]?['gatillos'] as List?) ?? [], 'no': tmap[p['tk']]?['no_invalida'], 'propia': true,
    }];
    // Dólar del día desde el mercado compartido.
    final usdclp = toD(((dp['macro'] as Map?)?['USD/CLP'] as Map?)?['px']);
    final ahora = DateTime.now();
    final hoy = '${_dd(ahora.day)}-${_dd(ahora.month)}-${ahora.year}';
    return {'data': {
      ...dp, 'hoy': hoy, 'generado': '$hoy ${_dd(ahora.hour)}:${_dd(ahora.minute)}', 'fuente_pos': 'tus operaciones registradas en la app',
      'ult_op': historial.isNotEmpty ? historial.first['f'] : null, 'efectivo': toD(imp?['caja']) ?? 0, 'aporte_clp': 400000,
      if (depsImp.isNotEmpty) 'previa': {'depositos': depsImp, 'fuente': 'archivos importados del bróker'}, 'dolar': usdclp ?? 1000,
      'max_pos': dp['max_pos'] ?? 10, 'posiciones': posiciones, 'fichas': fichas, 'historial': historial, 'notas': <String, dynamic>{},
    }, 'actualizado': pub?['actualizado'] ?? ahora.toIso8601String()};
  }

  // ───────── Acciones de los usuarios (no admin) ─────────

  /// Registra una compra (misma tabla que la cartera de la Terminal).
  Future<void> registrarCompra(String tk, double acc, double precio, {DateTime? fecha}) async {
    final f = (fecha ?? DateTime.now()).toIso8601String().substring(0, 10);
    // Cuenta para las tendencias anónimas (solo suma si el usuario dio su consentimiento).
    AiService.logEvent('compra', ticker: tk);
    if (admin) {
      // Victor: queda pendiente hasta anotarla en operaciones.csv.
      await Supabase.instance.client.from('vh_ops_app').insert({'user_id': Supabase.instance.client.auth.currentUser?.id, 'ticker': tk.toUpperCase(), 'tipo': 'COMPRA', 'acciones': acc, 'precio': precio, 'fecha': f});
      await cargar(); await enVivo();
      return;
    }
    await PortfolioService.addBuy(tk, pares: acc, precio: precio, fecha: f);
    await cargar(); await enVivo();
  }

  /// Registra una venta: resta acciones (el costo promedio no cambia) y anota la operación con cantidad negativa.
  Future<String?> registrarVenta(String tk, double acc, double precio, {DateTime? fecha}) async {
    final c = Supabase.instance.client; final uid = c.auth.currentUser?.id;
    final f = (fecha ?? DateTime.now()).toIso8601String().substring(0, 10);
    if (uid == null) return 'Inicia sesión';
    if (admin) {
      // Victor: valida contra su cartera actual y queda pendiente hasta anotarla en operaciones.csv.
      final p = pos.where((x) => x.tk == tk.toUpperCase()).firstOrNull;
      if (p == null) return 'No tienes $tk';
      if (acc > p.acc + 1e-6) return 'Solo tienes ${nf(p.acc, p.acc % 1 == 0 ? 0 : 4)} acciones de $tk';
      await c.from('vh_ops_app').insert({'user_id': uid, 'ticker': tk.toUpperCase(), 'tipo': 'VENTA', 'acciones': acc, 'precio': precio, 'fecha': f});
      await cargar(); await enVivo();
      return null;
    }
    final filas = (await c.from('holdings').select().eq('user_id', uid).eq('ticker', tk.toUpperCase()).limit(1)) as List;
    if (filas.isEmpty) return 'No tienes $tk';
    final h = filas.first as Map; final tiene = toD(h['cantidad']) ?? 0;
    if (acc > tiene + 1e-6) return 'Solo tienes ${nf(tiene, tiene % 1 == 0 ? 0 : 4)} acciones de $tk';
    await c.from('transactions').insert({'user_id': uid, 'ticker': tk.toUpperCase(), 'fecha': f, 'pares': -acc, 'precio': precio, 'nota': 'venta'});
    if (tiene - acc <= 1e-6) {
      await c.from('holdings').delete().eq('id', h['id']);
    } else {
      await c.from('holdings').update({'cantidad': tiene - acc}).eq('id', h['id']);
    }
    await cargar(); await enVivo();
    return null;
  }

  /// Guarda la tesis, los 3 gatillos y qué no la invalida de una acción propia.
  Future<void> guardarTesis(String tk, String tesis, List<String> gatillos, String noInvalida) async {
    final c = Supabase.instance.client; final uid = c.auth.currentUser?.id;
    if (uid == null) return;
    await c.from('vh_tesis').upsert({'user_id': uid, 'ticker': tk, 'tesis': tesis, 'gatillos': gatillos.where((g) => g.trim().isNotEmpty).toList(),
      'no_invalida': noInvalida, 'actualizado': DateTime.now().toUtc().toIso8601String()});
    await cargar(); await enVivo();
  }

  /// Cambia el usuario público. Devuelve un mensaje de error o null.
  Future<String?> cambiarUsuario(String u) async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return 'Inicia sesión';
    final limpio = u.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_.]'), '');
    if (limpio.length < 3) return 'Usa al menos 3 letras o números';
    try {
      await Supabase.instance.client.from('profiles').update({'usuario': limpio}).eq('id', uid);
      usuario = limpio; notifyListeners(); return null;
    } catch (_) {
      return 'Ese usuario ya existe';
    }
  }

  /// Muestra u oculta la cartera propia (en %) en el buscador.
  Future<void> cambiarPublica(bool v) async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;
    await Supabase.instance.client.from('profiles').update({'cartera_publica': v}).eq('id', uid);
    carteraPublica = v; notifyListeners();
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
    // Colores sin choques para la cartera y el Top 10; fundamentos (logos, analistas) en una consulta.
    Colores.asignar([...pos.map((p) => p.tk), ...lista('top10').map((t) => '${t['tk']}')]);
    if (!demo) Fund.cargar([...pos.map((p) => p.tk), ...lista('top10').map((t) => '${t['tk']}')]);
    // Los precios en vivo se pierden al recargar el paquete.
    horaVivo = null;
  }

  /// Solo para la vista de prueba (sin Supabase): carga un paquete local.
  // ¿Vista de prueba sin Supabase?
  bool demo = false;
  void cargarDemo(Map<String, dynamic> data) {
    demo = true;
    // Aplica el paquete como si viniera de Supabase.
    _aplicar({'data': data, 'actualizado': DateTime.now().toIso8601String()}, local: false);
    // Avisa a las pestañas.
    notifyListeners();
  }

  // Símbolos de Yahoo de cada indicador de mercado (mismas claves que el paquete).
  static const _macro = {'S&P 500': '^GSPC', 'Nasdaq Composite': '^IXIC', 'VIX': '^VIX', 'DXY': 'DX-Y.NYB',
      'Bono EE.UU. 10 años': '^TNX', 'USD/CLP': 'CLP=X'};
  // Evita dos actualizaciones a la vez.
  bool _enCurso = false;
  // Cuenta de actualizaciones (las candidatas se refrescan 1 de cada 5).
  int _vuelta = 0;

  /// Actualiza en vivo (Yahoo): precio, cambio y técnico de tus posiciones, el mercado y, a veces, las candidatas.
  /// Mismo cálculo que el generador: RSI 14 de Wilder, medias 50/200, ATR 14, volumen frente a 50 días, OBV, 52 semanas.
  Future<void> enVivo({bool forzarCandidatas = false}) async {
    // Sin paquete o con otra actualización en curso, no hace nada.
    if (d == null || _enCurso) return;
    _enCurso = true;
    try {
      // Candidatas solo en la primera vuelta, cada 5 o cuando se pide.
      final conTop = forzarCandidatas || _vuelta % 5 == 0;
      _vuelta++;
      // Posiciones.
      final tareas = <Future<void>>[
        for (final p in pos) tecnico(p.tk).then((t) { if (t != null) p.m.addAll(t); }),
      ];
      // Indicadores de mercado (se escriben en el paquete original).
      final macro = d!['macro'] as Map?;
      if (macro != null) {
        _macro.forEach((nombre, sym) => tareas.add(tecnico(sym).then((t) {
              if (t != null) macro[nombre] = {'px': t['px'], 'ch': t['ch'], 'fecha': t['fecha'], 'parcial': t['parcial'],
                  'spark': (t['spark'] as List).length > 60 ? (t['spark'] as List).sublist((t['spark'] as List).length - 60) : t['spark']};
            })));
      }
      // Top 10 del ranking.
      if (conTop) {
        for (final t in ((d!['top10'] as List?) ?? [])) {
          final mt = t as Map;
          tareas.add(tecnico('${mt['tk']}').then((x) {
            if (x == null) return;
            mt['px'] = x['px']; mt['rsi'] = x['rsi']; mt['vrel'] = x['vrel'];
            final sp = x['spark'] as List; mt['spark'] = sp.length > 60 ? sp.sublist(sp.length - 60) : sp;
          }));
        }
      }
      // Espera todas las consultas (en paralelo).
      await Future.wait(tareas);
      // Reordena por valor con los precios nuevos y marca la hora.
      pos.sort((a, b) => b.valor.compareTo(a.valor));
      horaVivo = DateTime.now();
      notifyListeners();
    } finally {
      _enCurso = false;
    }
  }

  // Dos dígitos para fechas.
  static String _dd(int n) => n.toString().padLeft(2, '0');

  // Descarga 1 año de velas diarias de Yahoo y calcula el técnico de un símbolo.
  static Future<Map<String, dynamic>?> tecnico(String sym) async {
    try {
      // Gráfico diario de 1 año.
      final url = 'https://query1.finance.yahoo.com/v8/finance/chart/${Uri.encodeComponent(sym)}?range=1y&interval=1d';
      dynamic j;
      if (kIsWeb) {
        // En la web el navegador bloquea Yahoo: usa el proxy de la Terminal.
        j = await ApiClient.passthrough(url);
      } else {
        // En Android y Windows se llama directo.
        final r = await http.get(Uri.parse(url), headers: {'User-Agent': 'Mozilla/5.0'}).timeout(const Duration(seconds: 15));
        if (r.statusCode != 200) return null;
        j = jsonDecode(r.body);
      }
      final res = j['chart']['result'][0];
      final q = res['indicators']['quote'][0];
      final ts = (res['timestamp'] as List?) ?? [];
      final meta = res['meta'];
      final off = toD(meta['gmtoffset'])?.toInt() ?? 0;
      // Velas completas (cierre, máximo, mínimo, volumen y fecha de la bolsa).
      final c = <double>[], h = <double>[], l = <double>[], v = <double>[], f = <String>[];
      String fecha(int seg) { final x = DateTime.fromMillisecondsSinceEpoch((seg + off) * 1000, isUtc: true); return '${x.year}-${_dd(x.month)}-${_dd(x.day)}'; }
      for (var i = 0; i < ts.length; i++) {
        final cc = toD(q['close'][i]), hh = toD(q['high'][i]), ll = toD(q['low'][i]);
        if (cc == null || hh == null || ll == null) continue;
        c.add(cc); h.add(hh); l.add(ll); v.add(toD(q['volume'][i]) ?? 0); f.add(fecha((ts[i] as num).toInt()));
      }
      // Precio de este momento: reemplaza o agrega la vela del día.
      final pxm = toD(meta['regularMarketPrice']), tm = toD(meta['regularMarketTime'])?.toInt();
      if (pxm != null && tm != null && c.isNotEmpty) {
        final fm = fecha(tm);
        if (fm.compareTo(f.last) > 0) {
          c.add(pxm); h.add(toD(meta['regularMarketDayHigh']) ?? pxm); l.add(toD(meta['regularMarketDayLow']) ?? pxm);
          v.add(toD(meta['regularMarketVolume']) ?? 0); f.add(fm);
        } else if (fm == f.last) {
          c[c.length - 1] = pxm;
        }
      }
      if (c.length < 2) return null;
      final n = c.length;
      // ¿Mercado abierto ahora? (vela del día incompleta).
      final per = meta['currentTradingPeriod']?['regular'];
      final ahora = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final parcial = per != null && (toD(per['start']) ?? 0) <= ahora && ahora < (toD(per['end']) ?? 0);
      // RSI 14 de Wilder.
      double? rsi;
      if (n > 15) {
        var ag = 0.0, ap = 0.0;
        for (var i = 1; i <= 14; i++) { final dlt = c[i] - c[i - 1]; if (dlt > 0) { ag += dlt; } else { ap -= dlt; } }
        ag /= 14; ap /= 14;
        for (var i = 15; i < n; i++) { final dlt = c[i] - c[i - 1]; ag = (ag * 13 + (dlt > 0 ? dlt : 0)) / 14; ap = (ap * 13 + (dlt < 0 ? -dlt : 0)) / 14; }
        rsi = ap == 0 ? 100 : 100 - 100 / (1 + ag / ap);
      }
      // Media simple de los últimos k cierres.
      double? sma(int k) => n >= k ? c.sublist(n - k).reduce((a, b) => a + b) / k : null;
      // Máximo y mínimo de 52 semanas.
      final i52 = n > 252 ? n - 252 : 0;
      final h52 = h.sublist(i52).reduce((a, b) => a > b ? a : b), l52 = l.sublist(i52).reduce((a, b) => a < b ? a : b);
      // ATR 14 (promedio simple del rango verdadero).
      double? atr;
      if (n > 15) {
        var s = 0.0;
        for (var i = n - 14; i < n; i++) { s += [h[i] - l[i], (h[i] - c[i - 1]).abs(), (l[i] - c[i - 1]).abs()].reduce((a, b) => a > b ? a : b); }
        atr = s / 14;
      }
      // Volumen de hoy frente al promedio de 50 días (sin la vela incompleta).
      final vp = parcial ? v.sublist(0, n - 1) : v;
      final base = vp.length > 50 ? vp.sublist(vp.length - 50) : vp;
      final prom = base.isEmpty ? 0 : base.reduce((a, b) => a + b) / base.length;
      // OBV y divergencia de 20 días frente al precio.
      final obv = <double>[0];
      for (var i = 1; i < n; i++) { obv.add(obv.last + (c[i] > c[i - 1] ? v[i] : c[i] < c[i - 1] ? -v[i] : 0)); }
      double pend(List<double> x) => x.length > 21 ? x.last - x[x.length - 21] : 0;
      String? div;
      if (pend(c) < 0 && pend(obv) > 0) div = 'alcista (OBV sube con precio que cae)';
      if (pend(c) > 0 && pend(obv) < 0) div = 'bajista (OBV cae con precio que sube)';
      return {
        'px': c.last, 'ch': c[n - 1] / c[n - 2] - 1, 'fecha': f.last, 'parcial': parcial, 'vparcial': parcial,
        'rsi': rsi, 'sma50': sma(50), 'sma200': sma(200), 'h52': h52, 'l52': l52, 'atr': atr,
        'vrel': prom == 0 ? null : v.last / prom, 'obv': div,
        'spark': c.length > 130 ? c.sublist(n - 130) : c,
        'spark_f': f.length > 130 ? f.sublist(n - 130) : f,
      };
    } catch (_) {
      // Si falla un símbolo, se queda con el dato del paquete.
      return null;
    }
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
