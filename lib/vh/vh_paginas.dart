// Pestañas del módulo VH Capital: Inicio, Cartera, Aporte, Gatillos, Candidatas e Historial.
// Cálculos: exponente para la proyección y temporizador de la pausa de 48 h.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
// Material Design.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
// Enlaces a Instagram y LinkedIn.
import 'package:url_launcher/url_launcher.dart';
// Paleta común.
import '../theme.dart';
// Modelo y utilidades del módulo.
import 'vh_model.dart';
import 'vh_util.dart';
// Gráfico interactivo y análisis de cada activo.
import 'vh_grafico.dart';
import 'vh_mercado.dart';
// Piezas visuales (logos, colores, mapa, eventos, noticias).
import 'vh_visual.dart';
// Importar la cartera desde los archivos del bróker.
import 'vh_importar.dart';
import 'vh_ayuda.dart';
import 'vh_asistente.dart';

// Abre un enlace en el navegador del sistema.
Future<void> _abrir(String url) async {
  // Si falla, no hace nada (el texto del enlace sigue visible).
  try { await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication); } catch (_) {}
}

/// Marca VH Capital (solo arriba): logo, firma, Instagram y LinkedIn.
class MarcaVH extends StatelessWidget {
  // Constructor.
  const MarcaVH({super.key});
  // Dibuja la franja de marca.
  @override
  Widget build(BuildContext context) => Padding(
        // Margen inferior.
        padding: const EdgeInsets.only(bottom: 8),
        // Elementos que bajan de línea si no caben.
        child: Wrap(spacing: 12, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          // Firma (el logo va en la barra de arriba).
          const Text('Víctor Henríquez', style: TextStyle(color: AppColors.mut, fontSize: 13.5)),
          // Instagram.
          InkWell(onTap: () => _abrir('https://www.instagram.com/l_voltrex_l'),
              child: const Text('Instagram @l_voltrex_l', style: TextStyle(color: Color(0xFF6FB3FF), fontSize: 13.5))),
          // LinkedIn.
          InkWell(onTap: () => _abrir('https://www.linkedin.com/in/victorhenriquez94'),
              child: const Text('LinkedIn /in/victorhenriquez94', style: TextStyle(color: Color(0xFF6FB3FF), fontSize: 13.5))),
        ]),
      );
}

// Abre el análisis completo de un activo.
void abrirAnalisis(BuildContext context, VhModelo m, String sym) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => VhAnalisis(sym, m: m)));

// Símbolo de Yahoo de cada indicador de Inicio.

// Etiqueta de RSI con su zona (sobrecompra, preferida, neutral, sobreventa).
Widget etiquetaRsi(double? r) {
  // Sin dato: nada.
  if (r == null) return const SizedBox.shrink();
  // Zona y tono según tus umbrales.
  final t = r >= 70 ? ('sobrecompra', Tono.neg) : r < 30 ? ('sobreventa', Tono.inf) : r <= 50 ? ('zona preferida', Tono.pos) : ('neutral', Tono.amb);
  // Etiqueta.
  return Etiqueta('RSI ${nf(r, 1)} · ${t.$1}', tono: t.$2);
}

// Sello de fecha de los datos (arriba de cada pestaña).
String sello(VhModelo m) {
  // Fecha de precios del paquete.
  final f = m.pos.isNotEmpty ? (m.pos.first.s('fecha') ?? '') : '';
  // AAAA-MM-DD → DD-MM-AAAA.
  final fd = f.split('-').reversed.join('-');
  // ¿Eran intradía?
  final parcial = m.pos.any((p) => p.m['parcial'] == true);
  // Hora de precios en vivo.
  final hv = m.horaVivo;
  // Texto final: en vivo (hora de la consulta) o del paquete (fecha en que se generó).
  final cuando = hv != null
      ? 'en vivo ${hv.hour.toString().padLeft(2, '0')}:${hv.minute.toString().padLeft(2, '0')}:${hv.second.toString().padLeft(2, '0')}'
      : 'paquete del ${m.d?['generado'] ?? ''}';
  return 'Precios al $fd${parcial ? ' (mercado abierto)' : ' (cierre)'} · Yahoo Finance · $cuando · análisis y ranking: último paquete${m.sinConexion ? ' · sin conexión (copia guardada)' : ''}';
}

// Envoltura común de cada pestaña: desliza para recargar y ancho máximo cómodo.
Widget pagina(VhModelo m, List<Widget> hijos) => RefreshIndicator(
      // Deslizar hacia abajo recarga desde Supabase.
      onRefresh: m.cargar,
      // Centra el contenido con ancho máximo en pantallas grandes.
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          // Lista desplazable.
          child: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 90), children: [
            // Marca arriba.
            const MarcaVH(),
            // Sello de fecha.
            Nota(sello(m)),
            // Contenido de la pestaña.
            ...hijos,
          ]),
        ),
      ),
    );

// ═════════════════════════ INICIO ═════════════════════════
class VhInicio extends StatefulWidget {
  // Modelo compartido y acción para ir a otra pestaña.
  final VhModelo m;
  final void Function(int) ir;
  // Constructor.
  const VhInicio(this.m, this.ir, {super.key});
  @override
  State<VhInicio> createState() => _VhInicioState();
}

