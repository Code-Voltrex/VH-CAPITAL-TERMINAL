// Utilidades del módulo VH Capital: formato de números, colores y widgets pequeños.
// Material Design (Color, Widget, Container…).
import 'package:flutter/material.dart';
import 'vh_ayuda.dart';
// Paleta común de la app (fondo #0B0E14).
import '../theme.dart';

// Convierte cualquier valor JSON (num, String o null) a double.
double? toD(dynamic v) => v == null
    // Si ya es número, lo pasa a double.
    ? null
    : (v is num ? v.toDouble() : double.tryParse(v.toString()));

// Formatea un número al estilo chileno: miles con punto y decimales con coma.
String nf(double? x, [int d = 2]) {
  // Sin dato o no numérico: guion largo.
  if (x == null || x.isNaN || x.isInfinite) return '—';
  // Guarda el signo aparte para usar el signo menos tipográfico.
  final neg = x < 0;
  // Redondea al número de decimales pedido.
  final partes = x.abs().toStringAsFixed(d).split('.');
  // Parte entera sin separadores.
  final ent = partes[0];
  // Acumula la parte entera con puntos de miles.
  final b = StringBuffer();
  // Recorre cada dígito.
  for (var i = 0; i < ent.length; i++) {
    // Inserta un punto cada tres dígitos contados desde la derecha.
    if (i > 0 && (ent.length - i) % 3 == 0) b.write('.');
    // Escribe el dígito.
    b.write(ent[i]);
  }
  // Une signo, entero y decimales con coma.
  return '${neg ? '−' : ''}$b${d > 0 ? ',${partes[1]}' : ''}';
}

// Monto en dólares: «US$1.234,56» o «−US$47».
String usd(double? x, [int d = 2]) =>
    // Sin dato: guion; si no, signo + US$ + número absoluto.
    x == null ? '—' : '${x < 0 ? '−' : ''}US\$${nf(x.abs(), d)}';

// Porcentaje desde una fracción (0,123 → «+12,3%»).
String pct(double? x, [int d = 1, bool signo = true]) =>
    // Sin dato: guion; si no, agrega «+» a los positivos cuando se pide.
    x == null ? '—' : '${signo && x > 0 ? '+' : ''}${nf(x * 100, d)}%';

// Verde si sube, rojo si baja, texto normal si es cero o no hay dato.
Color colorDe(double? x) => x == null || x == 0
    // Neutro.
    ? AppColors.txt
    // Positivo o negativo.
    : (x > 0 ? AppColors.up : AppColors.down);

// Convierte «#C62828» o «C62828» en Color; si falla usa el azul de la app.
Color hexColor(String? h) {
  // Valor por defecto: azul de entrada (#6FB3FF).
  const def = Color(0xFF6FB3FF);
  // Sin texto: devuelve el defecto.
  if (h == null) return def;
  // Quita el «#» y lee el hexadecimal.
  final v = int.tryParse(h.replaceAll('#', ''), radix: 16);
  // Agrega opacidad total al color leído.
  return v == null ? def : Color(0xFF000000 | v);
}

// Lee una fecha «DD-MM-AAAA» (la que usan todos tus archivos).
DateTime? dmy(String? s) {
  // Busca el patrón dentro del texto.
  final m = RegExp(r'(\d{2})-(\d{2})-(\d{4})').firstMatch(s ?? '');
  // Arma la fecha (año, mes, día) o null si no calza.
  return m == null
      ? null
      : DateTime(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!));
}

// Tipos de etiqueta de color (misma escala que tus informes).
enum Tono { pos, neg, amb, inf }

// Colores de fondo, texto y borde para cada tono.
const _tonos = {
  // Verde: positivo / pasa.
  Tono.pos: [Color(0xFF123D22), Color(0xFF9FE6B0), Color(0xFF1A7A4A)],
  // Rojo: negativo / falla.
  Tono.neg: [Color(0xFF3D1414), Color(0xFFF5A3A3), Color(0xFF8B1A1A)],
  // Ámbar: atención.
  Tono.amb: [Color(0xFF3A2F10), Color(0xFFE8C877), Color(0xFFB8860B)],
  // Azul: información.
  Tono.inf: [Color(0xFF13284A), Color(0xFF9CC9FF), Color(0xFF2E4272)],
};

