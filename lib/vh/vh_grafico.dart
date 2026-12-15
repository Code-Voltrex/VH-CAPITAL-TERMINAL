// Gráfico de precio interactivo de V.H. Capital (sin librerías externas).
// Línea con área, medias de 50 y 200 días, línea de referencia (tu costo), volumen y cursor:
// al tocar o arrastrar muestra fecha, precio, variación y medias de ese punto.
import 'dart:math' as math;
// Material Design.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
// Paleta común.
import '../theme.dart';
// Formato de números.
import 'vh_util.dart';

// Meses abreviados en español.
const _mes = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

/// Fecha corta según el rango: hora (intradía), día y mes, o mes y año.
String fechaCorta(DateTime d, {bool intradia = false, bool largo = false}) {
  // Intradía: hora y minuto.
  if (intradia) return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  // Rangos de años: mes y año.
  if (largo) return '${_mes[d.month - 1]} ${d.year.toString().substring(2)}';
  // Resto: día y mes.
  return '${d.day} ${_mes[d.month - 1]}';
}

/// Zoom de un gráfico: ventana visible [a, b) sobre n puntos.
/// Pellizco con dos dedos (teléfono) o rueda del mouse (Windows); doble toque vuelve a ver todo.
class ZoomGrafico {
  int n = 0, a = 0, b = 0;
  final _ptr = <int, Offset>{};
  double? _d0;
  int _a0 = 0, _b0 = 0;
  bool get activo => n > 0 && (a > 0 || b < n);
  double get factor => b - a <= 0 ? 1 : n / (b - a);
  void ajustar(int total) { if (total != n) { n = total; a = 0; b = total; } }
  void reiniciar() { a = 0; b = n; }
  // Acerca (f > 1) o aleja (f < 1) manteniendo fijo el punto fx (0–1 del ancho).
  void zoom(double fx, double f, {int a0 = -1, int b0 = -1}) {
    final ia = a0 < 0 ? a : a0, ib = b0 < 0 ? b : b0;
    final span = ib - ia;
    final nuevo = (span / f).round().clamp(math.min(10, n), n).toInt();
    final centro = ia + fx.clamp(0.0, 1.0) * span;
    var na = (centro - fx.clamp(0.0, 1.0) * nuevo).round();
    na = na.clamp(0, n - nuevo).toInt();
    a = na; b = na + nuevo;
  }
  // Seguimiento de dedos para el pellizco (no compite con el desplazamiento de la página).
  bool puntero(PointerEvent e, double ancho, double izq, double der) {
    if (e is PointerDownEvent) { _ptr[e.pointer] = e.localPosition; if (_ptr.length == 2) { _d0 = _dist(); _a0 = a; _b0 = b; } return false; }
    if (e is PointerUpEvent || e is PointerCancelEvent) { _ptr.remove(e.pointer); if (_ptr.length < 2) _d0 = null; return false; }
    if (e is PointerMoveEvent && _ptr.containsKey(e.pointer)) {
      _ptr[e.pointer] = e.localPosition;
      if (_ptr.length == 2 && _d0 != null && _d0! > 0) {
        final c = (_ptr.values.first.dx + _ptr.values.last.dx) / 2;
        zoom((c - izq) / (ancho - izq - der), _dist() / _d0!, a0: _a0, b0: _b0);
        return true;
      }
    }
    // En Windows: Ctrl + rueda (la rueda sola sigue desplazando la página).
    if (e is PointerScrollEvent && HardwareKeyboard.instance.isControlPressed) {
      zoom((e.localPosition.dx - izq) / (ancho - izq - der), e.scrollDelta.dy < 0 ? 1.25 : 0.8);
      return true;
    }
    return false;
  }
  double _dist() => (_ptr.values.first - _ptr.values.last).distance;
  bool get pellizcando => _ptr.length >= 2;
}

