// Ayuda en contexto: cada título o dato con un término técnico muestra un ícono (i) que lo explica en simple.
// También: guía de bienvenida (primera vez) y atajos rápidos del Inicio.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme.dart';

/// Explicaciones simples por título de sección (se busca por el comienzo del título).
const ayudaTitulos = <String, String>{
  'Aporte del mes': 'Cuánto dinero pones este mes. La app lo pasa a dólares, descuenta la comisión de tu bróker y te dice cuánto queda para invertir.',
  'Asignación': 'Cómo se reparte tu dinero entre acciones y sectores. Sirve para ver si dependes demasiado de una sola empresa o industria.',
  'Contexto macro': 'Lo que pasa en la economía y el mundo (tasas de interés, inflación, conflictos) y que puede mover a todo el mercado.',
  'Disciplina del método': 'Cuántas de tus compras y ventas siguieron las reglas del método V.H. Capital y cuántas no.',
  'Dividendos': 'Pagos en efectivo que algunas empresas reparten a sus accionistas, normalmente cada 3 meses. En Chile se descuenta un impuesto de EE.UU. (15% habitual).',
  'Estadísticas clave': 'Los números básicos de la empresa: cuánto vale en bolsa, cuánto gana, qué tan cara está frente a sus ganancias (P/E) y cuánto crece.',
  'Gatillos': 'Las 3 señales concretas que te harían cambiar de opinión sobre una acción. Se revisan contra hechos del negocio, no contra el precio del día.',
  'Indicadores': 'Señales del gráfico: si el precio viene subiendo o bajando, si está «caro» o «barato» en el corto plazo (RSI) y cuánto se mueve en un día normal (ATR).',
  'Interés compuesto': 'Tus ganancias también generan ganancias. Con el tiempo, el interés puede llegar a pesar más que lo que tú aportas. Mueve los controles para probar.',
  'Mercado hoy': 'Cómo van los grandes índices, el dólar, las tasas, el oro, el petróleo y las criptomonedas. Toca cualquiera para ver su gráfico.',
  'Mis acciones': 'Tu tabla de posiciones. Toca un encabezado para ordenar y toca una fila para ver su gráfico y sus botones de compra y venta.',
  'Noticias': 'Las últimas noticias de tus acciones, de tu lista de seguimiento y del mercado en general. Toca una para leerla.',
  'Precio objetivo V.H.': 'Lo que, según el análisis del método (DCF), debería valer la acción. Si el precio de hoy está muy por debajo, hay «descuento».',
  'Propuestas': 'Acciones que pasaron el análisis pero que todavía no compras.',
  'Próximos eventos': 'Fechas que pueden mover tus acciones: resultados trimestrales y pagos de dividendos.',
  'Ranking': 'Las acciones analizadas con el método V.H. Capital, ordenadas de mejor a peor oportunidad según calidad, precio y momento.',
  'Recomendación de analistas': 'Qué opinan los analistas profesionales que siguen la empresa: cuántos dicen comprar, mantener o vender.',
  'Rendimiento': 'Cuánto subió o bajó el precio en cada período. Verde: sube; rojo: baja.',
  'Top 10 de EE.UU.': 'Las acciones que más subieron y más bajaron hoy, en la semana o en el mes. Toca una para analizarla.',
  'Top 10 para comprar': 'Las 10 mejores oportunidades del ranking ahora mismo, con su gráfico, descuento y señal técnica.',
  'Tu lista de seguimiento': 'Acciones que quieres vigilar sin tenerlas. Para agregar una, ábrela y toca la estrella; mantén presionada una tarjeta para quitarla.',
  'Tu posición': 'Lo que tienes de esta acción: cuántas, a qué costo promedio y cuánto ganas o pierdes.',
  'Veredicto de cartera': 'La conclusión del último análisis completo de tu cartera: qué hacer y con cuánta confianza.',
  '¿Quieres vender por miedo?': 'Regla del método: ante pánico, se esperan 48 horas antes de vender. La mayoría de las caídas fuertes no cambian el negocio de la empresa.',
  '¿Qué te alcanza este mes?': 'Con el monto de este mes, cuántas acciones de cada opción puedes comprar (enteras o en fracciones, si tu bróker lo permite).',
};