class _VhInicioState extends State<VhInicio> {
  // Temporizador para refrescar la cuenta regresiva de la pausa.
  Timer? _t;
  // Ticker elegido para la pausa.
  String _tkPausa = '';
  // Arranca el temporizador.
  @override
  void initState() { super.initState(); _t = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {})); }
  // Lo detiene al salir.
  @override
  void dispose() { _t?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    // Atajo al modelo.
    final m = widget.m;
    // Totales.
    final valor = m.valor;
    // Peso del motor de IA.
    final ia = valor == 0 ? 0.0 : m.pos.where((p) => (p.s('factor') ?? '').startsWith('IA')).fold<double>(0, (a, p) => a + p.valor) / valor;
    // Veredicto de cartera.
    final n = m.mapa('notas');
    // Operaciones posteriores al veredicto.
    final fn = dmy(n['fecha']?.toString());
    final hist = m.lista('historial');
    final despues = hist.where((o) => fn != null && (dmy(o['f']) ?? DateTime(2000)).isAfter(fn) && (o['t'] == 'COMPRA' || o['t'] == 'VENTA')).toList();
    // Disciplina de 30 días.
    final hoy = dmy(m.d?['hoy']) ?? DateTime.now();
    final ult30 = hist.where((o) => (o['t'] == 'COMPRA' || o['t'] == 'VENTA') && hoy.difference(dmy(o['f']) ?? DateTime(2000)).inDays <= 30).toList();
    final inc30 = ult30.where((o) => (o['inc'] ?? '').toString().isNotEmpty).length;
    // Pares a medias.
    final impares = m.pos.where((p) => p.acc % 2 != 0).map((p) => p.tk).toList();
    // Contexto macro y su antigüedad.
    final ctx = m.mapa('ctx');
    final dias = toD(ctx['dias']) ?? 0;
    // Pausa de 48 h guardada.
    final pausa = m.local('vh_panico') == null ? null : jsonDecode(m.local('vh_panico')!);
    final restante = pausa == null ? null : const Duration(hours: 48) - DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(pausa['t'] as int));

    return pagina(m, [
      // ── Buscar y analizar cualquier activo (el mercado vive en el Inicio) ──
      BuscadorActivos(m),
      const SizedBox(height: 10),
      // ── Atajos: lo más usado a un toque ──
      AtajosRapidos([
        (Icons.add_shopping_cart, 'Registrar compra', () => dialogoOperacion(context, m, true)),
        (Icons.upload_file, 'Importar', () => BotonImportar(m).abrir(context)),
        (Icons.savings_outlined, 'Aporte del mes', () => widget.ir(2)),
        (Icons.auto_awesome, 'Preguntar al Motor', () => abrirAsistente(context, m)),
        (Icons.manage_search, 'Ver ranking', () => widget.ir(4)),
        (Icons.warning_amber_outlined, 'Mis gatillos', () => widget.ir(3)),
        (Icons.newspaper_outlined, 'Noticias', () => widget.ir(6)),
        (Icons.help_outline, 'Guía de la app', () => mostrarGuia(context, forzar: true)),
      ]),
      const SizedBox(height: 10),
      // ── Cartera: valor, ganancia y gráfico valor vs invertido ──
      if (m.pos.isEmpty && !m.admin) BotonImportar(m, grande: true),
      if (m.pos.isNotEmpty) CabeceraCartera(m),
      if (m.pos.isEmpty) const Aviso('Aún no tienes posiciones. Importa el historial de tu bróker o regístralas en Cartera («Compra», con su fecha) y la app calculará todo sola.'),
      // ── Primeros pasos (se oculta solo al completarlos) ──
      PrimerosPasos(m, widget.ir),
      // ── Lista de seguimiento: de lo primero que se ve ──
      SeguimientoTarjetas(m),
      Grilla([
        InkWell(borderRadius: BorderRadius.circular(16), onTap: () => widget.ir(1), child: Panel(child: Dato('Posiciones', '${m.pos.length} de ${toD(m.d?['max_pos'])?.toInt() ?? 10}'))),
        if (m.admin) Panel(child: Dato('Efectivo [E] · confírmalo con la Billetera', m.din(m.efectivo))),
        if (m.pos.any((p) => (p.s('factor') ?? '').isNotEmpty)) Panel(child: Dato('Motor de IA (referencia 70%)', '${nf(ia * 100, 0)}%', color: ia > .7 ? AppColors.warn : null)),
        if (m.pos.isNotEmpty) Builder(builder: (_) {
          final x = [...m.pos]..sort((a, b) => (b.ch ?? 0).compareTo(a.ch ?? 0));
          return InkWell(borderRadius: BorderRadius.circular(16), onTap: () => abrirAnalisis(context, m, x.first.tk),
              child: Panel(child: Dato('Mejor hoy', '${x.first.tk} ${pct(x.first.ch, 2)}', color: colorDe(x.first.ch))));
        }),
      ]),
      // ── Tu cartera: mapa o tabla ──
      if (m.pos.isNotEmpty) VistaCartera(m, abrir: (tk) => abrirAnalisis(context, m, tk),
          comprar: (tk, px) => dialogoOperacion(context, m, true, tk0: tk, precio: px),
          vender: (tk, px) => dialogoOperacion(context, m, false, tk0: tk, precio: px),
          menu: (tk) => menuActivo(context, m, tk)),
      // ── Próximos eventos ──
      if (m.pos.isNotEmpty) const Titulo('Próximos eventos'),
      if (m.pos.isNotEmpty) EventosCartera(m.pos.map((p) => p.tk).toList()),
      // ── Veredicto (solo la cartera de Victor tiene análisis de cartera) ──
      if (n['ver'] != null) const Titulo('Veredicto de cartera'),
      if (n['ver'] != null) Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Etiqueta('${n['ver'] ?? '—'}', tono: tonoVeredicto(n['ver']?.toString())), const SizedBox(width: 8),
          Expanded(child: Nota('confianza ${n['conf'] ?? '—'} · del ${n['fecha'] ?? '—'}'))]),
        if (despues.isNotEmpty) Aviso('Este veredicto es anterior a ${despues.length} operaciones (la última, el ${m.d?['ult_op']}). La cartera cambió: pide un análisis de cartera nuevo antes de usar este plan.', color: AppColors.down),
        const SizedBox(height: 6),
        TextoPlegable('${n['rec'] ?? ''}'),
        ExpansionTile(tilePadding: EdgeInsets.zero, title: const Text('Datos del veredicto', style: TextStyle(fontSize: 13, color: Color(0xFF6FB3FF))),
            children: [Text('${n['motivo'] ?? ''}', style: const TextStyle(fontSize: 13, color: AppColors.mut))]),
      ])),
      // ── Avisos ──
      if ((toD(m.d?['pendientes']) ?? 0) > 0) Aviso('Tienes ${toD(m.d?['pendientes'])!.toInt()} operaciones registradas en la app pendientes de anotar en tu registro oficial. Escríbeme «anota las operaciones de la app» y las paso con tu OK.'),
      if (m.admin && impares.isNotEmpty) Aviso('Par a medias en ${impares.join(', ')}: el próximo aporte va primero a cerrarlo.'),
      if (dias > 7) Aviso('El contexto de Fed y geopolítica tiene ${dias.toInt()} días (vence a los 7): se renueva con el próximo ranking o análisis.'),
      if (ult30.isNotEmpty && m.admin) Aviso('Disciplina de los últimos 30 días: ${ult30.length} compras y ventas, $inc30 fuera del método (${nf(inc30 / ult30.length * 100, 0)}%). Detalle en Historial.'),
      // ── Mercado de hoy y mayores movimientos (toca cualquiera para analizarlo) ──
      MercadoHoyTarjetas(m),
      const Titulo('Top 10 de EE.UU.: mayores subidas y bajadas'),
      TopMovers(abrir: (sym) => abrirActivo(context, m, sym)),
      const Titulo('Contexto macro y geopolítico'),
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [const Expanded(child: Text('Fed, inflación y crédito', style: TextStyle(fontWeight: FontWeight.w800))), Etiqueta('al ${ctx['fecha']}', tono: dias > 7 ? Tono.amb : Tono.inf)]),
        const SizedBox(height: 6),
        Text('Fed y tasas. ${ctx['fed'] ?? ''}', style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 6),
        Text('Inflación. ${ctx['inflacion'] ?? ''}', style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 6),
        Text('Spreads de crédito. ${ctx['spread'] ?? ''}', style: const TextStyle(fontSize: 13)),
      ])),
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [const Expanded(child: Text('Geopolítica', style: TextStyle(fontWeight: FontWeight.w800))), Etiqueta('al ${ctx['fecha']}', tono: dias > 7 ? Tono.amb : Tono.inf)]),
        const SizedBox(height: 6),
        Text('${ctx['geopolitica'] ?? ''}', style: const TextStyle(fontSize: 13)),
        ExpansionTile(tilePadding: EdgeInsets.zero, title: const Text('Fuentes', style: TextStyle(fontSize: 13, color: Color(0xFF6FB3FF))),
            children: [Text('${ctx['fuentes_macro'] ?? ''}', style: const TextStyle(fontSize: 12.5, color: AppColors.mut))]),
      ])),
      // ── Pausa de 48 h ──
      const Titulo('¿Quieres vender por miedo?'),
      Panel(child: restante != null && !restante.isNegative
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Aviso('Pausa de 48 horas activa${(pausa['tk'] ?? '') != '' ? ' para ${pausa['tk']}' : ''}: faltan ${restante.inHours} h ${restante.inMinutes % 60} min. Revisa los gatillos de la posición, no el precio.', color: AppColors.down),
              Wrap(spacing: 8, children: [
                OutlinedButton(onPressed: () => m.guardarLocal('vh_panico', null), child: const Text('Terminar la pausa')),
                FilledButton(onPressed: () => widget.ir(3), child: const Text('Ver gatillos')),
              ]),
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Ante pánico se esperan 48 horas y se revisan los gatillos. Marca la pausa y la app cuenta el tiempo.', style: TextStyle(fontSize: 13)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: DropdownButtonFormField<String>(value: _tkPausa,
                    items: [const DropdownMenuItem(value: '', child: Text('Toda la cartera')), ...m.pos.map((p) => DropdownMenuItem(value: p.tk, child: Text(p.tk)))],
                    onChanged: (v) => setState(() => _tkPausa = v ?? ''))),
                const SizedBox(width: 8),
                FilledButton(onPressed: () => m.guardarLocal('vh_panico', jsonEncode({'t': DateTime.now().millisecondsSinceEpoch, 'tk': _tkPausa})), child: const Text('Iniciar 48 h')),
              ]),
            ])),
      const SizedBox(height: 10),
      Nota('Hechos con fuente y fecha; [E] = estimación. Para actualizar los datos, pide en el chat «actualiza la app» y luego desliza hacia abajo.'),
    ]);
  }
}