/// Etiqueta «Zoom ×2 · doble toque para ver todo».
Widget etiquetaZoom(ZoomGrafico z) => Positioned(left: 6, top: 4, child: IgnorePointer(child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: const Color(0xE6151B26), borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.line)),
      child: Text('Zoom ×${z.factor.toStringAsFixed(1).replaceAll('.', ',')} · doble toque o doble clic para ver todo', style: const TextStyle(fontSize: 12, color: AppColors.mut)),
    )));

/// Gráfico de precio con cursor.
class GraficoPrecio extends StatefulWidget {
  // Fechas (opcional: sin fechas, el cursor muestra la posición).
  final List<DateTime>? t;
  // Cierres.
  final List<double> c;
  // Volumen (opcional: barras abajo).
  final List<double>? v;
  // Medias (misma largura que c; null donde no hay dato).
  final List<double?>? sma50, sma200;
  // Línea de referencia (por ejemplo, tu costo) y su nombre.
  final double? ref;
  final String refNombre;
  // Alto total.
  final double alto;
  // ¿Velas de minutos? ¿Rango de varios años?
  final bool intradia, largo;
  // Precio de cierre anterior (para la variación en intradía).
  final double? base;
  // Moneda para las etiquetas.
  final String moneda;
  // Constructor.
  const GraficoPrecio({super.key, this.t, required this.c, this.v, this.sma50, this.sma200, this.ref, this.refNombre = 'Tu costo',
      this.alto = 240, this.intradia = false, this.largo = false, this.base, this.moneda = 'US\$'});
  @override
  State<GraficoPrecio> createState() => _GraficoPrecioState();
}

class _GraficoPrecioState extends State<GraficoPrecio> {
  // Índice bajo el cursor (null = sin cursor).
  int? _i;
  final _z = ZoomGrafico();

  // Lo visible según el zoom (mismos datos, recortados).
  GraficoPrecio _vista() {
    final g = widget;
    if (!_z.activo) return g;
    List<X>? r<X>(List<X>? l) => l == null || l.length != g.c.length ? l : l.sublist(_z.a, _z.b);
    return GraficoPrecio(t: r(g.t), c: g.c.sublist(_z.a, _z.b), v: r(g.v), sma50: r(g.sma50), sma200: r(g.sma200), ref: g.ref, refNombre: g.refNombre,
        alto: g.alto, intradia: g.intradia, largo: g.largo, base: g.base, moneda: g.moneda);
  }

  // Convierte la posición del dedo en el índice más cercano.
  void _mover(Offset p, double ancho) {
    if (_z.pellizcando) return;
    final n = _vista().c.length;
    if (n < 2) return;
    final i = ((p.dx - _GraficoPainter.margenIzq) / (ancho - _GraficoPainter.margenIzq - _GraficoPainter.margenDer) * (n - 1)).round().clamp(0, n - 1);
    if (i != _i) setState(() => _i = i);
  }

  @override
  Widget build(BuildContext context) {
    // Sin datos suficientes: aviso discreto.
    if (widget.c.length < 2) {
      return SizedBox(height: widget.alto, child: const Center(child: Nota('Sin datos para graficar')));
    }
    _z.ajustar(widget.c.length);
    return LayoutBuilder(builder: (ctx, k) => Listener(
        // Pellizco (dos dedos) o rueda del mouse: zoom.
        onPointerDown: (e) => _z.puntero(e, k.maxWidth, _GraficoPainter.margenIzq, _GraficoPainter.margenDer),
        onPointerUp: (e) => _z.puntero(e, k.maxWidth, _GraficoPainter.margenIzq, _GraficoPainter.margenDer),
        onPointerCancel: (e) => _z.puntero(e, k.maxWidth, _GraficoPainter.margenIzq, _GraficoPainter.margenDer),
        onPointerMove: (e) { if (_z.puntero(e, k.maxWidth, _GraficoPainter.margenIzq, _GraficoPainter.margenDer)) setState(() => _i = null); },
        onPointerSignal: (e) { if (e is PointerScrollEvent && _z.puntero(e, k.maxWidth, _GraficoPainter.margenIzq, _GraficoPainter.margenDer)) setState(() => _i = null); },
        child: Stack(children: [GestureDetector(
          // Tocar, arrastrar y soltar mueven el cursor; doble toque lo quita y vuelve a ver todo.
          onTapDown: (d) => _mover(d.localPosition, k.maxWidth),
          onHorizontalDragStart: (d) => _mover(d.localPosition, k.maxWidth),
          onHorizontalDragUpdate: (d) => _mover(d.localPosition, k.maxWidth),
          onDoubleTap: () => setState(() { _i = null; _z.reiniciar(); }),
          child: MouseRegion(
            // En Windows el cursor sigue al mouse.
            onHover: (e) => _mover(e.localPosition, k.maxWidth),
            onExit: (_) => setState(() => _i = null),
            child: SizedBox(
              height: widget.alto,
              width: k.maxWidth,
              child: CustomPaint(painter: _GraficoPainter(_vista(), _i)),
            ),
          ),
        ), if (_z.activo) etiquetaZoom(_z)])));
  }
}

