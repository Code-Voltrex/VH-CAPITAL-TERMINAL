// Importar la cartera desde los archivos que cada usuario pide a su bróker o fintech (sin suponer cuál usa).
// Formatos con lectura exacta: historial de compra y venta de USD (CSV «;» con «monto USD» y «origen») y estados
// FinTrans de DriveWealth (CSV «,» con «Transaction Date» y «Account Balance»). Cualquier otro CSV se lee por sus
// columnas (fecha, tipo, ticker, cantidad, precio, monto; en español o inglés), incluida la plantilla de la app.
// Los archivos se leen en el propio equipo: a Supabase solo viajan los números ya calculados (fila propia, RLS).
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../theme.dart';
import 'vh_model.dart';
import 'vh_util.dart';
import 'vh_visual.dart';

/// Una compra o venta reconstruida (las ejecuciones parciales de una misma orden se suman).
class OpImportada {
  final DateTime f;
  final String tk, orden;
  double n, monto; // n > 0 compra, n < 0 venta; monto en USD (positivo)
  OpImportada(this.f, this.tk, this.n, this.monto, this.orden);
  double get precio => n == 0 ? 0 : monto / n.abs();
}

/// Resultado de leer uno o varios archivos.
class Importacion {
  final archivos = <(String, String, String)>[]; // nombre, tipo, detalle
  final depositos = <(DateTime, double)>[]; // historial de depósitos y retiros (+ depósito, − retiro)
  final journal = <(DateTime, double)>[]; // FinTrans: entradas y salidas de dinero de la cuenta
  final ops = <OpImportada>[];
  final dividendos = <(DateTime, double, String)>[]; // neto de retención
  final avisos = <String>[];
  final otros = <String, int>{};
  double? caja;
  DateTime? cajaFecha, desdeFT, hastaFT;
  final _vistas = <String>{};

  bool get hayFinTrans => ops.isNotEmpty || journal.isNotEmpty || dividendos.isNotEmpty;
  // Dinero nuevo: el historial de depósitos si está; si no, las entradas de dinero de los movimientos de la cuenta.
  List<(DateTime, double)> get flujos => depositos.isNotEmpty ? depositos : journal;
  double get totalFlujos => flujos.fold<double>(0.0, (a, e) => a + e.$2);
  double get totalDividendos => dividendos.fold<double>(0.0, (a, e) => a + e.$2);

  /// Lee un archivo y detecta su tipo por el encabezado.
  void leer(String nombre, List<int> bytes) {
    var txt = utf8.decode(bytes, allowMalformed: true);
    if (txt.contains('�')) txt = latin1.decode(bytes);
    if (txt.startsWith('﻿')) txt = txt.substring(1);
    final lineas = const LineSplitter().convert(txt).where((l) => l.trim().isNotEmpty).toList();
    final ext = nombre.toLowerCase();
    if (ext.endsWith('.xlsx') || ext.endsWith('.xls')) {
      archivos.add((nombre, 'no reconocido', 'Es un Excel: ábrelo y guárdalo como CSV (Archivo → Guardar como → CSV) y súbelo de nuevo.')); return;
    }
    if (ext.endsWith('.pdf')) { archivos.add((nombre, 'no reconocido', 'Los PDF no se pueden leer: pide el mismo informe en CSV o Excel.')); return; }
    if (lineas.isEmpty) { archivos.add((nombre, 'vacío', 'El archivo no tiene filas.')); return; }
    final cab = lineas.first.toLowerCase();
    if (cab.contains('transaction date') && cab.contains('account balance')) {
      _finTrans(nombre, lineas);
    } else if (cab.contains('monto usd') && cab.contains('origen')) {
      _racional(nombre, lineas);
    } else if (!_general(nombre, lineas)) {
      archivos.add((nombre, 'no reconocido', 'No encontré columnas de fecha, tipo, ticker, cantidad, precio o monto. Pide el archivo en CSV con esas columnas o usa la plantilla.'));
    }
  }

  // Separa una línea CSV respetando comillas.
  static List<String> _campos(String l, String sep) {
    final r = <String>[]; final b = StringBuffer(); var q = false;
    for (var i = 0; i < l.length; i++) {
      final ch = l[i];
      if (ch == '"') { if (q && i + 1 < l.length && l[i + 1] == '"') { b.write('"'); i++; } else { q = !q; } }
      else if (ch == sep && !q) { r.add(b.toString().trim()); b.clear(); }
      else { b.write(ch); }
    }
    r.add(b.toString().trim());
    return r;
  }