/// «Primeros pasos»: lista con avance para que un usuario nuevo sepa qué hacer y lo haga de un toque.
class PrimerosPasos extends StatelessWidget {
  final VhModelo m;
  final void Function(int) ir;
  const PrimerosPasos(this.m, this.ir, {super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int?>(
        valueListenable: cantidadSeguimiento,
        builder: (context, seg, _) {
          if (m.local('vh_pasos_ocultos') == '1') return const SizedBox.shrink();
          final tesis = m.lista('fichas').any((f) => f['estado'] == 'ABIERTA' && f['tesis'] != null);
          final pasos = <(String, String, bool, IconData, String, VoidCallback)>[
            ('Carga tu cartera', 'Importa el historial de tu bróker o registra una compra con su fecha.', m.pos.isNotEmpty, Icons.upload_file, 'Importar', () => BotonImportar(m).abrir(context)),
            ('Sigue un activo', 'Agrega a tu lista una acción que te interese vigilar.', (seg ?? 0) > 0, Icons.star_border, 'Agregar', () => agregarASeguimiento(context)),
            ('Define tu aporte mensual', 'Cuánto inviertes al mes: así la app proyecta tu interés compuesto.', m.local('vh_clp') != null || m.aporteClp != null, Icons.savings_outlined, 'Ir', () => ir(2)),
            ('Escribe la tesis de una posición', 'Por qué la compraste y qué 3 hechos te harían cambiar de opinión.', tesis, Icons.edit_note, 'Escribir', () => ir(3)),
            ('Pregúntale al Motor V.H.', 'Por ejemplo: «¿Cómo va mi cartera hoy?» o «Analiza MSFT».', m.local('vh_motor_usado') != null, Icons.auto_awesome, 'Preguntar', () => abrirAsistente(context, m)),
          ];
          final hechos = pasos.where((p) => p.$3).length;
          if (hechos == pasos.length) return const SizedBox.shrink();
          return Padding(padding: const EdgeInsets.only(top: 12), child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.flag_outlined, color: Color(0xFF3FB950)),
              const SizedBox(width: 8),
              const Expanded(child: Text('Primeros pasos', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
              Text('$hechos de ${pasos.length}', style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF3FB950))),
              IconButton(tooltip: 'Ocultar', visualDensity: VisualDensity.compact, icon: const Icon(Icons.close, size: 18), onPressed: () => m.guardarLocal('vh_pasos_ocultos', '1')),
            ]),
            const SizedBox(height: 6),
            TweenAnimationBuilder<double>(
              tween: Tween(end: hechos / pasos.length), duration: const Duration(milliseconds: 600), curve: Curves.easeOutCubic,
              builder: (c, v, _) => ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: v, minHeight: 8,
                  backgroundColor: AppColors.line, valueColor: const AlwaysStoppedAnimation(Color(0xFF3FB950)))),
            ),
            const SizedBox(height: 8),
            for (final p in pasos) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(children: [
              AnimatedSwitcher(duration: const Duration(milliseconds: 300),
                  child: Icon(p.$3 ? Icons.check_circle : Icons.radio_button_unchecked, key: ValueKey(p.$3), color: p.$3 ? AppColors.up : AppColors.mut, size: 22)),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.$1, style: TextStyle(fontWeight: FontWeight.w700, decoration: p.$3 ? TextDecoration.lineThrough : null, color: p.$3 ? AppColors.mut : AppColors.txt)),
                if (!p.$3) Text(p.$2, style: const TextStyle(fontSize: 13, color: AppColors.mut)),
              ])),
              if (!p.$3) FilledButton.tonalIcon(onPressed: p.$6, icon: Icon(p.$4, size: 16), label: Text(p.$5), style: FilledButton.styleFrom(visualDensity: VisualDensity.compact)),
            ])),
          ])));
        },
      );
}

// ═════════════════════════ CARTERA ═════════════════════════
class VhCartera extends StatelessWidget {
  // Modelo compartido.
  final VhModelo m;
  // Constructor.
  const VhCartera(this.m, {super.key});
  // Colores para las barras de sector.
  static const _pal = [Color(0xFF6FB3FF), Color(0xFFE3B341), Color(0xFF3FB950), Color(0xFFC724B1), Color(0xFF00BCD4), Color(0xFFF85149)];

  @override
  Widget build(BuildContext context) {
    // Valor total.
    final v = m.valor;
    // Peso por sector (informativo).
    final sec = <String, double>{};
    for (final p in m.pos) { sec[p.s('sec') ?? 'Sin sector'] = (sec[p.s('sec') ?? 'Sin sector'] ?? 0) + p.valor; }
    final secs = sec.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return pagina(m, [
      // Acciones rápidas: precios al instante, compra y venta.
      Padding(padding: const EdgeInsets.only(top: 10), child: Row(children: [
        Expanded(child: FilledButton.icon(style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)), onPressed: () => m.enVivo(forzarCandidatas: true), icon: const Icon(Icons.bolt, size: 18), label: const Text('Actualizar'))),
        const SizedBox(width: 6),
        Expanded(child: OutlinedButton.icon(style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)), onPressed: () => dialogoOperacion(context, m, true), icon: const Icon(Icons.add, size: 18), label: const Text('Compra'))),
        const SizedBox(width: 6),
        Expanded(child: OutlinedButton.icon(style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)), onPressed: m.pos.isEmpty ? null : () => dialogoOperacion(context, m, false), icon: const Icon(Icons.remove, size: 18), label: const Text('Venta'))),
      ])),
      if (m.pos.isEmpty && !m.admin) BotonImportar(m, grande: true)
      else Padding(padding: const EdgeInsets.only(top: 6), child: Align(alignment: Alignment.centerLeft, child: BotonImportar(m))),
      const Padding(padding: EdgeInsets.only(top: 6), child: Nota('Precios y técnico en vivo (Yahoo, cada minuto). Valor esperado, gatillos y veredicto: del último análisis. Toca una posición para ver su análisis completo.')),
      if (m.pos.isEmpty) const Aviso('Todavía no hay posiciones. Importa el historial de tu bróker o toca «Compra» con el ticker, las acciones y el precio que pagaste.'),
      if (m.pos.isNotEmpty) const Titulo('Mis acciones'),
      if (m.pos.isNotEmpty) Panel(child: TablaMisAcciones(m, abrir: (tk) => abrirAnalisis(context, m, tk),
          comprar: (tk, px) => dialogoOperacion(context, m, true, tk0: tk, precio: px),
          vender: (tk, px) => dialogoOperacion(context, m, false, tk0: tk, precio: px))),
      const Titulo('Posición por posición'),
      Nota('Costos y cantidades: ${m.d?['fuente_pos'] ?? ''}. Línea azul punteada = tu costo; toca o arrastra el gráfico para ver cada día.'),
      // Una tarjeta por posición.
      ...m.pos.map((p) {
        // Caída desde el máximo de 52 semanas.
        final h52 = p.n('h52'), dd = h52 == null ? null : p.px / h52 - 1;
        // Posición frente a las medias.
        String media(String k) { final x = p.n(k); return x == null ? '—' : '${p.px > x ? 'sobre' : 'bajo'} ${usd(x, 0)}'; }
        // Fechas del mini gráfico (las trae el modo en vivo).
        final fs = ((p.m['spark_f'] as List?) ?? []).map((x) => DateTime.tryParse('$x')).whereType<DateTime>().toList();
        return InkWell(onTap: () => abrirAnalisis(context, m, p.tk), onLongPress: () => menuActivo(context, m, p.tk), child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            LogoActivo(p.tk, tam: 38),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.tk, style: TextStyle(color: p.color, fontWeight: FontWeight.w800, fontSize: 17)),
              Text('${p.e} · ${p.s('sec') ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.mut, fontSize: 12.5)),
            ])),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(usd(p.px), style: const TextStyle(fontWeight: FontWeight.w800)),
              Text('${pct(p.ch, 2)} hoy', style: TextStyle(color: colorDe(p.ch), fontSize: 13)),
            ]),
          ]),
          if (p.m['pendiente'] == true) const Padding(padding: EdgeInsets.only(top: 4), child: Etiqueta('incluye operaciones pendientes de anotar', tono: Tono.amb)),
          const SizedBox(height: 6),
          GraficoPrecio(t: fs.length == p.spark.length ? fs : null, c: p.spark, ref: p.costo, alto: 150),
          const SizedBox(height: 8),
          Grilla([
            Dato('Acciones · costo', '${nf(p.acc, p.acc % 1 == 0 ? 0 : 4)} a ${usd(p.costo)}${m.admin && p.acc % 2 != 0 ? ' · par a medias' : ''}'),
            Dato('Valor · peso', '${m.din(p.valor)} · ${nf(m.valor == 0 ? 0 : p.valor / m.valor * 100, 1)}%'),
            Dato('Ganancia', '${m.din(p.pnl)} (${pct(p.pnlPct)})', color: colorDe(p.pnl)),
            Dato('Valor esperado DCF', '${usd(p.ve)} · ${p.s('ve_fecha') ?? 'sin DCF'}'),
            Dato('Descuento vs VE', pct(p.desc), color: colorDe(p.desc)),
            Dato('Venta 1 (×1,35) · 2 (×1,55)', '${usd(p.venta1, 0)} · ${usd(p.venta2, 0)}'),
            Dato('Media 50 · 200 días', '${media('sma50')} · ${media('sma200')}'),
            Dato('Desde máx. 52 sem.', '${pct(dd)} · mín. ${usd(p.n('l52'), 0)}', color: colorDe(dd)),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            etiquetaRsi(p.n('rsi')),
            Etiqueta('Vol. ${nf(p.n('vrel'), 2)}× prom. 50${p.m['vparcial'] == true ? ' (parcial)' : ''}'),
            Etiqueta('ATR ${usd(p.n('atr'))}'),
            if (p.s('obv') != null) Etiqueta('OBV: divergencia ${p.s('obv')}', tono: (p.s('obv') ?? '').contains('alcista') ? Tono.pos : Tono.amb),
            if ((p.s('factor') ?? '').isNotEmpty) Etiqueta(p.s('factor')!),
            const Etiqueta('Toca para ver el análisis completo'),
          ]),
        ])));
      }),
      const Titulo('Asignación'),
      Panel(child: Wrap(spacing: 18, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
        // Dona de pesos por posición.
        Dona(m.pos.map((p) => p.valor).toList(), m.pos.map((p) => p.color).toList(), tam: 120),
        // Leyenda.
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: m.pos.map((p) => Padding(padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 10, height: 10, decoration: BoxDecoration(color: p.color, shape: BoxShape.circle)), const SizedBox(width: 6), LogoActivo(p.tk, tam: 20), const SizedBox(width: 6), Text('${p.tk} ${nf(v == 0 ? 0 : p.valor / v * 100, 1)}%', style: const TextStyle(fontSize: 13))]))).toList()),
        // Barras por sector.
        SizedBox(width: 300, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Nota('Por sector (informativo, sin topes)'),
          for (var i = 0; i < secs.length; i++) ...[
            Row(children: [Expanded(child: Text(secs[i].key, style: const TextStyle(fontSize: 13))), Text('${nf(secs[i].value / v * 100, 1)}%', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))]),
            Padding(padding: const EdgeInsets.only(top: 3, bottom: 8), child: ClipRRect(borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: secs[i].value / v, minHeight: 8, backgroundColor: AppColors.head, color: _pal[i % _pal.length]))),
          ],
        ])),
      ])),
      const Nota('Los precios de venta no son alertas: antes de vender se recalcula el DCF del día y se exige RSI ≥ 70 o fase 3 de Weinstein, más la ficha ética.'),
    ]);
  }
}