class _GraficoPainter extends CustomPainter {
  // Datos y cursor.
  final GraficoPrecio g;
  final int? i;
  _GraficoPainter(this.g, this.i);
  // Márgenes del área de dibujo (eje de precios a la derecha).
  static const margenIzq = 4.0, margenDer = 54.0, margenSup = 8.0, margenInf = 20.0;

  // Valor «redondo» para las divisiones del eje.
  static double _redondo(double x) {
    final e = math.pow(10, (math.log(x) / math.ln10).floor()).toDouble();
    final f = x / e;
    return (f < 1.5 ? 1 : f < 3 ? 2 : f < 7 ? 5 : 10) * e;
  }

  // Dibuja texto en una posición.
  void _texto(Canvas cv, String s, Offset o, {Color color = AppColors.mut, double tam = 10.5, bool negrita = false, TextAlign al = TextAlign.left, Color? fondo}) {
    final tp = TextPainter(text: TextSpan(text: s, style: TextStyle(color: color, fontSize: tam, fontWeight: negrita ? FontWeight.w700 : FontWeight.w400)),
        textDirection: TextDirection.ltr)..layout();
    var x = o.dx;
    if (al == TextAlign.right) x -= tp.width;
    if (al == TextAlign.center) x -= tp.width / 2;
    if (fondo != null) {
      cv.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - 4, o.dy - 2, tp.width + 8, tp.height + 4), const Radius.circular(4)), Paint()..color = fondo);
    }
    tp.paint(cv, Offset(x, o.dy));
  }

  @override
  void paint(Canvas cv, Size s) {
    final c = g.c, n = c.length;
    // Alto del volumen (22% si hay volumen).
    final hayVol = g.v != null && g.v!.length == n && g.v!.any((x) => x > 0);
    final altoVol = hayVol ? s.height * 0.2 : 0.0;
    final area = Rect.fromLTRB(margenIzq, margenSup, s.width - margenDer, s.height - margenInf - altoVol);
    // Rango vertical con precio, medias y referencia.
    var mn = c.reduce(math.min), mx = c.reduce(math.max);
    for (final l in [g.sma50, g.sma200]) {
      if (l == null) continue;
      for (final x in l) { if (x != null) { mn = math.min(mn, x); mx = math.max(mx, x); } }
    }
    if (g.ref != null) { mn = math.min(mn, g.ref!); mx = math.max(mx, g.ref!); }
    if (mx == mn) { mx += 1; mn -= 1; }
    final pad = (mx - mn) * 0.06; mn -= pad; mx += pad;
    double x(int k) => area.left + k / (n - 1) * area.width;
    double y(double v) => area.bottom - (v - mn) / (mx - mn) * area.height;
    // Rejilla horizontal y eje de precios.
    final paso = _redondo((mx - mn) / 4);
    final rej = Paint()..color = AppColors.line.withOpacity(0.6)..strokeWidth = 1;
    for (var v = (mn / paso).ceil() * paso; v <= mx; v += paso) {
      cv.drawLine(Offset(area.left, y(v)), Offset(area.right, y(v)), rej);
      // La etiqueta del eje se omite si chocaría con la del último precio.
      if ((y(v) - y(c.last)).abs() >= 16) _texto(cv, nf(v, v.abs() >= 1000 ? 0 : 2), Offset(area.right + 6, y(v) - 7));
    }
    // Fechas en el eje inferior (4 marcas).
    if (g.t != null && g.t!.length == n) {
      for (final f in [0.0, 0.33, 0.66, 1.0]) {
        final k = ((n - 1) * f).round();
        _texto(cv, fechaCorta(g.t![k], intradia: g.intradia, largo: g.largo), Offset(x(k), s.height - margenInf + 4),
            al: f == 0 ? TextAlign.left : f == 1 ? TextAlign.right : TextAlign.center);
      }
    }
    // Color: verde si sube en el rango, rojo si baja.
    final b = g.base ?? c.first;
    final col = c.last >= b ? AppColors.up : AppColors.down;
    // Área bajo la línea (degradado suave).
    final camino = Path()..moveTo(x(0), y(c[0]));
    for (var k = 1; k < n; k++) { camino.lineTo(x(k), y(c[k])); }
    final relleno = Path.from(camino)..lineTo(x(n - 1), area.bottom)..lineTo(x(0), area.bottom)..close();
    cv.drawPath(relleno, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: [col.withOpacity(0.22), col.withOpacity(0.0)]).createShader(area));
    // Medias móviles.
    void media(List<double?>? l, Color cl) {
      if (l == null || l.length != n) return;
      final p = Path(); var empezo = false;
      for (var k = 0; k < n; k++) {
        final v = l[k]; if (v == null) continue;
        if (!empezo) { p.moveTo(x(k), y(v)); empezo = true; } else { p.lineTo(x(k), y(v)); }
      }
      cv.drawPath(p, Paint()..color = cl..strokeWidth = 1.4..style = PaintingStyle.stroke);
    }
    media(g.sma200, const Color(0xFFC724B1));
    media(g.sma50, const Color(0xFFE3B341));
    // Línea de referencia punteada (tu costo) con su etiqueta.
    if (g.ref != null) {
      final pr = Paint()..color = const Color(0xFF6FB3FF)..strokeWidth = 1.2;
      for (double xx = area.left; xx < area.right; xx += 9) { cv.drawLine(Offset(xx, y(g.ref!)), Offset(math.min(xx + 5, area.right), y(g.ref!)), pr); }
      _texto(cv, '${g.refNombre} ${nf(g.ref, 2)}', Offset(area.left + 4, y(g.ref!) - 15), color: const Color(0xFF9CC9FF), tam: 10, fondo: AppColors.bg.withOpacity(0.8));
    }
    // Línea de precio.
    cv.drawPath(camino, Paint()..color = col..strokeWidth = 2..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round);
    // Último precio en el eje.
    _texto(cv, nf(c.last, c.last.abs() >= 1000 ? 0 : 2), Offset(area.right + 4, y(c.last) - 8), color: AppColors.bg, negrita: true, fondo: col);
    // Volumen.
    if (hayVol) {
      final vmax = g.v!.reduce(math.max);
      final top = s.height - margenInf - altoVol + 6, alto = altoVol - 8;
      final ancho = math.max(1.0, area.width / n * 0.7);
      for (var k = 0; k < n; k++) {
        final h = vmax == 0 ? 0.0 : g.v![k] / vmax * alto;
        final sube = k == 0 ? true : c[k] >= c[k - 1];
        cv.drawRect(Rect.fromLTWH(x(k) - ancho / 2, top + alto - h, ancho, h), Paint()..color = (sube ? AppColors.up : AppColors.down).withOpacity(0.45));
      }
    }
    // Cursor: línea vertical, punto y recuadro con los datos del punto.
    if (i != null && i! < n) {
      final k = i!;
      cv.drawLine(Offset(x(k), area.top), Offset(x(k), s.height - margenInf), Paint()..color = AppColors.mut..strokeWidth = 1);
      cv.drawCircle(Offset(x(k), y(c[k])), 4.5, Paint()..color = col);
      cv.drawCircle(Offset(x(k), y(c[k])), 4.5, Paint()..color = AppColors.bg..style = PaintingStyle.stroke..strokeWidth = 1.5);
      final lineas = <String>[
        if (g.t != null && g.t!.length == n) fechaCorta(g.t![k], intradia: g.intradia) + (g.intradia ? '' : ' ${g.t![k].year}'),
        '${g.moneda}${nf(c[k])}  ${pct(c[k] / b - 1, 2)} ${g.base != null ? 'vs cierre anterior' : 'en el período'}',
        if (g.sma50 != null && g.sma50!.length == n && g.sma50![k] != null) 'Media 50: ${nf(g.sma50![k])}',
        if (g.sma200 != null && g.sma200!.length == n && g.sma200![k] != null) 'Media 200: ${nf(g.sma200![k])}',
        if (hayVol) 'Volumen: ${volCorto(g.v![k])}',
      ];
      // Recuadro al lado contrario del cursor para no taparlo.
      final izq = x(k) > area.center.dx;
      final ancho = 150.0, alto = lineas.length * 15.0 + 10;
      final r = Rect.fromLTWH(izq ? area.left + 4 : area.right - ancho - 4, area.top + 2, ancho, alto);
      cv.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(6)), Paint()..color = const Color(0xF01F2A3D));
      for (var j = 0; j < lineas.length; j++) {
        _texto(cv, lineas[j], Offset(r.left + 8, r.top + 5 + j * 15.0), color: j == 1 ? AppColors.txt : AppColors.mut, tam: 11, negrita: j == 1);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GraficoPainter o) => o.i != i || o.g != g;
}