/// Explicaciones simples por nombre de dato.
const ayudaDatos = <String, String>{
  'Rentabilidad sobre el costo': 'Dividendos de un año divididos por lo que tú pagaste por la acción (no por su precio de hoy).',
  'Rentabilidad': 'Dividendos de los últimos 12 meses divididos por el precio de hoy.',
  'Descuento': 'Diferencia entre el valor esperado del método y el precio de hoy. +30% significa que el precio está 30% bajo lo que debería valer según el análisis.',
  'Valor esperado': 'Lo que debería valer la acción según el DCF del método V.H. Capital: un promedio de un escenario pesimista, uno base y uno optimista.',
  'RSI': 'Mide si el precio subió o bajó muy rápido en las últimas semanas. Sobre 70: se «calentó» (cuidado al comprar). Bajo 30: cayó mucho. El método prefiere comprar bajo 50.',
  'Media 50': 'Promedio del precio de los últimos 50 o 200 días. Si el precio está sobre la media de 200, la tendencia de largo plazo es al alza.',
  'Media 200': 'Promedio del precio de los últimos 200 días. Si el precio está sobre ella, la tendencia de largo plazo es al alza.',
  'P/E': 'Precio ÷ ganancia por acción. Cuántos años de ganancias pagas al comprar. Más bajo suele ser más barato (comparado con empresas parecidas).',
  'BPA': 'Beneficio por acción: la ganancia de la empresa dividida por su número de acciones.',
  'Beta': 'Cuánto se mueve la acción frente al mercado. 1 = igual que el mercado; 2 = el doble (más riesgo); 0,5 = la mitad.',
  'ROE': 'Rentabilidad sobre el patrimonio: cuánto gana la empresa por cada dólar de sus dueños. Más alto, mejor.',
  'Margen neto': 'De cada dólar que vende la empresa, cuánto le queda como ganancia final.',
  'Capitalización': 'Cuánto vale toda la empresa en la bolsa (precio × número de acciones).',
  'Rentab. dividendo': 'Dividendos de un año divididos por el precio de la acción.',
  'Cupo libre': 'El método permite máximo 10 posiciones; esto es cuántas te quedan.',
  'Invertible': 'Lo que queda para comprar acciones después de pasar tu aporte a dólares y descontar la comisión.',
  'Comisión': 'Lo que cobra tu bróker al comprar dólares. Cámbiala si el tuyo cobra distinto (0 si no cobra).',
  'Ganancia': 'Cuánto subió o bajó tu inversión frente a lo que pagaste.',
  'Costo promedio': 'El precio promedio que pagaste por cada acción, considerando todas tus compras.',
  'Motor de IA': 'Qué parte de tu cartera depende del auge de la inteligencia artificial. El método usa 70% como referencia de concentración.',
  'Interés / total': 'Qué parte de tu dinero final viene del interés compuesto y no de tus aportes.',
  'Venta 1': 'Precios de referencia para vender: la mitad al llegar a 1,35 veces el valor esperado y el resto a 1,55 veces. No son alertas.',
  'Próxima fecha ex': 'Fecha estimada en que hay que tener la acción para recibir el próximo dividendo.',
  'Volumen hoy': 'Cuántas acciones se negocian hoy frente a un día normal. 2× = el doble de lo habitual: hay noticias o mucho interés.',
  'Rango 52 semanas': 'El precio más bajo y el más alto del último año. La barra muestra dónde está hoy entre ambos.',
  'ATR': 'Cuánto se mueve el precio en un día normal. Sirve para no asustarse con movimientos que son habituales.',
  'Desde máx.': 'Cuánto está el precio bajo su máximo del último año.',
};

String? _buscar(Map<String, String> m, String t) {
  for (final e in m.entries) { if (t.startsWith(e.key) || t.contains(e.key)) return e.value; }
  return null;
}

String? ayudaDeTitulo(String t) => _buscar(ayudaTitulos, t);
String? ayudaDeDato(String t) => _buscar(ayudaDatos, t);

/// Hoja inferior con la explicación.
void mostrarAyuda(BuildContext context, String titulo, String texto) {
  HapticFeedback.selectionClick();
  showModalBottomSheet(
    context: context,
    backgroundColor: AppColors.panel,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (c) => SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(22, 0, 22, 22), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Icon(Icons.lightbulb_outline, color: Color(0xFFE3B341)),
        const SizedBox(width: 8),
        Expanded(child: Text(titulo, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
      ]),
      const SizedBox(height: 10),
      Text(texto, style: const TextStyle(fontSize: 15, height: 1.45)),
      const SizedBox(height: 14),
      Align(alignment: Alignment.centerRight, child: FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Entendido'))),
    ]))),
  );
}

/// Ícono (i) pequeño que abre la explicación.
class BotonAyuda extends StatelessWidget {
  final String titulo, texto;
  final double tam;
  const BotonAyuda(this.titulo, this.texto, {super.key, this.tam = 17});
  @override
  Widget build(BuildContext context) => InkResponse(
        onTap: () => mostrarAyuda(context, titulo, texto),
        radius: 18,
        child: Padding(padding: const EdgeInsets.all(3), child: Icon(Icons.info_outline, size: tam, color: const Color(0xFF6FB3FF))),
      );
}