  static double? _num(String s) => double.tryParse(s.replaceAll(r'$', '').replaceAll(' ', '').replaceAll(',', ''));
  static DateTime _dia(DateTime d) => DateTime(d.year, d.month, d.day);

  void _racional(String nombre, List<String> lineas) {
    final cab = _campos(lineas.first.toLowerCase(), ';');
    int col(String k) => cab.indexWhere((c) => c.contains(k));
    final iF = col('fecha'), iT = col('tipo'), iU = col('monto usd'), iO = col('origen');
    if (iF < 0 || iU < 0 || iO < 0) { archivos.add((nombre, 'no reconocido', 'Faltan columnas de fecha, monto USD u origen.')); return; }
    var n = 0, compras = 0;
    DateTime? a, b;
    for (final l in lineas.skip(1)) {
      final c = _campos(l, ';');
      if (c.length <= [iF, iU, iO].reduce((x, y) => x > y ? x : y)) continue;
      final f = DateTime.tryParse(c[iF].length >= 10 ? c[iF].substring(0, 10) : c[iF]);
      final v = double.tryParse(c[iU].replaceAll(',', '.'));
      if (f == null || v == null) continue;
      final origen = c[iO].toLowerCase(), tipo = iT >= 0 ? c[iT].toLowerCase() : '';
      if (!_vistas.add('R|$l')) continue;
      // Solo lo que entra o sale de la billetera es dinero nuevo; «para compra de acciones» son compras de acciones.
      if (origen.contains('billetera') || origen.contains('retiro')) {
        final signo = tipo.contains('venta') || origen.contains('retiro') ? -1.0 : 1.0;
        depositos.add((_dia(f), signo * v)); n++;
        a = a == null || f.isBefore(a) ? f : a; b = b == null || f.isAfter(b) ? f : b;
      } else {
        compras++;
      }
    }
    depositos.sort((x, y) => x.$1.compareTo(y.$1));
    archivos.add((nombre, 'Depósitos y retiros',
        n == 0 ? 'Sin depósitos a la billetera USD.' : '$n depósitos (${usd(depositos.fold<double>(0.0, (s, e) => s + e.$2), 2)}) del ${fechaDmy(a!)} al ${fechaDmy(b!)} · $compras filas de compra de acciones (no son dinero nuevo)'));
  }

  void _finTrans(String nombre, List<String> lineas) {
    final rx = RegExp(r'(Buy|Sell)\s+([\d.,]+)\s+shares?\s+of\s+([A-Za-z0-9.\-]+)\s+at\s+([\d.,]+)', caseSensitive: false);
    final rxDiv = RegExp(r'^([A-Za-z0-9.\-]+)\s+(dividend|tax)', caseSensitive: false);
    final porOrden = <String, OpImportada>{};
    var filas = 0;
    DateTime? a, b;
    for (final l in lineas.skip(1)) {
      final c = _campos(l, ',');
      if (c.length < 4) continue;
      final ts = DateTime.tryParse(c[0]);
      final tipo = c[1].toUpperCase(), monto = _num(c[2]), saldo = _num(c[3]);
      final orden = c.length > 4 ? c[4] : '', com = c.length > 5 ? c.sublist(5).join(',') : '';
      if (ts == null || monto == null) continue;
      if (!_vistas.add('F|$l')) continue;
      filas++;
      final f = ts.toLocal();
      a = a == null || f.isBefore(a) ? f : a; b = b == null || f.isAfter(b) ? f : b;
      if (saldo != null && (cajaFecha == null || !ts.isBefore(cajaFecha!))) { caja = saldo; cajaFecha = ts; }
      final m = rx.firstMatch(com);
      if (m != null) {
        final n = _num(m.group(2)!) ?? 0, tk = m.group(3)!.toUpperCase();
        final venta = m.group(1)!.toLowerCase() == 'sell';
        final clave = orden.isNotEmpty ? orden : '$tk${f.toIso8601String()}';
        final o = porOrden[clave];
        if (o == null) {
          final op = OpImportada(f, tk, venta ? -n : n, monto.abs(), orden);
          porOrden[clave] = op; ops.add(op);
        } else {
          o.n += venta ? -n : n; o.monto += monto.abs();
        }
      } else if (tipo.startsWith('DIV') || com.toLowerCase().contains('dividend')) {
        final tk = rxDiv.firstMatch(com)?.group(1)?.toUpperCase() ?? '';
        dividendos.add((_dia(f), monto, tk));
      } else if (const {'JNLC', 'JNLS', 'CSD', 'CSR', 'WIRE', 'ACH', 'DEP', 'WDL'}.contains(tipo)) {
        journal.add((_dia(f), monto));
      } else {
        otros[tipo] = (otros[tipo] ?? 0) + 1;
        if (com.toLowerCase().contains('split')) avisos.add('${fechaDmy(f)}: «$com» (división de acciones): revisa esa posición después de importar.');
      }
    }
    ops.sort((x, y) => x.f.compareTo(y.f));
    journal.sort((x, y) => x.$1.compareTo(y.$1));
    if (a != null) { desdeFT = desdeFT == null || a.isBefore(desdeFT!) ? a : desdeFT; hastaFT = hastaFT == null || b!.isAfter(hastaFT!) ? b : hastaFT; }
    archivos.add((nombre, 'Movimientos de la cuenta', filas == 0 ? 'Sin movimientos.' : '$filas movimientos del ${fechaDmy(a!)} al ${fechaDmy(b!)}'));
  }