// ═════════════════════════ APORTE ═════════════════════════
class VhAporte extends StatefulWidget {
  // Modelo compartido.
  final VhModelo m;
  // Constructor.
  const VhAporte(this.m, {super.key});
  @override
  State<VhAporte> createState() => _VhAporteState();
}

class _VhAporteState extends State<VhAporte> {
  // Campos de CLP, dólar y comisión de tu bróker al comprar dólares.
  late final TextEditingController _clp, _dol, _com;
  // ¿Sumar el efectivo?
  bool _ef = false;
  // Proyección: retorno anual y años.
  double _tasa = 10, _anos = 20;
  @override
  void initState() {
    super.initState();
    final m = widget.m;
    _clp = TextEditingController(text: m.local('vh_clp') ?? m.aporteClp?.toStringAsFixed(0) ?? '${toD(m.d?['aporte_clp'])?.toInt() ?? 400000}');
    _dol = TextEditingController(text: (toD(m.d?['dolar']) ?? 1000).toStringAsFixed(2));
    // La comisión de 0,49% es la del bróker de la cuenta del método; cada usuario pone la suya.
    _com = TextEditingController(text: m.local('vh_com') ?? (m.admin ? '0,49' : '0'));
    _tasa = double.tryParse(m.local('vh_tasa') ?? '') ?? 10;
    _anos = double.tryParse(m.local('vh_anos') ?? '') ?? 20;
  }
  @override
  void dispose() { _clp.dispose(); _dol.dispose(); _com.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final m = widget.m, adm = m.admin;
    final com = (double.tryParse(_com.text.replaceAll(',', '.')) ?? 0) / 100;
    final clp = double.tryParse(_clp.text.replaceAll('.', '').replaceAll(',', '.')) ?? 0;
    final dol = double.tryParse(_dol.text.replaceAll(',', '.')) ?? 1;
    // Dólares del aporte y monto invertible.
    final mes = dol <= 0 ? 0.0 : clp / dol / (1 + com);
    final inv = mes + (_ef ? m.efectivo : 0);
    final rk = {for (final r in m.lista('ranking')) r['tk']: r};
    final top = {for (final r in m.lista('top10')) r['tk']: r};
    final maxPos = toD(m.d?['max_pos'])?.toInt() ?? 10;
    // Candidatos: la cuenta del método sigue sus reglas (par a medias → refuerzos → nuevas); el resto, refuerzos y nuevas del ranking.
    final cand = <Map<String, dynamic>>[];
    final ya = <String>{};
    if (adm) { for (final p in m.pos.where((p) => p.acc % 2 != 0)) { cand.add({'tk': p.tk, 'e': p.e, 'px': p.px, 'tipo': 'Cerrar el par', 'n': 1, 'c': p.color}); ya.add(p.tk); } }
    for (final p in m.pos) { if (ya.add(p.tk)) cand.add({'tk': p.tk, 'e': p.e, 'px': p.px, 'tipo': 'Refuerzo', 'n': 2, 'c': p.color}); }
    for (final t in m.lista('top10')) {
      if (toD(t['px']) != null && ya.add(t['tk'])) {
        cand.add({'tk': t['tk'], 'e': t['e'], 'px': toD(t['px']), 'tipo': adm ? (m.pos.length >= maxPos ? 'Nueva (sin cupo)' : 'Nueva (solo si es joya oculta)') : 'Nueva (del ranking)', 'n': 2, 'c': hexColor(t['color'])});
      }
    }
    // Interés compuesto: parte de tu cartera de hoy y suma el aporte de cada mes.
    final meses = (_anos.round()) * 12;
    final r = math.pow(1 + _tasa / 100, 1 / 12) - 1;
    final hoy = DateTime.now();
    final inicial = m.valor + m.efectivo;
    final t = <DateTime>[], val = <double>[], apo = <double>[];
    var v = inicial, a = inicial;
    for (var i = 0; i <= meses; i++) {
      if (i > 0) { v = v * (1 + r) + mes; a += mes; }
      t.add(DateTime(hoy.year, hoy.month + i, 1)); val.add(v); apo.add(a);
    }
    final proy = HistoriaCartera(t, val, apo);
    double en(int anos) => val[math.min(anos * 12, val.length - 1)];

    Widget campo(TextEditingController c, String l, String clave, {String? ayuda}) => TextField(controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: l, helperText: ayuda),
        onChanged: (x) { if (clave.isNotEmpty) m.guardarLocal(clave, x); setState(() {}); });