// ═════════════════════════ GUÍA DE BIENVENIDA ═════════════════════════
const _pasos = [
  (Icons.home_outlined, 'Inicio', 'Busca y analiza cualquier acción arriba. Debajo ves cuánto vale tu cartera, cuánto ganas por período (1 día, 1 semana, 1 mes, en el año…), tu lista de seguimiento y cómo está el mercado hoy.'),
  (Icons.upload_file, 'Carga tu cartera', 'Toca «Importar» y sube el historial que te entrega tu bróker, o registra cada compra con su fecha y monto. La app calcula sola tus ganancias y tu rentabilidad.'),
  (Icons.savings_outlined, 'Aporte e interés compuesto', 'Escribe cuánto inviertes al mes y mira cuánto podrías tener en el futuro. También te dice qué te alcanza a comprar este mes.'),
  (Icons.manage_search, 'Ranking y gatillos', 'El ranking ordena las mejores oportunidades según el método V.H. Capital. Los gatillos te recuerdan qué hechos te harían cambiar de opinión sobre cada acción.'),
  (Icons.auto_awesome, 'Motor V.H.', 'Tu asistente: pregúntale «¿Cómo va mi cartera?», «Analiza MSFT» o «¿Qué es el RSI?». Calcula con datos del día y aprende de los resultados reales.'),
  (Icons.info_outline, 'Ayuda en cada pantalla', 'Toca el ícono (i) junto a cualquier término para ver qué significa, en simple. Y casi todo se puede tocar: tarjetas, filas y gráficos.'),
];

/// Muestra la guía la primera vez (o cuando se pide desde el perfil).
Future<void> mostrarGuia(BuildContext context, {bool forzar = false}) async {
  final sp = await SharedPreferences.getInstance();
  if (!forzar && sp.getString('vh_guia') == '1') return;
  if (!context.mounted) return;
  await showDialog(context: context, barrierDismissible: false, builder: (c) => const _Guia());
  await sp.setString('vh_guia', '1');
}

class _Guia extends StatefulWidget {
  const _Guia();
  @override
  State<_Guia> createState() => _GuiaState();
}

class _GuiaState extends State<_Guia> {
  final _pc = PageController();
  int _i = 0;
  @override
  void dispose() { _pc.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final ultimo = _i == _pasos.length - 1;
    return Dialog(
      backgroundColor: AppColors.panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460, maxHeight: 470), child: Padding(padding: const EdgeInsets.fromLTRB(22, 18, 22, 16), child: Column(children: [
        Row(children: [
          Text('${_i + 1} de ${_pasos.length}', style: const TextStyle(color: AppColors.mut, fontSize: 13)),
          const Spacer(),
          if (!ultimo) TextButton(onPressed: () => Navigator.pop(context), child: const Text('Saltar')),
        ]),
        Expanded(child: PageView.builder(
          controller: _pc,
          itemCount: _pasos.length,
          onPageChanged: (k) { HapticFeedback.selectionClick(); setState(() => _i = k); },
          itemBuilder: (c, k) {
            final p = _pasos[k];
            return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Container(
                width: 84, height: 84,
                decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFF2F81F7), Color(0xFF3FB950)])),
                child: Icon(p.$1, size: 42, color: Colors.white),
              ),
              const SizedBox(height: 18),
              Text(p.$2, textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Text(p.$3, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.45, color: AppColors.mut)),
            ]);
          },
        )),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var k = 0; k < _pasos.length; k++)
            AnimatedContainer(duration: const Duration(milliseconds: 200), margin: const EdgeInsets.symmetric(horizontal: 3),
                width: k == _i ? 22 : 8, height: 8,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), color: k == _i ? const Color(0xFF3FB950) : AppColors.line)),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          if (_i > 0) OutlinedButton(onPressed: () => _pc.previousPage(duration: const Duration(milliseconds: 260), curve: Curves.easeOut), child: const Text('Atrás')),
          const Spacer(),
          FilledButton(
            onPressed: () => ultimo ? Navigator.pop(context) : _pc.nextPage(duration: const Duration(milliseconds: 260), curve: Curves.easeOut),
            child: Text(ultimo ? '¡Empezar!' : 'Siguiente'),
          ),
        ]),
      ]))),
    );
  }
}

// ═════════════════════════ ATAJOS RÁPIDOS ═════════════════════════
/// Fila de atajos con ícono (se desliza en el celular).
class AtajosRapidos extends StatelessWidget {
  final List<(IconData, String, VoidCallback)> atajos;
  const AtajosRapidos(this.atajos, {super.key});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 88,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: atajos.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (c, k) {
            final a = atajos[k];
            return InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () { HapticFeedback.selectionClick(); a.$3(); },
              child: Container(
                width: 104,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                decoration: BoxDecoration(color: const Color(0xFF10151F), border: Border.all(color: const Color(0xFF1E2736)), borderRadius: BorderRadius.circular(16)),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF2F81F7).withOpacity(0.16)),
                    child: Icon(a.$1, size: 21, color: const Color(0xFF6FB3FF)),
                  ),
                  const SizedBox(height: 6),
                  Text(a.$2, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.15)),
                ]),
              ),
            );
          },
        ),
      );
}