  // Número escrito de cualquier forma: 1.234,56 · 1,234.56 · (12,5) · US$ 3.000.
  static double? _numero(String s0) {
    var s = s0.trim();
    final neg = s.startsWith('(') && s.endsWith(')') || s.startsWith('-') || s.startsWith('−');
    s = s.replaceAll(RegExp(r'[^0-9.,]'), '');
    if (s.isEmpty) return null;
    final c = s.lastIndexOf(','), p = s.lastIndexOf('.');
    if (c >= 0 && p >= 0) {
      s = c > p ? s.replaceAll('.', '').replaceAll(',', '.') : s.replaceAll(',', '');
    } else if (c >= 0) {
      s = RegExp(r'^\d{1,3}(,\d{3})+$').hasMatch(s) ? s.replaceAll(',', '') : s.replaceAll(',', '.');
    } else if ('.'.allMatches(s).length > 1) {
      s = s.replaceAll('.', '');
    }
    final v = double.tryParse(s);
    return v == null ? null : (neg ? -v : v);
  }

  // Fecha en ISO, dd-mm-aaaa, dd/mm/aaaa o mm/dd/aaaa (el orden día/mes se decide con todo el archivo).
  static DateTime? _fecha(String s, bool mesPrimero) {
    final iso = DateTime.tryParse(s.trim().replaceFirst(' ', 'T'));
    if (iso != null) return DateTime(iso.year, iso.month, iso.day);
    final m = RegExp(r'(\d{1,4})[\/\-.](\d{1,2})[\/\-.](\d{2,4})').firstMatch(s);
    if (m == null) return null;
    var a = int.parse(m.group(1)!), b = int.parse(m.group(2)!), y = int.parse(m.group(3)!);
    if (a > 31) return DateTime(a, b, y); // aaaa-mm-dd
    if (y < 100) y += 2000;
    final (d, mes) = mesPrimero ? (b, a) : (a, b);
    if (mes < 1 || mes > 12 || d < 1 || d > 31) return null;
    return DateTime(y, mes, d);
  }

