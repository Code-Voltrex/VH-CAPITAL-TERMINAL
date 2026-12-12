// Widgets de Material Design.
import 'package:flutter/material.dart';
// Colores del tema.
import '../theme.dart';
// Modelo del elemento de historial (para el callback onTap).
import '../models/search_item.dart';
// Servicio de Supabase (usuario/logout).
import '../services/supabase_service.dart';
// Widget que muestra el historial de búsqueda con iconos y "×".
import '../widgets/search_history_list.dart';
// Pantalla de análisis (acción o cripto).
import 'stock_screen.dart';
// Pantalla de cripto (wrapper que delega en la de análisis).
import 'crypto_screen.dart';
// Pantalla de perfil.
import 'profile_screen.dart';
// Pantalla de watchlist (lista de candidatas).
import 'watchlist_screen.dart';
// Pantalla de cartera (posiciones + journal DCA).
import 'portfolio_screen.dart';
// Pantalla macro y geopolítica.
import 'macro_screen.dart';
// Pantalla Top del día (mayores subidas/caídas).
import 'movers_screen.dart';
// Pantalla Comparador (hasta 4 acciones lado a lado).
import 'compare_screen.dart';
// Servicio de IA (consentimiento y registro de uso, Fase 0).
import '../services/ai_service.dart';
// Pantalla de consentimiento de IA.
import 'consent_screen.dart';
// Pantalla del Asistente IA (Fase 1 · RAG).
import 'assistant_screen.dart';
// Servicio de recomendación colectiva (Fase 3).
import '../services/reco_service.dart';

/// Pantalla principal: buscador de acción/cripto + historial reciente.
class HomeScreen extends StatefulWidget {
  // Constructor constante.
  const HomeScreen({super.key});
  // Crea el estado.
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

// Estado de la pantalla principal.
class _HomeScreenState extends State<HomeScreen> {
  // Controlador del campo de búsqueda.
  final _ctrl = TextEditingController();
  // ¿El usuario eligió buscar cripto (true) o acción (false)?
  bool _crypto = false;

  // Se ejecuta una vez al crear la pantalla.
  @override
  void initState() {
    // Llama al initState del padre.
    super.initState();
    // Tras pintar el primer frame, revisa el consentimiento de IA.
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkConsent());
  }