    return pagina(m, [
      const Titulo('Aporte del mes'),
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Grilla([
          campo(_clp, 'Aporte en CLP', 'vh_clp'),
          campo(_dol, 'Dólar (USD/CLP)', ''),
          campo(_com, 'Comisión al comprar dólares (%)', 'vh_com', ayuda: 'La de tu bróker; 0 si no cobra'),
        ]),
        if (m.efectivo > 0) SwitchListTile(contentPadding: EdgeInsets.zero, value: _ef, onChanged: (x) => setState(() => _ef = x),
            title: Text('Sumar tu efectivo de ${usd(m.efectivo, 0)}', style: const TextStyle(fontSize: 13.5))),
        Grilla([
          Dato('Dólares del aporte', usd(mes)),
          Dato('Invertible este mes', usd(inv)),
          Dato('Comisión', usd(dol <= 0 ? null : clp / dol - mes)),
          if (adm) Dato('Cupo libre', '${maxPos - m.pos.length} de $maxPos'),
        ]),
      ])),
      // ── Interés compuesto (justo después de los datos del aporte) ──
      const Titulo('Interés compuesto: ¿cuánto podrías tener?'),
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const SizedBox(width: 118, child: Text('Retorno anual', style: TextStyle(fontSize: 13.5))),
          Expanded(child: Slider(value: _tasa, min: 0, max: 30, divisions: 30, label: '${_tasa.round()}%',
              onChanged: (x) => setState(() => _tasa = x), onChangeEnd: (x) => m.guardarLocal('vh_tasa', '${x.round()}'))),
          SizedBox(width: 48, child: Text('${_tasa.round()}%', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w800))),
        ]),
        Row(children: [
          const SizedBox(width: 118, child: Text('Años', style: TextStyle(fontSize: 13.5))),
          Expanded(child: Slider(value: _anos, min: 1, max: 40, divisions: 39, label: '${_anos.round()} años',
              onChanged: (x) => setState(() => _anos = x), onChangeEnd: (x) => m.guardarLocal('vh_anos', '${x.round()}'))),
          SizedBox(width: 48, child: Text('${_anos.round()}', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 4),
        Grilla([
          Dato('En ${_anos.round()} años', usd(val.last, 0), color: AppColors.up),
          Dato('Lo que aportas', usd(apo.last, 0)),
          Dato('Ganado por el interés', usd(val.last - apo.last, 0), color: AppColors.up),
          Dato('Interés / total', pct(val.last == 0 ? null : (val.last - apo.last) / val.last, 0, false)),
        ]),
        const SizedBox(height: 8),
        GraficoCartera(proy, fmt: (x) => usd(x, 0), alto: 240),
        const SizedBox(height: 4),
        Wrap(spacing: 14, runSpacing: 4, children: [
          for (final y in [5, 10, 20, 30].where((y) => y <= _anos.round())) Text('Año $y: ${usd(en(y), 0)}', style: const TextStyle(fontSize: 13)),
        ]),
        const SizedBox(height: 6),
        Nota('Parte de tu cartera de hoy (${usd(inicial, 0)}) y suma ${usd(mes, 0)} cada mes. Toca o arrastra el gráfico para ver cada mes. Sin impuestos ni inflación: es una estimación, no un pronóstico.'),
      ])),
      // ── Qué alcanza ──
      const Titulo('¿Qué te alcanza este mes?'),
      Nota(adm
          ? 'El monto no decide qué comprar, solo cuándo. Descuento: valor esperado del DCF del método frente al precio de hoy. Estado del filtro y veredicto: ranking del ${m.d?['corte_rk'] ?? ''}.'
          : 'Con tu monto del mes: cuántas acciones enteras alcanzan o, si tu bróker permite fracciones, cuánto de cada una. Descuento y veredicto: ranking V.H. Capital del ${m.d?['corte_rk'] ?? ''}.'),
      ...cand.map((x) {
        final px = x['px'] as double, costo = (x['n'] as int) * px;
        final tt = top[x['tk']] ?? {}, rr = rk[x['tk']] ?? {};
        String est; Color col;
        if (adm) {
          if (inv >= costo) { final k = (inv / (2 * px)).floor(); est = x['n'] == 1 ? 'Alcanza: 1 acción (cierra el par)' : 'Alcanza: $k par${k > 1 ? 'es' : ''} (${usd(k * 2 * px, 0)})'; col = AppColors.up; }
          else if (inv >= px) { final f = mes <= 0 ? 0 : ((costo - inv) / mes).ceil(); est = '1 acción este mes; el par se completa en $f mes${f == 1 ? '' : 'es'} más'; col = AppColors.warn; }
          else { final f = mes <= 0 ? 0 : (costo / mes).ceil(); est = 'Un par requiere $f meses de aporte'; col = AppColors.down; }
        } else {
          final enteras = px <= 0 ? 0 : (inv / px).floor();
          if (enteras >= 1) { est = 'Alcanza: $enteras acci${enteras == 1 ? 'ón entera' : 'ones enteras'} (${usd(enteras * px, 0)}) o ${nf(inv / px, 3)} con fracciones'; col = AppColors.up; }
          else { est = 'Alcanza ${nf(px <= 0 ? 0 : inv / px, 3)} de acción con fracciones (${usd(inv, 0)}); una entera cuesta ${usd(px, 0)}'; col = AppColors.warn; }
        }
        final q = rr['q'] as List?;
        final filtro = tt['filtro'] ?? (q != null ? 'Calza ${q[0]} · Negocio ${q[1]} · Precio ${q[2]} · Momento ${q[3]}' : 'sin ranking');
        final pos = m.pos.where((p) => p.tk == x['tk']);
        final veX = pos.isNotEmpty ? pos.first.ve : toD(tt['ve'] ?? rr['ve']);
        final desc = veX == null || veX == 0 ? null : 1 - px / veX;
        final ver = (tt['ver'] ?? rr['ver'])?.toString();
        return InkWell(onTap: () => abrirAnalisis(context, m, '${x['tk']}'), onLongPress: () => menuActivo(context, m, '${x['tk']}'), borderRadius: BorderRadius.circular(16), child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            LogoActivo('${x['tk']}', tam: 28),
            const SizedBox(width: 8),
            Expanded(child: Text.rich(TextSpan(children: [
              TextSpan(text: '${x['tk']}', style: TextStyle(color: x['c'] as Color, fontWeight: FontWeight.w800, fontSize: 16)),
              TextSpan(text: '  ${x['e']}', style: const TextStyle(color: AppColors.mut, fontSize: 13)),
            ]), maxLines: 1, overflow: TextOverflow.ellipsis)),
            Etiqueta('${x['tipo']}', tono: x['tipo'] == 'Cerrar el par' ? Tono.amb : '${x['tipo']}'.startsWith('Nueva') ? Tono.inf : Tono.pos),
          ]),
          const SizedBox(height: 6),
          Grilla([Dato(adm ? 'Precio · par' : 'Precio', adm ? '${usd(px)} · ${usd(2 * px, 0)}' : usd(px)), Dato('Descuento vs valor esperado', pct(desc), color: colorDe(desc))]),
          const SizedBox(height: 4),
          Row(children: [Expanded(child: Nota('$filtro')), if (ver != null) Etiqueta(ver, tono: tonoVeredicto(ver))]),
          const SizedBox(height: 4),
          Text(est, style: TextStyle(color: col, fontSize: 13.5, fontWeight: FontWeight.w600)),
        ])));
      }),
      Aviso(adm ? 'Antes de ejecutar cualquier compra: DCF del método con precio del día (más el escenario sin prima país) y ficha ética completa. Pídelo en el chat con el ticker.' : 'El ranking y los valores esperados son el análisis de V.H. Capital, no una recomendación personal: revisa cada acción antes de comprar.'),
    ]);
  }
}

// ═════════════════════════ GATILLOS ═════════════════════════
class VhGatillos extends StatelessWidget {
  // Modelo compartido.
  final VhModelo m;
  // Constructor.
  const VhGatillos(this.m, {super.key});