  /// Cualquier CSV con columnas reconocibles (español o inglés). Devuelve false si no lo reconoce.
  bool _general(String nombre, List<String> lineas) {
    final cab0 = lineas.first;
    final sep = [';', '\t', ','].reduce((a, b) => a.allMatches(cab0).length >= b.allMatches(cab0).length ? a : b);
    final cab = _campos(cab0.toLowerCase(), sep);
    int col(List<String> ks) {
      for (final k in ks) { final i = cab.indexWhere((c) => c == k); if (i >= 0) return i; }
      for (final k in ks) { final i = cab.indexWhere((c) => c.contains(k)); if (i >= 0) return i; }
      return -1;
    }
    final iF = col(['trade date', 'fecha operación', 'fecha de operación', 'fecha', 'date', 'transaction date', 'run date']);
    final iT = col(['tipo', 'type', 'action', 'acción', 'operación', 'operacion', 'transaction', 'movimiento']);
    final iD = col(['descripción', 'descripcion', 'description', 'detalle', 'comment', 'glosa']);
    final iS = col(['ticker', 'symbol', 'símbolo', 'simbolo', 'instrumento', 'nemotécnico', 'nemotecnico', 'activo']);
    final iQ = col(['cantidad', 'quantity', 'qty', 'shares', 'acciones', 'títulos', 'titulos', 'unidades']);
    final iP = col(['precio', 'price']);
    final iM = col(['monto', 'amount', 'importe', 'net amount', 'total', 'valor']);
    final iB = col(['saldo', 'balance']);
    if (iF < 0 || (iT < 0 && iD < 0) || (iS < 0 && iM < 0)) return false;
    final filas = [for (final l in lineas.skip(1)) _campos(l, sep)];
    // ¿Día o mes primero? Lo decide cualquier fecha con un número mayor que 12.
    var mesPrimero = cab0.toLowerCase().contains('date') && !cab0.toLowerCase().contains('fecha');
    for (final c in filas) {
      if (iF >= c.length) continue;
      final m = RegExp(r'^(\d{1,2})[\/\-.](\d{1,2})[\/\-.]\d{2,4}').firstMatch(c[iF].trim());
      if (m == null) continue;
      if (int.parse(m.group(1)!) > 12) { mesPrimero = false; break; }
      if (int.parse(m.group(2)!) > 12) { mesPrimero = true; break; }
    }
    bool tiene(String t, List<String> ks) => ks.any(t.contains);
    var nOps = 0, nDep = 0, nDiv = 0, nIgn = 0;
    final nuevas = <OpImportada>[];
    DateTime? a, b;
    for (final c in filas) {
      String v(int i) => i >= 0 && i < c.length ? c[i] : '';
      final f = _fecha(v(iF), mesPrimero);
      if (f == null) continue;
      if (!_vistas.add('G|${c.join('|')}')) continue;
      final t = '${v(iT)} ${v(iD)}'.toLowerCase();
      final tk = v(iS).toUpperCase().replaceAll(RegExp(r'[^A-Z0-9.\-]'), '');
      final q = _numero(v(iQ))?.abs(), px = _numero(v(iP))?.abs(), mt = _numero(v(iM));
      a = a == null || f.isBefore(a) ? f : a; b = b == null || f.isAfter(b) ? f : b;
      final saldo = _numero(v(iB));
      if (iB >= 0 && saldo != null && (cajaFecha == null || !f.isBefore(cajaFecha!))) { caja = saldo; cajaFecha = f; }
      final compra = tiene(t, ['buy', 'bought', 'purchase', 'compra', 'cpra']);
      final venta = tiene(t, ['sell', 'sold', 'venta', 'vta']);
      if ((compra || venta) && tk.isNotEmpty && (q ?? 0) > 0 && !tiene(t, ['usd', 'dólar', 'dolar', 'divisa'])) {
        final monto = mt != null && mt != 0 ? mt.abs() : q! * (px ?? 0);
        if (monto <= 0) { nIgn++; continue; }
        nuevas.add(OpImportada(f, tk, venta && !compra ? -q! : q!, monto, '')); nOps++;
      } else if (tiene(t, ['dividend', 'dividendo'])) {
        if (mt != null) { dividendos.add((f, tiene(t, ['tax', 'withh', 'impuesto', 'retenc']) ? -mt.abs() : mt, tk)); nDiv++; }
      } else if (tiene(t, ['withh', 'retención', 'retencion', 'impuesto', 'tax'])) {
        if (mt != null) { dividendos.add((f, -mt.abs(), tk)); nDiv++; }
      } else if (tiene(t, ['withdraw', 'retiro', 'egreso', 'transfer out', 'rescate'])) {
        if (mt != null) { journal.add((f, -mt.abs())); nDep++; }
      } else if (tiene(t, ['deposit', 'depósito', 'deposito', 'abono', 'aporte', 'transfer in', 'transfer received', 'funds received', 'electronic funds', 'wire in', 'funding', 'ingreso', 'contribution', 'jnlc'])) {
        if (mt != null) { journal.add((f, mt.abs())); nDep++; }
      } else {
        nIgn++;
      }
    }
    if (nOps + nDep + nDiv == 0) return false;
    // Mismo día sin hora: primero las compras (así una venta del día no parece venta sin compra).
    nuevas.sort((x, y) { final k = x.f.compareTo(y.f); return k != 0 ? k : (y.n > 0 ? 1 : 0).compareTo(x.n > 0 ? 1 : 0); });
    ops.addAll(nuevas);
    ops.sort((x, y) { final k = x.f.compareTo(y.f); return k != 0 ? k : (y.n > 0 ? 1 : 0).compareTo(x.n > 0 ? 1 : 0); });
    journal.sort((x, y) => x.$1.compareTo(y.$1));
    if (a != null) { desdeFT = desdeFT == null || a.isBefore(desdeFT!) ? a : desdeFT; hastaFT = hastaFT == null || b!.isAfter(hastaFT!) ? b : hastaFT; }
    archivos.add((nombre, 'Movimientos (formato general)',
        '$nOps compras y ventas · $nDep depósitos o retiros · $nDiv dividendos o impuestos${nIgn > 0 ? ' · $nIgn filas sin usar' : ''}${a == null ? '' : ' · del ${fechaDmy(a)} al ${fechaDmy(b!)}'}'));
    return true;
  }