  // Muestra la pantalla de consentimiento si el usuario aún no decidió.
  Future<void> _checkConsent() async {
    // Lee el registro de consentimiento (null = nunca decidió).
    final consent = await AiService.getConsent();
    // Si ya decidió, o el widget se desmontó, no hace nada.
    if (consent != null || !mounted) return;
    // Abre la pantalla de consentimiento (una sola vez).
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => const ConsentScreen()));
  }

  // Lanza la búsqueda navegando a la pantalla correspondiente.
  void _search([String? sym]) {
    // Toma el símbolo (parámetro o el del campo), en mayúsculas y sin espacios.
    final s = (sym ?? _ctrl.text).trim().toUpperCase();
    // Si está vacío, no hace nada.
    if (s.isEmpty) return;
    // Oculta el teclado.
    FocusScope.of(context).unfocus();
    // Navega a cripto o a acción según el toggle.
    if (_crypto) {
      // Abre la pantalla de cripto.
      Navigator.push(context,
          MaterialPageRoute(builder: (_) => CryptoScreen(symbol: s)));
    } else {
      // Abre la pantalla de análisis de acción.
      Navigator.push(context,
          MaterialPageRoute(builder: (_) => StockScreen(symbol: s)));
    }
  }

  // Abre un elemento del historial (respeta su tipo).
  void _open(SearchItem it) {
    // Si el elemento es cripto, abre la pantalla de cripto.
    if (it.type == 'crypto') {
      // Navega a cripto.
      Navigator.push(context,
          MaterialPageRoute(builder: (_) => CryptoScreen(symbol: it.symbol)));
    } else {
      // Navega a acción.
      Navigator.push(context,
          MaterialPageRoute(builder: (_) => StockScreen(symbol: it.symbol)));
    }
  }

  // Construye la UI de la pantalla.
  @override
  Widget build(BuildContext context) {
    // Estructura base con AppBar y cuerpo.
    return Scaffold(
      // Barra superior.
      appBar: AppBar(
        // Espaciado del título.
        titleSpacing: 16,
        // Título con ícono + nombre.
        title: Row(children: const [
          // Ícono de tendencia.
          Icon(Icons.trending_up, color: AppColors.accent, size: 22),
          // Separación.
          SizedBox(width: 8),
          // Nombre de la app.
          Text('Alérgico al Negativo',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        ]),
        // Acciones a la derecha: Macro + Cartera + Watchlist + menú de perfil.
        actions: [
          // Botón que abre la pantalla Macro y Geopolítica.
          IconButton(
            // Ícono de globo (macro/geo).
            icon: const Icon(Icons.public),
            // Texto de ayuda.
            tooltip: 'Macro y Geopolítica',
            // Abre la pantalla Macro.
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const MacroScreen())),
          ),
          // Botón que abre la Cartera (portafolio + journal DCA).
          IconButton(
            // Ícono de billetera.
            icon: const Icon(Icons.account_balance_wallet_outlined),
            // Texto de ayuda.
            tooltip: 'Mi Cartera',
            // Abre la pantalla de cartera.
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const PortfolioScreen())),
          ),
          // Botón que abre la Watchlist.
          IconButton(
            // Ícono de marcador.
            icon: const Icon(Icons.bookmark_border),
            // Texto de ayuda.
            tooltip: 'Watchlist',
            // Abre la pantalla de Watchlist.
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const WatchlistScreen())),
          ),
          // Menú de perfil (avatar).
          _profileMenu(),
        ],
      ),
      // Cuerpo desplazable.
      body: ListView(
        // Margen.
        padding: const EdgeInsets.all(18),
        // Contenido.
        children: [
          // Separación.
          const SizedBox(height: 8),
          // Título de sección.
          const Text('Busca una acción o cripto',
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.txt)),
          // Separación.
          const SizedBox(height: 4),
          // Subtítulo (menciona tus preferencias fijas).
          const Text('Análisis técnico con RSI, volumen y contexto macro.',
              style: TextStyle(color: AppColors.mut, fontSize: 13)),
          // Separación.
          const SizedBox(height: 16),
          // Selector Acción/Cripto.
          _typeToggle(),
          // Separación.
          const SizedBox(height: 12),
          // Fila: campo de búsqueda + botón.
          Row(children: [
            // El campo ocupa el espacio disponible.
            Expanded(
              // Campo de búsqueda (SIN autofill: no ofrece contraseña aquí).
              child: TextField(
                // Controlador del texto.
                controller: _ctrl,
                // Escribe en mayúsculas automáticamente.
                textCapitalization: TextCapitalization.characters,
                // Sin autocorrección.
                autocorrect: false,
                // Sin sugerencias del teclado.
                enableSuggestions: false,
                // Sin pistas de autofill (clave para tu regla).
                autofillHints: null,
                // Sugerencia según el tipo elegido.
                decoration: InputDecoration(
                    hintText: _crypto
                        ? 'Cripto (BTC, ETH, SOL…)'
                        : 'Ticker (NVDA, MSFT, AAPL…)'),
                // Buscar al presionar Enter.
                onSubmitted: (_) => _search(),
              ),
            ),
            // Separación.
            const SizedBox(width: 10),
            // Botón "Analizar".
            FilledButton(
              // Acción: buscar.
              onPressed: _search,
              // Contenido con relleno.
              child: const Padding(
                // Relleno del botón.
                padding: EdgeInsets.symmetric(vertical: 14, horizontal: 6),
                // Texto del botón.
                child: Text('Analizar',
                    style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
          ]),
          // Separación.
          const SizedBox(height: 22),
          // Lista del historial de búsqueda (iconos + "×").
          SearchHistoryList(onTap: _open),
          // Sección de tendencias colectivas (Fase 3 · recomendación).
          _trending(),
          // Separación antes de la sección Explorar.
          const SizedBox(height: 26),
          // Título de la sección de herramientas extra.
          const Text('Explorar',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          // Separación.
          const SizedBox(height: 10),
          // Acceso al Top del día.
          _tool(
              // Ícono de ranking.
              Icons.leaderboard_outlined,
              // Título.
              'Top del día',
              // Subtítulo.
              'Mayores subidas y caídas del mercado',
              // Acción: abre la pantalla Top del día.
              () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const MoversScreen()))),
          // Acceso al Comparador.
          _tool(
              // Ícono de comparación.
              Icons.compare_arrows,
              // Título.
              'Comparar acciones',
              // Subtítulo.
              'Hasta 4 lado a lado (precio, RSI, P/E, Graham)',
              // Acción: abre el Comparador.
              () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const CompareScreen()))),
          // Acceso al Asistente IA (Fase 1 · RAG).
          _tool(
              // Ícono de IA / chispa.
              Icons.auto_awesome,
              // Título.
              'Asistente IA',
              // Subtítulo.
              'Pregunta y aprende; mejora con el uso',
              // Acción: abre el chat del asistente.
              () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const AssistantScreen()))),
        ],
      ),
    );
  }

  // Selector segmentado Acción/Cripto.
  Widget _typeToggle() {
    // Contenedor con fondo y bordes.
    return Container(
      // Estilo.
      decoration: BoxDecoration(
          // Fondo de cabecera.
          color: AppColors.head,
          // Esquinas redondeadas.
          borderRadius: BorderRadius.circular(10)),
      // Relleno interno.
      padding: const EdgeInsets.all(4),
      // Fila con los dos segmentos.
      child: Row(children: [
        // Segmento "Acción".
        _seg('Acción', !_crypto, () => setState(() => _crypto = false)),
        // Segmento "Cripto".
        _seg('Cripto', _crypto, () => setState(() => _crypto = true)),
      ]),
    );
  }

  // Construye un segmento del selector.
  Widget _seg(String t, bool active, VoidCallback onTap) => Expanded(
        // Detecta toques.
        child: GestureDetector(
          // Acción al tocar.
          onTap: onTap,
          // Contenedor con estilo según esté activo.
          child: Container(
            // Relleno vertical.
            padding: const EdgeInsets.symmetric(vertical: 9),
            // Fondo verde si activo.
            decoration: BoxDecoration(
                // Color según estado.
                color: active ? AppColors.accent : Colors.transparent,
                // Esquinas redondeadas.
                borderRadius: BorderRadius.circular(8)),
            // Texto del segmento.
            child: Text(t,
                // Centrado.
                textAlign: TextAlign.center,
                // Color según estado.
                style: TextStyle(
                    color: active ? Colors.black : AppColors.mut,
                    fontWeight: FontWeight.w700,
                    fontSize: 13)),
          ),
        ),
      );

  // Sección "Tendencias": tickers más buscados por todos (recomendación colectiva).
  Widget _trending() {
    // Carga las tendencias de forma asíncrona desde la función agregada.
    return FutureBuilder<List<String>>(
      // Fuente de datos: RPC ia_trending.
      future: RecoService.tendencias(limite: 8),
      // Construye según el resultado.
      builder: (context, snap) {
        // Lista de tickers (o vacía mientras carga / si no hay datos).
        final list = snap.data ?? [];
        // Si no hay tendencias todavía, no muestra nada.
        if (list.isEmpty) return const SizedBox.shrink();
        // Columna con título + chips.
        return Column(
          // Alinea a la izquierda.
          crossAxisAlignment: CrossAxisAlignment.start,
          // Contenido.
          children: [
            // Separación superior.
            const SizedBox(height: 24),
            // Título de la sección.
            const Text('🔥 TENDENCIAS DE LA COMUNIDAD',
                style: TextStyle(
                    color: AppColors.mut,
                    fontSize: 11,
                    letterSpacing: .5,
                    fontWeight: FontWeight.w700)),
            // Separación.
            const SizedBox(height: 8),
            // Chips con los tickers en tendencia (se acomodan y saltan de línea).
            Wrap(
              // Espacio horizontal entre chips.
              spacing: 8,
              // Espacio vertical entre filas.
              runSpacing: 8,
              // Un chip por ticker.
              children: list
                  .map((t) => GestureDetector(
                        // Al tocar, abre el análisis del ticker.
                        onTap: () => Navigator.push(context,
                            MaterialPageRoute(
                                builder: (_) => StockScreen(symbol: t))),
                        // Chip con estilo de píldora.
                        child: Container(
                          // Relleno interno.
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 7),
                          // Estilo.
                          decoration: BoxDecoration(
                              // Fondo oscuro.
                              color: const Color(0xFF10151F),
                              // Bordes muy redondeados.
                              borderRadius: BorderRadius.circular(20),
                              // Borde de línea.
                              border: Border.all(color: AppColors.line)),
                          // Texto del ticker.
                          child: Text(t,
                              style: const TextStyle(
                                  color: AppColors.txt,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13)),
                        ),
                      ))
                  .toList(),
            ),
          ],
        );
      },
    );
  }

  // Tarjeta de acceso a una herramienta en la sección "Explorar".
  Widget _tool(
      IconData icon, String title, String subtitle, VoidCallback onTap) {
    // Área táctil con bordes redondeados.
    return InkWell(
      // Acción al tocar.
      onTap: onTap,
      // Bordes del área táctil.
      borderRadius: BorderRadius.circular(12),
      // Contenedor con estilo de tarjeta.
      child: Container(
        // Margen inferior entre tarjetas.
        margin: const EdgeInsets.only(bottom: 10),
        // Relleno interno.
        padding: const EdgeInsets.all(14),
        // Estilo.
        decoration: BoxDecoration(
            // Fondo de panel.
            color: AppColors.panel,
            // Esquinas.
            borderRadius: BorderRadius.circular(12),
            // Borde.
            border: Border.all(color: AppColors.line)),
        // Fila: ícono + textos + flecha.
        child: Row(
          // Contenido.
          children: [
            // Ícono de la herramienta.
            Icon(icon, color: AppColors.accent),
            // Separación.
            const SizedBox(width: 12),
            // Título + subtítulo (ocupan el espacio).
            Expanded(
              // Columna.
              child: Column(
                // Alinea a la izquierda.
                crossAxisAlignment: CrossAxisAlignment.start,
                // Contenido.
                children: [
                  // Título.
                  Text(title,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  // Subtítulo.
                  Text(subtitle,
                      style: const TextStyle(
                          color: AppColors.mut, fontSize: 12)),
                ],
              ),
            ),
            // Flecha a la derecha.
            const Icon(Icons.chevron_right, color: AppColors.mut),
          ],
        ),
      ),
    );
  }

  // Menú de perfil (avatar con iniciales) en la esquina superior derecha.
  Widget _profileMenu() {
    // Correo del usuario (o "Usuario" si falta).
    final email = SupabaseService.user?.email ?? 'Usuario';
    // Primera letra para el avatar.
    final initial = email.isNotEmpty ? email[0].toUpperCase() : '?';
    // Menú emergente al tocar el avatar.
    return PopupMenuButton<String>(
      // Desplazamiento del menú respecto al botón.
      offset: const Offset(0, 46),
      // Color de fondo del menú.
      color: AppColors.panel,
      // Acción según la opción elegida.
      onSelected: (v) async {
        // Opción "perfil": abre la pantalla de perfil.
        if (v == 'perfil') {
          // Navega al perfil.
          Navigator.push(context,
              MaterialPageRoute(builder: (_) => const ProfileScreen()));
          // Opción "salir": cierra la sesión.
        } else if (v == 'salir') {
          // Cierra sesión en Supabase (el AuthGate volverá al login).
          await SupabaseService.signOut();
        }
      },
      // Define las opciones del menú.
      itemBuilder: (_) => const [
        // Opción configurar perfil.
        PopupMenuItem(value: 'perfil', child: Text('⚙️  Configurar perfil')),
        // Opción cerrar sesión.
        PopupMenuItem(value: 'salir', child: Text('⎋  Cerrar sesión')),
      ],
      // Avatar visible en la AppBar.
      child: Padding(
        // Margen derecho.
        padding: const EdgeInsets.only(right: 12),
        // Círculo con la inicial.
        child: CircleAvatar(
          // Radio del avatar.
          radius: 16,
          // Fondo del avatar.
          backgroundColor: AppColors.head,
          // Inicial en verde.
          child: Text(initial,
              style: const TextStyle(
                  color: AppColors.accent, fontWeight: FontWeight.w800)),
        ),
      ),
    );
  }
}