  // Tarjeta de una ficha del Diario.
  Widget _ficha(BuildContext ctx, Map<String, dynamic> f, bool abierta) {
    // Gatillos de la tesis.
    final gFull = ((f['g'] as List?) ?? []).map((e) => '$e'.replaceFirst(RegExp(r'^G\d\s*·\s*'), '')).toList();
    // El gatillo contable común es largo y se repite en todas: se muestra su título y el detalle va al desplegable.
    final g = gFull.map((t) => t.startsWith('Integridad contable') ? 'Integridad contable y de gestión (común a todas; detalle abajo).' : t).toList();
    final g4 = gFull.where((t) => t.startsWith('Integridad contable')).toList();
    // Cuántos marcaste en este dispositivo.
    final marcados = [for (var i = 0; i < g.length; i++) if (m.local('vh_g_${f['tk']}_$i') != null) i].length;
    // Color de marca.
    final pos = m.pos.where((p) => p.tk == f['tk']);
    final color = pos.isEmpty ? const Color(0xFF6FB3FF) : pos.first.color;
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text.rich(TextSpan(children: [
          TextSpan(text: '${f['tk']}', style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 17)),
          TextSpan(text: '  ${f['e']}', style: const TextStyle(color: AppColors.mut, fontSize: 12.5)),
        ]))),
        abierta ? Etiqueta(marcados > 0 ? '$marcados marcado${marcados > 1 ? 's' : ''}' : 'gatillos intactos', tono: marcados > 0 ? Tono.neg : Tono.pos) : const Etiqueta('propuesta'),
      ]),
      const SizedBox(height: 6),
      Text(f['tesis'] == null ? 'Todavía no escribes la tesis de esta acción.' : 'Tesis. ${f['tesis']}', style: TextStyle(fontSize: 13, color: f['tesis'] == null ? AppColors.mut : AppColors.txt)),
      if (f['propia'] == true) Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: () => dialogoTesis(ctx, m, f),
          icon: const Icon(Icons.edit, size: 16), label: Text(f['tesis'] == null ? 'Escribir tesis y gatillos' : 'Editar tesis y gatillos'))),
      if (abierta && marcados > 0) Aviso('Gatillo marcado: la posición queda en revisión (el par no se completa). Para vender: motivo anotado en el Diario y ficha ética de venta. Pide en el chat «revisa ${f['tk']}».', color: AppColors.down),
      for (var i = 0; i < g.length; i++)
        abierta
            ? CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, activeColor: AppColors.down,
                value: m.local('vh_g_${f['tk']}_$i') != null,
                onChanged: (v) => m.guardarLocal('vh_g_${f['tk']}_$i', v == true ? '${m.d?['hoy']}' : null),
                title: Text('G${i + 1}. ${g[i]}${m.local('vh_g_${f['tk']}_$i') != null ? '  (marcado ${m.local('vh_g_${f['tk']}_$i')})' : ''}', style: const TextStyle(fontSize: 13)))
            : Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text('G${i + 1}. ${g[i]}', style: const TextStyle(fontSize: 13))),
      ExpansionTile(tilePadding: EdgeInsets.zero, title: const Text('Qué NO la invalida · gatillo contable · última revisión · plan de salida', style: TextStyle(fontSize: 13, color: Color(0xFF6FB3FF))), children: [
        Text('No la invalida: ${f['no'] ?? '—'}', style: const TextStyle(fontSize: 12.5, color: AppColors.mut)),
        if (g4.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Gatillo contable en detalle: ${g4.first}', style: const TextStyle(fontSize: 12.5, color: AppColors.mut))),
        if (f['rev'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Última revisión: ${f['rev']}', style: const TextStyle(fontSize: 12.5, color: AppColors.mut))),
        if (f['plan'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Plan de salida: ${f['plan']}', style: const TextStyle(fontSize: 12.5, color: AppColors.mut))),
      ]),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    // Fichas abiertas y propuestas.
    final fichas = m.lista('fichas');
    final ab = fichas.where((f) => f['estado'] == 'ABIERTA').toList();
    final pr = fichas.where((f) => f['estado'] != 'ABIERTA').toList();
    return pagina(m, [
      const Titulo('Gatillos de tus posiciones'),
      const Nota('Cada posición se revisa contra sus gatillos (hechos del negocio), no contra el precio. Marca un gatillo solo cuando tengas el hecho con fuente; la marca queda en este dispositivo.'),
      if (ab.isEmpty) const Aviso('Sin posiciones abiertas: al registrar una compra aparece aquí para escribir su tesis y sus 3 gatillos.'),
      ...ab.map((f) => _ficha(context, f, true)),
      if (pr.isNotEmpty) const Titulo('Propuestas aún sin comprar'),
      ...pr.map((f) => _ficha(context, f, false)),
    ]);
  }
}

// ═════════════════════════ CANDIDATAS ═════════════════════════
class VhCandidatas extends StatefulWidget {
  // Modelo compartido.
  final VhModelo m;
  // Constructor.
  const VhCandidatas(this.m, {super.key});
  @override
  State<VhCandidatas> createState() => _VhCandidatasState();
}

class _VhCandidatasState extends State<VhCandidatas> {
  // Filtro de veredicto, búsqueda y cuántas filas mostrar.
  String _ver = 'TODAS', _q = '', _ord = 'n';
  int _lim = 40;
  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final rk = m.lista('ranking');
    // Filtra por veredicto y texto.
    final lista = rk.where((r) => (_ver == 'TODAS' || r['ver'] == _ver) && (_q.isEmpty || '${r['tk']} ${r['e']}'.toLowerCase().contains(_q))).toList();
    // Orden elegido: puesto, mayor descuento o más métricas aprobadas.
    if (_ord == 'desc') lista.sort((a, b) => (toD(b['desc']) ?? -9).compareTo(toD(a['desc']) ?? -9));
    if (_ord == 'ap') lista.sort((a, b) => (toD(b['ap']) ?? 0).compareTo(toD(a['ap']) ?? 0));
    return pagina(m, [
      const Titulo('Top 10 para comprar'),
      Nota('${m.d?['tit_top'] ?? ''}. Precio y RSI de hoy; filtro y valor esperado del ranking.'),
      LayoutBuilder(builder: (c, k) {
        // 1 columna en el celular, 2 en pantallas anchas: el gráfico no se estira.
        final cols = k.maxWidth >= 820 ? 2 : 1;
        final w = (k.maxWidth - (cols - 1) * 10) / cols;
        Widget dato(String t, String v, {Color? col}) => Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: const TextStyle(fontSize: 13, color: AppColors.mut)),
              Text(v, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: col)),
            ]));
        return Wrap(spacing: 10, children: [
          for (final t in m.lista('top10'))
            SizedBox(width: w, child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => abrirAnalisis(context, m, '${t['tk']}'),
              onLongPress: () => menuActivo(context, m, '${t['tk']}'),
              child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  LogoActivo('${t['tk']}', tam: 38),
                  const SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text.rich(TextSpan(children: [
                      TextSpan(text: '${t['tk']}', style: TextStyle(color: Colores.de('${t['tk']}'), fontWeight: FontWeight.w800, fontSize: 16)),
                      TextSpan(text: '   #${t['n']}', style: const TextStyle(color: AppColors.mut, fontSize: 13)),
                    ])),
                    Text('${t['e']} · ${t['sec'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.mut, fontSize: 13)),
                  ])),
                  Etiqueta('${t['ver']}', tono: tonoVeredicto('${t['ver']}')),
                ]),
                const SizedBox(height: 10),
                GraficoPrecio(c: ((t['spark'] as List?) ?? []).map((e) => toD(e) ?? 0).toList(), alto: 130),
                const SizedBox(height: 8),
                Row(children: [
                  dato('Precio', usd(toD(t['px']))),
                  dato('Valor esperado', usd(toD(t['ve']))),
                  dato('Descuento', pct(toD(t['desc'])), col: colorDe(toD(t['desc']))),
                  dato('RSI', nf(toD(t['rsi']), 1), col: (toD(t['rsi']) ?? 50) >= 70 ? AppColors.down : (toD(t['rsi']) ?? 50) <= 50 ? AppColors.up : null),
                ]),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  Etiqueta('Vol. ${nf(toD(t['vrel']), 2)}×'),
                  // «En cartera» según la cartera de quien mira (no la del ranking).
                  if (m.pos.any((p) => p.tk == '${t['tk']}')) const Etiqueta('en tu cartera', tono: Tono.pos) else const Etiqueta('no la tienes', tono: Tono.inf),
                  Etiqueta('técnico: ${t['tec']}', tono: '${t['tec']}'.contains('✓') ? Tono.pos : Tono.amb),
                ]),
                const SizedBox(height: 4),
                Nota('${t['filtro']}'),
              ])),
            )),
        ]);
      }),
      Titulo('Ranking completo (${rk.length} activos analizados)'),
      TextField(decoration: const InputDecoration(hintText: 'Buscar ticker o empresa', prefixIcon: Icon(Icons.search)),
          onChanged: (v) => setState(() { _q = v.trim().toLowerCase(); _lim = 40; })),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 6, children: ['TODAS', 'COMPRAR', 'ACUMULAR', 'MANTENER', 'VIGILAR', 'EVITAR', 'VENDER'].map((v) => ChoiceChip(
          label: Text('${v == 'TODAS' ? 'Todas' : v[0] + v.substring(1).toLowerCase()} (${v == 'TODAS' ? rk.length : rk.where((r) => r['ver'] == v).length})'),
          selected: _ver == v, onSelected: (_) => setState(() { _ver = v; _lim = 40; }))).toList()),
      const SizedBox(height: 6),
      Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        const Text('Ordenar por:', style: TextStyle(fontSize: 13, color: AppColors.mut)),
        for (final o in [('n', 'Puesto'), ('desc', 'Mayor descuento'), ('ap', 'Filtro aprobado')])
          ChoiceChip(visualDensity: VisualDensity.compact, showCheckmark: false, label: Text(o.$2, style: const TextStyle(fontSize: 13)),
              selected: _ord == o.$1, onSelected: (_) => setState(() => _ord = o.$1)),
      ]),
      Panel(child: Column(children: [
        if (lista.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Nota('Sin resultados')),
        ...lista.take(_lim).map((r) => InkWell(onTap: () => abrirAnalisis(context, m, '${r['tk']}'), child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 30, child: Nota('${r['n']}')),
              LogoActivo('${r['tk']}', tam: 30),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(TextSpan(children: [TextSpan(text: '${r['tk']}', style: const TextStyle(fontWeight: FontWeight.w800)), TextSpan(text: '  ${r['e']}', style: const TextStyle(color: AppColors.mut, fontSize: 12.5))])),
                Nota('${r['tipo']} · aprueba ${pct(toD(r['ap']), 0, false)} · ${usd(toD(r['px']))} → ${usd(toD(r['ve']), 0)}'),
              ])),
              SizedBox(width: 58, child: Text(pct(toD(r['desc']), 0), textAlign: TextAlign.right, style: TextStyle(color: colorDe(toD(r['desc'])), fontSize: 13))),
              const SizedBox(width: 8),
              if (r['ver'] != null) Etiqueta('${r['ver']}', tono: tonoVeredicto('${r['ver']}')),
            ])))),
        if (lista.length > _lim) TextButton(onPressed: () => setState(() => _lim += 40), child: Text('Ver ${math.min(40, lista.length - _lim)} más')),
      ])),
      Nota('Ranking del ${m.d?['corte_rk'] ?? ''} (precios de ese corte). Para rehacerlo con datos de hoy, pide «actualiza el ranking». Para analizar cualquier ticker en vivo, usa la pestaña Mercado.'),
    ]);
  }
}