// Tono del veredicto en la escala única.
Tono tonoVeredicto(String? v) {
  // Compras: verde.
  if (v == 'COMPRAR' || v == 'ACUMULAR') return Tono.pos;
  // Mantener: azul.
  if (v == 'MANTENER') return Tono.inf;
  // Vigilar: ámbar.
  if (v == 'VIGILAR') return Tono.amb;
  // Evitar o vender: rojo.
  return Tono.neg;
}

/// Etiqueta redondeada pequeña (badge).
class Etiqueta extends StatelessWidget {
  // Texto de la etiqueta.
  final String texto;
  // Color según el tono.
  final Tono tono;
  // Constructor.
  const Etiqueta(this.texto, {super.key, this.tono = Tono.inf});
  // Dibuja la etiqueta.
  @override
  Widget build(BuildContext context) {
    // Colores del tono elegido.
    final c = _tonos[tono]!;
    // Caja con fondo, borde y esquinas redondeadas.
    return Container(
      // Relleno interior.
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      // Estilo de la caja.
      decoration: BoxDecoration(
          color: c[0],
          border: Border.all(color: c[2]),
          borderRadius: BorderRadius.circular(20)),
      // Texto en negrita.
      child: Text(texto,
          style: TextStyle(
              color: c[1], fontSize: 12.5, fontWeight: FontWeight.w700)),
    );
  }
}

/// Tarjeta de panel con borde (contenedor base de todas las secciones).
class Panel extends StatelessWidget {
  // Contenido de la tarjeta.
  final Widget child;
  // Constructor.
  const Panel({super.key, required this.child});
  // Dibuja la tarjeta.
  @override
  Widget build(BuildContext context) => Container(
        // Separación vertical entre tarjetas.
        margin: const EdgeInsets.symmetric(vertical: 6),
        // Relleno interior.
        padding: const EdgeInsets.all(14),
        // Fondo de panel, borde suave y esquinas amplias (estilo bróker).
        decoration: BoxDecoration(
            color: const Color(0xFF10151F),
            border: Border.all(color: const Color(0xFF1E2736)),
            borderRadius: BorderRadius.circular(16)),
        // Contenido.
        child: child,
      );
}

/// Aviso con barra de color a la izquierda.
class Aviso extends StatelessWidget {
  // Texto del aviso.
  final String texto;
  // Color de la barra (ámbar por defecto).
  final Color color;
  // Constructor.
  const Aviso(this.texto, {super.key, this.color = AppColors.warn});
  // Dibuja el aviso.
  @override
  Widget build(BuildContext context) => Container(
        // Separación.
        margin: const EdgeInsets.symmetric(vertical: 6),
        // Relleno interior.
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        // Fondo oscuro con barra de color.
        decoration: BoxDecoration(
            color: color.withOpacity(0.08),
            border: Border(left: BorderSide(color: color, width: 4)),
            borderRadius: BorderRadius.circular(6)),
        // Texto.
        child: Text(texto, style: const TextStyle(fontSize: 13.5)),
      );
}

/// Título de sección.
class Titulo extends StatelessWidget {
  // Texto del título.
  final String texto;
  // Constructor.
  const Titulo(this.texto, {super.key});
  // Dibuja el título con aire arriba.
  @override
  Widget build(BuildContext context) {
    // Si el título tiene un término que explicar, se agrega el ícono (i).
    final ay = ayudaDeTitulo(texto);
    final t = Text(texto, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.2));
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 6, left: 2),
      child: ay == null ? t : Row(children: [Flexible(child: t), const SizedBox(width: 4), BotonAyuda(texto, ay)]),
    );
  }
}

/// Texto secundario pequeño.
class Nota extends StatelessWidget {
  // Texto.
  final String texto;
  // Constructor.
  const Nota(this.texto, {super.key});
  // Dibuja el texto apagado.
  @override
  Widget build(BuildContext context) => Text(texto,
      style: const TextStyle(color: AppColors.mut, fontSize: 12.5));
}