/// Volumen abreviado: 1,2 mil · 3,4 M · 5,6 mil M.
String volCorto(double v) {
  if (v >= 1e9) return '${nf(v / 1e9, 1)} mil M';
  if (v >= 1e6) return '${nf(v / 1e6, 1)} M';
  if (v >= 1e3) return '${nf(v / 1e3, 1)} mil';
  return nf(v, 0);
}

/// Medias móviles simples alineadas con la serie (null donde no alcanza la ventana).
List<double?> mediaMovil(List<double> c, int k) {
  final out = List<double?>.filled(c.length, null);
  var suma = 0.0;
  for (var i = 0; i < c.length; i++) {
    suma += c[i];
    if (i >= k) suma -= c[i - k];
    if (i >= k - 1) out[i] = suma / k;
  }
  return out;
}

/// Barra de posición (por ejemplo, el precio dentro del rango de 52 semanas).
class BarraRango extends StatelessWidget {
  // Mínimo, máximo y valor actual.
  final double min, max, valor;
  // Constructor.
  const BarraRango(this.min, this.max, this.valor, {super.key});
  @override
  Widget build(BuildContext context) {
    // Posición 0–1 del valor dentro del rango.
    final f = max == min ? 0.5 : ((valor - min) / (max - min)).clamp(0.0, 1.0);
    // Pintor propio (funciona dentro de filas de alto parejo).
    return SizedBox(height: 14, width: double.infinity, child: CustomPaint(painter: _PintaRango(f.toDouble())));
  }
}

// Riel con degradado rojo→verde y un marcador.
class _PintaRango extends CustomPainter {
  final double f;
  _PintaRango(this.f);
  @override
  void paint(Canvas canvas, Size size) {
    final riel = Rect.fromLTWH(0, 5, size.width, 4);
    canvas.drawRRect(RRect.fromRectAndRadius(riel, const Radius.circular(2)),
        Paint()..shader = const LinearGradient(colors: [AppColors.down, AppColors.warn, AppColors.up]).createShader(riel));
    final x = (size.width - 12) * f;
    final marca = RRect.fromRectAndRadius(Rect.fromLTWH(x, 0, 12, 14), const Radius.circular(3));
    canvas.drawRRect(marca, Paint()..color = AppColors.txt);
    canvas.drawRRect(marca, Paint()..color = AppColors.bg..style = PaintingStyle.stroke..strokeWidth = 2);
  }
  @override
  bool shouldRepaint(_PintaRango o) => o.f != f;
}