// ═════════════════════════ HISTORIAL ═════════════════════════
class VhHistorial extends StatefulWidget {
  // Modelo compartido.
  final VhModelo m;
  // Constructor.
  const VhHistorial(this.m, {super.key});
  @override
  State<VhHistorial> createState() => _VhHistorialState();
}

class _VhHistorialState extends State<VhHistorial> {
  // Filtro activo.
  String _f = 'todas';
  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    // Operaciones sin los saldos iniciales.
    final h = m.lista('historial').where((o) => o['t'] != 'SALDO').toList();
    final cv = h.where((o) => o['t'] == 'COMPRA' || o['t'] == 'VENTA').toList();
    final inc = cv.where((o) => '${o['inc'] ?? ''}'.isNotEmpty).length;
    // Conteo por mes (orden cronológico).
    final porMes = <String, List<int>>{};
    for (final o in cv) { final k = '${o['mes']}'; porMes.putIfAbsent(k, () => [0, 0]); porMes[k]![0]++; if ('${o['inc'] ?? ''}'.isNotEmpty) porMes[k]![1]++; }
    final meses = porMes.keys.toList()..sort((a, b) => (a.substring(3) + a.substring(0, 2)).compareTo(b.substring(3) + b.substring(0, 2)));
    final mx = porMes.values.fold<int>(1, (a, b) => math.max(a, b[0]));
    // Filtra la lista.
    final lista = h.where((o) => _f == 'todas' || (_f == 'inc' ? '${o['inc'] ?? ''}'.isNotEmpty : o['t'] == _f)).toList();
    return pagina(m, [
      if (m.admin) const Titulo('Disciplina del método'),
      if (m.admin) Grilla([Panel(child: Dato('Compras y ventas', '${cv.length}')), Panel(child: Dato('Fuera del método', '$inc (${nf(cv.isEmpty ? 0 : inc / cv.length * 100, 0)}%)', color: AppColors.down))]),
      if (m.admin) Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Nota('Operaciones por mes (verde = dentro del método · rojo = fuera)'),
        const SizedBox(height: 6),
        ...meses.map((k) => Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(children: [
              SizedBox(width: 64, child: Text(k, style: const TextStyle(fontSize: 12.5))),
              Expanded(child: LayoutBuilder(builder: (c, cons) => Row(children: [
                    Container(width: cons.maxWidth * (porMes[k]![0] - porMes[k]![1]) / mx, height: 10, color: AppColors.up),
                    Container(width: cons.maxWidth * porMes[k]![1] / mx, height: 10, color: AppColors.down),
                  ]))),
              SizedBox(width: 50, child: Text('${porMes[k]![1]}/${porMes[k]![0]}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 12.5))),
            ]))),
      ])),
      const Titulo('Operaciones'),
      Wrap(spacing: 6, runSpacing: 6, children: const [['todas', 'Todas'], ['COMPRA', 'Compras'], ['VENTA', 'Ventas'], ['DIVIDENDO', 'Dividendos'], ['inc', 'Fuera del método']]
          .map((x) => ChoiceChip(label: Text(x[1]), selected: _f == x[0], onSelected: (_) => setState(() => _f = x[0]))).toList()),
      Panel(child: Column(children: lista.map((o) => ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Row(children: [
              Etiqueta('${o['t']}'.toLowerCase(), tono: o['t'] == 'COMPRA' ? Tono.pos : o['t'] == 'VENTA' ? Tono.neg : Tono.inf),
              const SizedBox(width: 8),
              Expanded(child: Text('${o['tk'] ?? '—'}  ${o['d'] ?? ''}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700))),
              Nota('${o['f']}'),
            ]),
            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${toD(o['n']) != null ? '${nf(toD(o['n']), 0)} × ${usd(toD(o['p']))} = ' : ''}${usd(toD(o['m']))}', style: TextStyle(color: colorDe(toD(o['m'])), fontSize: 13)),
              if ('${o['inc'] ?? ''}'.isNotEmpty) Text('Fuera del método: ${o['inc']}', style: const TextStyle(color: AppColors.down, fontSize: 12.5)),
            ]),
            children: [Text('${o['nota'] ?? ''}', style: const TextStyle(fontSize: 12.5, color: AppColors.mut))],
          )).toList())),
      Nota(m.admin ? 'Fuente: DCA Journal/operaciones.csv (comprobantes del bróker).' : 'Fuente: tus operaciones registradas en la app.'),
    ]);
  }
}


// ═════════════════════════ DIÁLOGOS (usuarios) ═════════════════════════

/// Registrar una compra o una venta (ticker, acciones y precio).
/// Menú de acciones rápidas de un activo (al mantenerlo presionado).
void menuActivo(BuildContext context, VhModelo m, String tk) {
  HapticFeedback.mediumImpact();
  final p = m.pos.where((x) => x.tk == tk).firstOrNull;
  Widget op(IconData i, String t, VoidCallback f, {Color? c}) => ListTile(
        leading: Icon(i, color: c ?? const Color(0xFF6FB3FF)), title: Text(t, style: const TextStyle(fontWeight: FontWeight.w600)),
        onTap: () { Navigator.pop(context); f(); });
  showModalBottomSheet(
    context: context, backgroundColor: AppColors.panel, showDragHandle: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (c) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
      ListTile(
        leading: LogoActivo(tk, tam: 38),
        title: Text(tk, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: Colores.de(tk))),
        subtitle: p == null ? null : Text('${usd(p.px)} · ${pct(p.ch, 2)} hoy · ${nf(p.acc, p.acc % 1 == 0 ? 0 : 4)} acciones', style: TextStyle(color: colorDe(p.ch))),
      ),
      const Divider(height: 1),
      op(Icons.query_stats, 'Ver análisis', () => abrirAnalisis(context, m, tk)),
      op(Icons.add_shopping_cart, 'Registrar compra', () => dialogoOperacion(context, m, true, tk0: tk, precio: p?.px), c: AppColors.up),
      if (p != null) op(Icons.sell_outlined, 'Registrar venta', () => dialogoOperacion(context, m, false, tk0: tk, precio: p.px), c: AppColors.down),
      op(Icons.auto_awesome, 'Preguntar al Motor V.H.', () => abrirAsistente(context, m, ticker: tk, texto: 'Analiza $tk con el método', enviar: true)),
      op(Icons.compare_arrows, 'Comparar con otra acción', () => abrirAsistente(context, m, ticker: tk, texto: 'Compara $tk con ')),
      if (p != null) op(Icons.edit_note, 'Tesis y gatillos', () { final f = m.lista('fichas').where((x) => x['tk'] == tk).firstOrNull; if (f != null) dialogoTesis(context, m, f); }),
      op(Icons.star_border, 'Seguir en mi lista', () => seguir(context, tk), c: AppColors.warn),
      const SizedBox(height: 8),
    ])),
  );
}