  /// Posiciones resultantes (acciones y costo promedio). Si hay ventas sin compras previas, faltan meses.
  (Map<String, (double, double)>, List<String>) posiciones() {
    final p = <String, (double, double)>{};
    final faltan = <String>[];
    for (final o in ops) {
      final (acc, costo) = p[o.tk] ?? (0.0, 0.0);
      if (o.n > 0) {
        final nuevo = acc + o.n;
        p[o.tk] = (nuevo, nuevo <= 0 ? 0 : (acc * costo + o.monto) / nuevo);
      } else {
        final nuevo = acc + o.n;
        if (nuevo < -1e-6 && !faltan.contains(o.tk)) faltan.add(o.tk);
        p[o.tk] = (nuevo < 1e-6 ? 0 : nuevo, nuevo < 1e-6 ? 0 : costo);
      }
    }
    p.removeWhere((k, v) => v.$1 <= 1e-6);
    return (p, faltan);
  }

  bool get completa => ops.isNotEmpty && posiciones().$2.isEmpty;
}

String fechaDmy(DateTime d) => '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
String _iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Pantalla: elegir archivos, ver lo que se leyó y actualizar la cartera.
class VhImportar extends StatefulWidget {
  final VhModelo m;
  const VhImportar(this.m, {super.key});
  @override
  State<VhImportar> createState() => _VhImportarState();
}

class _VhImportarState extends State<VhImportar> {
  Importacion? _imp;
  bool _leyendo = false, _guardando = false;
  String? _error;