/// Dato con etiqueta arriba (para grillas de cifras).
class Dato extends StatelessWidget {
  // Etiqueta (qué es).
  final String etiqueta;
  // Valor.
  final String valor;
  // Color opcional del valor.
  final Color? color;
  // Constructor.
  const Dato(this.etiqueta, this.valor, {super.key, this.color});
  // Dibuja etiqueta y valor; si el término tiene explicación, se toca para verla.
  @override
  Widget build(BuildContext context) {
    final ay = ayudaDeDato(etiqueta);
    final col = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(child: Text(etiqueta, style: const TextStyle(color: AppColors.mut, fontSize: 13))),
        if (ay != null) const Padding(padding: EdgeInsets.only(left: 3), child: Icon(Icons.info_outline, size: 14, color: Color(0xFF6FB3FF))),
      ]),
      Text(valor, style: TextStyle(color: color ?? AppColors.txt, fontSize: 15, fontWeight: FontWeight.w700)),
    ]);
    if (ay == null) return col;
    return InkWell(borderRadius: BorderRadius.circular(8), onTap: () => mostrarAyuda(context, etiqueta, ay), child: col);
  }
}

/// Grilla de 2 columnas (4 en pantallas anchas) para «Dato».
class Grilla extends StatelessWidget {
  // Celdas.
  final List<Widget> hijos;
  // Constructor.
  const Grilla(this.hijos, {super.key});
  // Dibuja la grilla según el ancho disponible.
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (c, k) {
        // Columnas: 4 si hay espacio, si no 2.
        final cols = k.maxWidth > 640 ? 4 : 2;
        // Filas con celdas de igual alto (se ve ordenado aunque los textos tengan largos distintos).
        final filas = <Widget>[];
        for (var i = 0; i < hijos.length; i += cols) {
          final fila = hijos.sublist(i, i + cols > hijos.length ? hijos.length : i + cols);
          filas.add(IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var j = 0; j < cols; j++) ...[
              if (j > 0) const SizedBox(width: 10),
              Expanded(child: j < fila.length ? fila[j] : const SizedBox.shrink()),
            ],
          ])));
        }
        return Column(children: filas);
      });
}

/// Texto largo plegable: muestra unas líneas y «Ver todo».
class TextoPlegable extends StatefulWidget {
  // Texto y líneas visibles al inicio.
  final String texto;
  final int lineas;
  // Constructor.
  const TextoPlegable(this.texto, {super.key, this.lineas = 4});
  @override
  State<TextoPlegable> createState() => _TextoPlegableState();
}

class _TextoPlegableState extends State<TextoPlegable> {
  // ¿Abierto?
  bool _abierto = false;
  @override
  Widget build(BuildContext context) {
    const estilo = TextStyle(fontSize: 13, height: 1.35);
    return LayoutBuilder(builder: (c, k) {
      // ¿Cabe sin plegar?
      final tp = TextPainter(text: TextSpan(text: widget.texto, style: estilo), maxLines: widget.lineas, textDirection: TextDirection.ltr)..layout(maxWidth: k.maxWidth);
      if (!tp.didExceedMaxLines) return Text(widget.texto, style: estilo);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.texto, style: estilo, maxLines: _abierto ? null : widget.lineas, overflow: _abierto ? null : TextOverflow.ellipsis),
        TextButton(style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 30)), onPressed: () => setState(() => _abierto = !_abierto),
            child: Text(_abierto ? 'Ver menos' : 'Ver todo')),
      ]);
    });
  }
}

/// Mini gráfico de línea (sparkline) con línea de referencia opcional.
class Spark extends StatelessWidget {
  // Serie de valores.
  final List<double> serie;
  // Color de la línea.
  final Color color;
  // Línea punteada de referencia (p. ej. tu costo).
  final double? ref;
  // Alto del gráfico.
  final double alto;
  // Constructor.
  const Spark(this.serie,
      {super.key, required this.color, this.ref, this.alto = 54});
  // Dibuja con un pintor propio.
  @override
  Widget build(BuildContext context) => SizedBox(
      height: alto,
      width: double.infinity,
      child: CustomPaint(painter: _SparkPainter(serie, color, ref)));
}