Future<void> dialogoOperacion(BuildContext context, VhModelo m, bool compra, {String? tk0, double? precio}) async {
  // Campos: ticker, fecha, precio y la cantidad (en acciones o en dólares).
  final tk = TextEditingController(text: tk0 ?? ''), cant = TextEditingController(), px = TextEditingController(text: precio == null ? '' : precio.toStringAsFixed(2));
  var fecha = DateTime.now();
  // Por monto (US$) es lo normal para todo público; la cuenta del método compra por acciones.
  var porMonto = !m.admin;
  var buscandoPx = false;
  String? err, nota;
  double? num(String x) => double.tryParse(x.trim().replaceAll(r'$', '').replaceAll(' ', '').replaceAll(',', '.'));
  String dmyF(DateTime d) => '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
  await showDialog(context: context, builder: (c) => StatefulBuilder(builder: (c, set) {
    // Precio de cierre del día elegido (Yahoo), para no tener que buscarlo.
    Future<void> precioDelDia() async {
      final t = tk.text.trim().toUpperCase();
      if (t.isEmpty) { set(() => err = 'Escribe primero el ticker'); return; }
      set(() { buscandoPx = true; err = null; });
      final s = await Mercado.serie(t, rango: '10y', intervalo: '1d');
      if (s == null || s.t.isEmpty) { set(() { buscandoPx = false; err = 'No encontré $t en Yahoo Finance'; }); return; }
      final k = s.t.lastIndexWhere((d) => !DateTime(d.year, d.month, d.day).isAfter(DateTime(fecha.year, fecha.month, fecha.day)));
      if (k < 0) { set(() { buscandoPx = false; err = 'No hay precio de $t para esa fecha'; }); return; }
      set(() { buscandoPx = false; px.text = s.c[k].toStringAsFixed(2); nota = 'Cierre del ${dmyF(s.t[k])}: puedes ajustarlo al precio exacto que pagaste.'; });
    }
    final p = num(px.text), q = num(cant.text);
    final acciones = p == null || q == null || p <= 0 ? null : porMonto ? q / p : q;
    return AlertDialog(
      title: Text(compra ? 'Registrar compra' : 'Registrar venta'),
      content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Ticker (en venta, se elige entre las posiciones).
        compra
            ? TextField(controller: tk, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Ticker (ej. MSFT)'), onChanged: (_) => set(() {}))
            : DropdownButtonFormField<String>(value: m.pos.any((p) => p.tk == tk.text) ? tk.text : null,
                items: m.pos.map((p) => DropdownMenuItem(value: p.tk, child: Text('${p.tk} (${nf(p.acc, p.acc % 1 == 0 ? 0 : 4)} acciones)'))).toList(),
                onChanged: (v) => set(() => tk.text = v ?? ''), decoration: const InputDecoration(labelText: 'Acción')),
        const SizedBox(height: 10),
        // Fecha: importa para medir la rentabilidad en el tiempo.
        InkWell(
          onTap: () async {
            final d = await showDatePicker(context: c, initialDate: fecha, firstDate: DateTime(2000), lastDate: DateTime.now(), helpText: 'Fecha de la operación');
            if (d != null) set(() => fecha = d);
          },
          child: InputDecorator(decoration: const InputDecoration(labelText: 'Fecha de la operación', suffixIcon: Icon(Icons.calendar_today, size: 18)),
              child: Text(dmyF(fecha))),
        ),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: TextField(controller: px, keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Precio por acción (US\$)'), onChanged: (_) => set(() => nota = null))),
          const SizedBox(width: 6),
          buscandoPx
              ? const Padding(padding: EdgeInsets.all(10), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
              : TextButton(onPressed: precioDelDia, child: const Text('Precio de\nese día', textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5))),
        ]),
        if (nota != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(nota!, style: const TextStyle(fontSize: 12.5, color: AppColors.mut))),
        const SizedBox(height: 12),
        // ¿Cuánto? En dólares o en acciones (acepta fracciones).
        SegmentedButton<bool>(
          segments: const [ButtonSegment(value: true, label: Text('Monto US\$')), ButtonSegment(value: false, label: Text('Acciones'))],
          selected: {porMonto}, showSelectedIcon: false,
          onSelectionChanged: (v) => set(() { porMonto = v.first; cant.clear(); }),
        ),
        TextField(controller: cant, keyboardType: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => set(() {}),
            decoration: InputDecoration(labelText: porMonto ? (compra ? 'Monto invertido (US\$)' : 'Monto vendido (US\$)') : 'Cantidad de acciones (acepta decimales)')),
        if (acciones != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(
            porMonto ? '= ${nf(acciones, 4)} acciones a ${usd(p)}' : '= ${usd(acciones * p!, 2)}',
            style: const TextStyle(fontSize: 13, color: Color(0xFF6FB3FF), fontWeight: FontWeight.w700))),
        if (m.admin) const Padding(padding: EdgeInsets.only(top: 10), child: Text('Se aplica al instante en la app y queda «pendiente de anotar». La próxima vez que hablemos la paso a tu registro oficial (operaciones.csv) con tu OK.',
            style: TextStyle(fontSize: 13, color: AppColors.mut))),
        if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: const TextStyle(color: AppColors.down))),
      ]))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
        FilledButton(onPressed: () async {
          final t = tk.text.trim().toUpperCase();
          if (t.isEmpty || p == null || p <= 0 || acciones == null || acciones <= 0) { set(() => err = 'Completa ticker, precio y ${porMonto ? 'monto' : 'acciones'}'); return; }
          final a = double.parse(acciones.toStringAsFixed(6));
          final r = compra ? (await m.registrarCompra(t, a, p, fecha: fecha).then((_) => null)) : await m.registrarVenta(t, a, p, fecha: fecha);
          if (r != null) { set(() => err = r); return; }
          if (c.mounted) Navigator.pop(c);
        }, child: const Text('Guardar')),
      ],
    );
  }));
}

/// Escribir o editar la tesis, los 3 gatillos y qué no la invalida.
Future<void> dialogoTesis(BuildContext context, VhModelo m, Map<String, dynamic> f) async {
  // Gatillos actuales (máximo 3 campos).
  final g = ((f['g'] as List?) ?? []).map((e) => '$e').toList();
  final tesis = TextEditingController(text: f['tesis'] ?? '');
  final gs = List.generate(3, (i) => TextEditingController(text: i < g.length ? g[i] : ''));
  final no = TextEditingController(text: f['no'] ?? '');
  await showDialog(context: context, builder: (c) => AlertDialog(
    title: Text('Tesis de ${f['tk']}'),
    content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: tesis, maxLines: 3, decoration: const InputDecoration(labelText: '¿Por qué la tienes? (tesis)')),
      for (var i = 0; i < 3; i++)
        TextField(controller: gs[i], maxLines: 2, decoration: InputDecoration(labelText: 'Gatillo ${i + 1}: un hecho medible que te haría vender')),
      TextField(controller: no, maxLines: 2, decoration: const InputDecoration(labelText: 'Qué NO la invalida (ej. caídas de precio sin cambio en el negocio)')),
    ])),
    actions: [
      TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
      FilledButton(onPressed: () async {
        await m.guardarTesis('${f['tk']}', tesis.text.trim(), gs.map((x) => x.text.trim()).toList(), no.text.trim());
        if (c.mounted) Navigator.pop(c);
      }, child: const Text('Guardar')),
    ],
  ));
}