  Future<void> _elegir() async {
    setState(() { _leyendo = true; _error = null; });
    try {
      const tipos = XTypeGroup(label: 'CSV', extensions: ['csv', 'CSV', 'txt', 'xlsx', 'xls', 'pdf'],
          mimeTypes: ['text/csv', 'text/comma-separated-values', 'application/csv', 'application/vnd.ms-excel', 'text/plain', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', 'application/pdf'],
          uniformTypeIdentifiers: ['public.comma-separated-values-text']);
      final fs = await openFiles(acceptedTypeGroups: [tipos]);
      if (fs.isEmpty) { setState(() => _leyendo = false); return; }
      final imp = _imp ?? Importacion();
      for (final f in fs) { imp.leer(f.name, await f.readAsBytes()); }
      setState(() { _imp = imp; _leyendo = false; });
    } catch (e) {
      setState(() { _leyendo = false; _error = 'No se pudo leer: $e'; });
    }
  }

  Future<void> _guardar() async {
    final imp = _imp!, m = widget.m;
    final c = Supabase.instance.client, uid = c.auth.currentUser?.id;
    if (uid == null) { setState(() => _error = 'Inicia sesión para guardar.'); return; }
    final (pos, _) = imp.posiciones();
    final reemplaza = !m.admin && imp.completa;
    final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('¿Actualizar tu cartera?'),
      content: Text(reemplaza
          ? 'Tu cartera quedará con ${pos.length} posiciones y ${imp.ops.length} operaciones de tus archivos. Lo que habías anotado a mano en la app se reemplaza.'
          : m.admin
              ? 'Se actualizan tus depósitos (${usd(imp.totalFlujos, 2)}). Tus acciones y costos siguen saliendo de tu registro de operaciones.'
              : 'Se guardan tus depósitos y dividendos. Tus posiciones no cambian porque faltan meses de movimientos.'),
      actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Actualizar'))],
    ));
    if (ok != true) return;
    setState(() { _guardando = true; _error = null; });
    try {
      await c.from('vh_importacion').upsert({
        'user_id': uid,
        'depositos': [for (final e in imp.flujos) [_iso(e.$1), double.parse(e.$2.toStringAsFixed(2))]],
        'dividendos': m.admin ? [] : [for (final e in imp.dividendos) [_iso(e.$1), double.parse(e.$2.toStringAsFixed(2)), e.$3]],
        'caja': m.admin || !imp.hayFinTrans ? null : imp.caja,
        'caja_fecha': imp.cajaFecha == null || m.admin ? null : _iso(imp.cajaFecha!.toLocal()),
        'archivos': [for (final a in imp.archivos) {'nombre': a.$1, 'tipo': a.$2, 'detalle': a.$3}],
        'actualizado': DateTime.now().toIso8601String(),
      });
      if (reemplaza) {
        await c.from('transactions').delete().eq('user_id', uid);
        await c.from('holdings').delete().eq('user_id', uid);
        if (imp.ops.isNotEmpty) {
          await c.from('transactions').insert([for (final o in imp.ops) {
            'user_id': uid, 'ticker': o.tk, 'fecha': _iso(o.f), 'pares': o.n, 'precio': double.parse(o.precio.toStringAsFixed(4)),
            'nota': o.n < 0 ? 'venta · FinTrans ${o.orden}' : 'compra · FinTrans ${o.orden}',
          }]);
        }
        if (pos.isNotEmpty) {
          await c.from('holdings').insert([for (final e in pos.entries) {
            'user_id': uid, 'ticker': e.key, 'cantidad': e.value.$1, 'precio_compra': double.parse(e.value.$2.toStringAsFixed(4)),
          }]);
        }
      }
      await m.cargar();
      await m.enVivo();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cartera actualizada con tus archivos')));
      Navigator.pop(context);
    } catch (e) {
      setState(() => _error = '$e'.contains('vh_importacion')
          ? 'Falta activar la importación en la base de datos (SQL de V.H. Capital).'
          : 'No se pudo guardar: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final imp = _imp, m = widget.m;
    return Scaffold(
      appBar: AppBar(title: const Text('Importar mi cartera')),
      body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 820), child: ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(colors: [Color(0xFF14304F), Color(0xFF123524)])),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [Icon(Icons.upload_file, color: Colors.white), SizedBox(width: 8),
              Text('Tu cartera en un minuto', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))]),
            const SizedBox(height: 8),
            const Text('Pide a tu bróker o fintech el historial de tu cuenta y súbelo aquí: la app arma sola tus posiciones, costos, depósitos, dividendos y rentabilidad.',
                style: TextStyle(fontSize: 13.5)),
            const SizedBox(height: 12),
            _paso('1', 'Pide tus archivos', 'Cada bróker los entrega distinto: búscalos en la app o web de tu bróker (secciones como «Documentos», «Estados de cuenta», «Historial» o «Movimientos») o pídelos a su soporte. Abajo tienes un mensaje listo para copiar.'),
            _paso('2', 'Qué deben incluir', '• Depósitos y retiros de dinero (fecha y monto).\n• Movimientos de la cuenta de inversión: compras, ventas, dividendos e impuestos retenidos, con fecha, ticker, cantidad, precio y monto.\n• Todo desde que abriste la cuenta (si vienen por mes, todos los meses).'),
            _paso('3', 'Formato', 'CSV. Si te lo dan en Excel, ábrelo y guárdalo como CSV. Los PDF no se pueden leer.'),
            _paso('4', 'Súbelos', 'Elige todos los archivos a la vez. Se leen en este equipo: solo se guardan los números, nunca los archivos.'),
            const SizedBox(height: 4),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(onPressed: () => _copiar(_mensaje, 'Mensaje copiado: pégalo en el chat o correo de tu bróker'),
                  icon: const Icon(Icons.copy, size: 16), label: const Text('Copiar mensaje para mi bróker')),
              OutlinedButton.icon(onPressed: _verPlantilla, icon: const Icon(Icons.table_chart_outlined, size: 16), label: const Text('¿Sin archivo? Usa la plantilla')),
            ]),
          ]),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: FilledButton.icon(onPressed: _leyendo || _guardando ? null : _elegir,
              icon: _leyendo ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.attach_file),
              label: Text(imp == null ? 'Elegir archivos' : 'Agregar más archivos'))),
          if (imp != null) ...[
            const SizedBox(width: 8),
            OutlinedButton(onPressed: _guardando ? null : () => setState(() => _imp = null), child: const Text('Empezar de nuevo')),
          ],
        ]),
        if (_error != null) Aviso(_error!, color: AppColors.down),
        if (imp != null) ...[
          const Titulo('Archivos leídos'),
          for (final a in imp.archivos) Card(child: ListTile(
            leading: Icon(a.$2 == 'no reconocido' || a.$2 == 'vacío' ? Icons.error_outline : Icons.check_circle,
                color: a.$2 == 'no reconocido' || a.$2 == 'vacío' ? AppColors.down : AppColors.up),
            title: Text(a.$1, overflow: TextOverflow.ellipsis), subtitle: Text('${a.$2} · ${a.$3}'),
          )),
          const Titulo('Lo que encontré'),
          _resumen(imp),
          ..._avisos(imp),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
            onPressed: _guardando || (imp.flujos.isEmpty && imp.ops.isEmpty) ? null : _guardar,
            icon: _guardando ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.sync),
            label: Text(m.admin ? 'Actualizar mis depósitos' : imp.completa ? 'Actualizar mi cartera' : 'Guardar depósitos y dividendos'),
          ),
        ],
      ]))),
    );
  }

  static const _mensaje = 'Hola, necesito el historial completo de mi cuenta, desde que la abrí hasta hoy, en formato CSV o Excel:\n'
      '1) Todos mis depósitos y retiros de dinero (fecha y monto).\n'
      '2) Todos los movimientos de mi cuenta de inversión: compras, ventas, dividendos, impuestos retenidos y comisiones, '
      'con fecha, ticker, cantidad, precio y monto de cada uno.\n¡Gracias!';
  static const _plantilla = 'fecha;tipo;ticker;cantidad;precio;monto\n'
      '15-01-2026;deposito;;;;500\n'
      '16-01-2026;compra;AAPL;2;230,50;461,00\n'
      '20-02-2026;dividendo;AAPL;;;0,44\n'
      '20-02-2026;impuesto;AAPL;;;0,07\n'
      '10-03-2026;venta;AAPL;2;245,00;490,00\n'
      '15-03-2026;retiro;;;;100';

  void _copiar(String t, String aviso) {
    Clipboard.setData(ClipboardData(text: t));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(aviso)));
  }

  void _verPlantilla() => showDialog(context: context, builder: (d) => AlertDialog(
        title: const Text('Plantilla para cargar a mano'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Si tu bróker no te entrega un archivo, copia esta plantilla en Excel o en un bloc de notas, reemplaza los ejemplos por tus movimientos y guárdala como CSV.',
              style: TextStyle(fontSize: 13)),
          const SizedBox(height: 8),
          const Text('Tipos: deposito, retiro, compra, venta, dividendo, impuesto. Montos en dólares. Fecha día-mes-año.', style: TextStyle(fontSize: 12, color: AppColors.mut)),
          const SizedBox(height: 10),
          Container(width: double.infinity, padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFF0B0F17), borderRadius: BorderRadius.circular(8)),
              child: const SelectableText(_plantilla, style: TextStyle(fontFamily: 'monospace', fontSize: 12))),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cerrar')),
          FilledButton.icon(onPressed: () { Navigator.pop(d); _copiar(_plantilla, 'Plantilla copiada'); }, icon: const Icon(Icons.copy, size: 16), label: const Text('Copiar plantilla'))],
      ));

  Widget _paso(String n, String t, String d) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CircleAvatar(radius: 12, backgroundColor: const Color(0xFF2F81F7), child: Text(n, style: const TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w700))),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(d, style: const TextStyle(fontSize: 12.5, color: AppColors.mut)),
        ])),
      ]));

  Widget _resumen(Importacion imp) {
    final (pos, _) = imp.posiciones();
    final comp = imp.ops.where((o) => o.n > 0).length, vent = imp.ops.length - comp;
    final tiles = [
      ('Dinero aportado', imp.flujos.isEmpty ? '—' : usd(imp.totalFlujos, 2), imp.depositos.isNotEmpty ? '${imp.depositos.length} depósitos y retiros' : '${imp.journal.length} movimientos de dinero'),
      ('Operaciones', '${imp.ops.length}', '$comp compras · $vent ventas'),
      ('Dividendos netos', usd(imp.totalDividendos, 2), '${imp.dividendos.length} movimientos'),
      ('Caja en la cuenta', imp.caja == null ? '—' : usd(imp.caja, 2), imp.cajaFecha == null ? '' : 'al ${fechaDmy(imp.cajaFecha!.toLocal())}'),
    ];
    return Column(children: [
      LayoutBuilder(builder: (c, k) {
        final w = k.maxWidth >= 600 ? (k.maxWidth - 24) / 4 : (k.maxWidth - 8) / 2;
        return Wrap(spacing: 8, runSpacing: 8, children: [for (final t in tiles) SizedBox(width: w, child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t.$1, style: const TextStyle(fontSize: 12, color: AppColors.mut)),
          const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, child: Text(t.$2, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
          Text(t.$3, style: const TextStyle(fontSize: 11, color: AppColors.mut)),
        ])))]);
      }),
      if (pos.isNotEmpty && imp.completa) ...[
        const SizedBox(height: 10),
        Panel(child: Column(children: [
          const Row(children: [
            Expanded(flex: 3, child: Text('Activo', style: TextStyle(fontSize: 12, color: AppColors.mut))),
            Expanded(flex: 2, child: Text('Acciones', textAlign: TextAlign.right, style: TextStyle(fontSize: 12, color: AppColors.mut))),
            Expanded(flex: 2, child: Text('Costo prom.', textAlign: TextAlign.right, style: TextStyle(fontSize: 12, color: AppColors.mut))),
          ]),
          const Divider(),
          for (final e in (pos.entries.toList()..sort((a, b) => (b.value.$1 * b.value.$2).compareTo(a.value.$1 * a.value.$2))))
            Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(children: [
              Expanded(flex: 3, child: Row(children: [LogoActivo(e.key, tam: 26), const SizedBox(width: 8), Text(e.key, style: const TextStyle(fontWeight: FontWeight.w700))])),
              Expanded(flex: 2, child: Text(nf(e.value.$1, e.value.$1 % 1 == 0 ? 0 : 4), textAlign: TextAlign.right)),
              Expanded(flex: 2, child: Text(usd(e.value.$2, 2), textAlign: TextAlign.right)),
            ])),
        ])),
      ],
    ]);
  }

  List<Widget> _avisos(Importacion imp) {
    final (_, faltan) = imp.posiciones();
    return [
      if (widget.m.admin) const Aviso('Cuenta V.H. Capital: tus acciones y costos salen de tu registro de operaciones; aquí solo se actualizan tus depósitos.', color: Color(0xFF2F81F7)),
      if (faltan.isNotEmpty) Aviso('Faltan meses anteriores: hay ventas de ${faltan.join(', ')} sin compras previas en los archivos. Para armar tus posiciones, sube los movimientos desde que abriste la cuenta${imp.desdeFT == null ? '' : ' (lo más antiguo que subiste es del ${fechaDmy(imp.desdeFT!)})'}.'),
      if (imp.ops.isNotEmpty && imp.flujos.isEmpty) const Aviso('No encontré depósitos ni retiros. Sube también tu historial de depósitos para que la rentabilidad «desde el inicio» sea exacta.', color: Color(0xFF2F81F7)),
      if (imp.otros.isNotEmpty) Nota('Movimientos no usados: ${imp.otros.entries.map((e) => '${e.key} (${e.value})').join(', ')}. Afectan solo la caja.'),
      ...imp.avisos.map((a) => Aviso(a)),
    ];
  }
}

/// Botón destacado para abrir la importación (Inicio de un usuario nuevo, Cartera y Perfil).
class BotonImportar extends StatelessWidget {
  final VhModelo m;
  final bool grande;
  const BotonImportar(this.m, {super.key, this.grande = false});
  void abrir(BuildContext c) => Navigator.of(c).push(MaterialPageRoute(builder: (_) => VhImportar(m)));
  @override
  Widget build(BuildContext context) {
    if (!grande) return OutlinedButton.icon(onPressed: () => abrir(context), icon: const Icon(Icons.upload_file, size: 18), label: const Text('Importar'));
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => abrir(context),
      child: Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(colors: [Color(0xFF2F81F7), Color(0xFF3FB950)])),
        child: const Row(children: [
          Icon(Icons.upload_file, color: Colors.white, size: 34),
          SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Carga tu cartera en un minuto', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
            SizedBox(height: 4),
            Text('Sube el historial que te entrega tu bróker o fintech y la app arma tus posiciones, costos y rentabilidad.',
                style: TextStyle(color: Colors.white, fontSize: 13)),
          ])),
          Icon(Icons.chevron_right, color: Colors.white),
        ]),
      ),
    );
  }
}