// Pintor de la sparkline.
class _SparkPainter extends CustomPainter {
  // Serie, color y referencia.
  final List<double> s;
  final Color c;
  final double? ref;
  // Constructor.
  _SparkPainter(this.s, this.c, this.ref);
  // Dibuja.
  @override
  void paint(Canvas canvas, Size size) {
    // Sin al menos 2 puntos no hay línea.
    if (s.length < 2) return;
    // Mínimo y máximo incluyendo la referencia.
    var mn = s.reduce((a, b) => a < b ? a : b), mx = s.reduce((a, b) => a > b ? a : b);
    // La referencia amplía el rango si queda fuera.
    if (ref != null) { if (ref! < mn) mn = ref!; if (ref! > mx) mx = ref!; }
    // Rango (evita dividir por cero).
    final r = (mx - mn) == 0 ? 1 : (mx - mn);
    // Convierte un valor en coordenada vertical.
    double y(double v) => size.height - 4 - (v - mn) / r * (size.height - 8);
    // Línea de referencia punteada.
    if (ref != null) {
      // Pincel gris fino.
      final p = Paint()..color = AppColors.mut..strokeWidth = 1;
      // Dibuja trazos de 4 px con 4 px de espacio.
      for (double x = 0; x < size.width; x += 8) {
        canvas.drawLine(Offset(x, y(ref!)), Offset(x + 4, y(ref!)), p);
      }
    }
    // Camino de la serie.
    final path = Path();
    // Recorre los puntos.
    for (var i = 0; i < s.length; i++) {
      // Posición horizontal proporcional.
      final x = i / (s.length - 1) * size.width;
      // Primer punto mueve; los demás trazan.
      if (i == 0) {
        path.moveTo(x, y(s[i]));
      } else {
        path.lineTo(x, y(s[i]));
      }
    }
    // Dibuja la línea.
    canvas.drawPath(path, Paint()..color = c..strokeWidth = 2..style = PaintingStyle.stroke);
  }
  // Repinta si cambian los datos.
  @override
  bool shouldRepaint(covariant _SparkPainter o) => o.s != s || o.ref != ref;
}

/// Gráfico de dona (pesos).
class Dona extends StatelessWidget {
  // Valores y colores de cada porción.
  final List<double> valores;
  final List<Color> colores;
  // Tamaño.
  final double tam;
  // Constructor.
  const Dona(this.valores, this.colores, {super.key, this.tam = 160});
  // Dibuja con un pintor propio.
  @override
  Widget build(BuildContext context) => SizedBox(
      width: tam, height: tam, child: CustomPaint(painter: _DonaPainter(valores, colores)));
}

// Pintor de la dona.
class _DonaPainter extends CustomPainter {
  // Valores y colores.
  final List<double> v;
  final List<Color> c;
  // Constructor.
  _DonaPainter(this.v, this.c);
  // Dibuja.
  @override
  void paint(Canvas canvas, Size size) {
    // Total (evita dividir por cero).
    final tot = v.fold<double>(0, (a, b) => a + b);
    if (tot <= 0) return;
    // Grosor del anillo.
    final grosor = size.width * 0.19;
    // Rectángulo del arco descontando medio grosor.
    final rect = Rect.fromLTWH(grosor / 2, grosor / 2, size.width - grosor, size.height - grosor);
    // Ángulo inicial: arriba.
    var a = -3.14159265 / 2;
    // Dibuja cada porción.
    for (var i = 0; i < v.length; i++) {
      // Barrido proporcional al peso.
      final b = v[i] / tot * 2 * 3.14159265;
      // Arco sin relleno con el grosor del anillo.
      canvas.drawArc(rect, a, b, false,
          Paint()..color = c[i]..style = PaintingStyle.stroke..strokeWidth = grosor);
      // Avanza el ángulo.
      a += b;
    }
  }
  // Repinta si cambian los datos.
  @override
  bool shouldRepaint(covariant _DonaPainter o) => o.v != v;
}
