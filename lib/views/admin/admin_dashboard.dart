import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:alimentaperu_app/views/reservas/alarma_reservas.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/data/roles.dart';
import 'package:alimentaperu_app/viewmodels/login_viewmodel.dart';
import 'package:alimentaperu_app/views/widgets/resumen_alertas_dra.dart';

class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key});

  void _cerrarSesion(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          "¿Cerrar Sesión?",
          style: GoogleFonts.atkinsonHyperlegible(fontWeight: FontWeight.w600),
        ),
        content: Text(
          "¿Estás seguro que deseas salir de Alimenta Perú?",
          style: GoogleFonts.atkinsonHyperlegible(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              "Cancelar",
              style: GoogleFonts.atkinsonHyperlegible(color: Colors.grey),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () async {
              await context.read<LoginViewModel>().cerrarSesion();
              if (context.mounted) {
                Navigator.pushNamedAndRemoveUntil(
                  context,
                  '/login',
                  (_) => false,
                );
              }
            },
            child: Text(
              "Salir",
              style: GoogleFonts.atkinsonHyperlegible(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  String _fechaHoy() {
    final now = DateTime.now();
    const dias = [
      'Lunes',
      'Martes',
      'Miércoles',
      'Jueves',
      'Viernes',
      'Sábado',
      'Domingo',
    ];
    const meses = [
      'enero',
      'febrero',
      'marzo',
      'abril',
      'mayo',
      'junio',
      'julio',
      'agosto',
      'septiembre',
      'octubre',
      'noviembre',
      'diciembre',
    ];
    return '${dias[now.weekday - 1]}, ${now.day} de ${meses[now.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final login = context.watch<LoginViewModel>();
    final esCocina = login.rol == Roles.cocina;
    final String userName = login.nombreParaSaludo;

    const Color darkGreen = Color(0xFF1A4D2E);
    const Color bgColor = Color(0xFFF0F4F1);
    const Color cardBorder = Color(0xFFBDDAC8);
    const Color textDark = Color(0xFF1C3326);
    const Color textMuted = Color(0xFF4F6F5E);

    return Scaffold(
      backgroundColor: bgColor,
      body: Column(
        children: [
          // ── HEADER ESTILO COMENSAL ADAPTADO PARA ADMIN ──
          Container(
            decoration: const BoxDecoration(
              color: darkGreen,
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(35),
                bottomRight: Radius.circular(35),
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Stack(
                children: [
                  Positioned(
                    top: -50,
                    right: -50,
                    child: Container(
                      width: 160,
                      height: 160,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.05),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: -30,
                    left: 40,
                    child: Container(
                      width: 90,
                      height: 90,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.04),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 12, 22, 35),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  child: const Center(
                                    child: Text(
                                      '🌿',
                                      style: TextStyle(fontSize: 16),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  esCocina
                                      ? 'Alimenta Perú | Cocina'
                                      : 'Alimenta Perú | Admin',
                                  style: GoogleFonts.atkinsonHyperlegible(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.white.withValues(alpha: 0.8),
                                  ),
                                ),
                              ],
                            ),
                            IconButton(
                              tooltip: 'Cerrar sesión',
                              onPressed: () => _cerrarSesion(context),
                              style: IconButton.styleFrom(
                                minimumSize: const Size(48, 48),
                                backgroundColor: Colors.white.withValues(
                                  alpha: 0.12,
                                ),
                                side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.3),
                                ),
                              ),
                              icon: const Icon(
                                Icons.logout_rounded,
                                size: 22,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 25),
                        // Indicadores de la investigación: no es para las
                        // usuarias; el equipo entra con una pulsación larga.
                        GestureDetector(
                          onLongPress: login.puedeAcceder('/indicadores')
                              ? () =>
                                    Navigator.pushNamed(context, '/indicadores')
                              : null,
                          child: Text(
                            esCocina ? 'Panel de cocina' : 'Panel de control',
                            style: GoogleFonts.atkinsonHyperlegible(
                              fontSize: 14,
                              letterSpacing: 1.4,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '¡Hola, $userName!',
                          style: GoogleFonts.atkinsonHyperlegible(
                            fontSize: 28,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            height: 1.15,
                          ),
                        ),
                        Text(
                          "COMEDOR VILLA EL SALVADOR",
                          style: GoogleFonts.atkinsonHyperlegible(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: Colors.white.withValues(
                              alpha: 0.8,
                            ), // Color blanco suave para no saturar
                            letterSpacing: 1.2,
                          ),
                        ),

                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.15),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.calendar_today_rounded,
                                size: 14,
                                color: Colors.white70,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _fechaHoy(),
                                style: GoogleFonts.atkinsonHyperlegible(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.white.withValues(alpha: 0.8),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── CUERPO (LISTA DE MÓDULOS) ──
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 25, 22, 30),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Reservas: liberación por tolerancia y aviso de la hora
                  // de corte mientras el panel está abierto.
                  AlarmaReservas(
                    ruta: esCocina ? '/mostrador' : '/monitor_reservas',
                  ),
                  // RF-04: el DRA se calcula al abrir el panel.
                  const ResumenAlertasDra(),
                  Text(
                    'MÓDULOS DISPONIBLES',
                    style: GoogleFonts.atkinsonHyperlegible(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.5,
                      color: textMuted,
                    ),
                  ),
                  const SizedBox(height: 15),

                  _buildDashboardCard(
                    context,
                    title: 'Registro de menú',
                    subtitle: 'Control de raciones y platos diarios',
                    icon: Icons.restaurant_menu_rounded,
                    accentColor: const Color(0xFFE8924A),
                    iconBg: const Color(0xFFFFF0E4),
                    iconColor: const Color(0xFFC86A1A),
                    cardBorderColor: cardBorder,
                    textDark: textDark,
                    textMuted: textMuted,
                    route: '/registro_menu',
                  ),
                  const SizedBox(height: 14),

                  _buildDashboardCard(
                    context,
                    title: 'Inventario central',
                    subtitle: 'Gestión de stock, ingresos y salidas',
                    icon: Icons.inventory_2_rounded,
                    accentColor: const Color(0xFF1D9E75),
                    iconBg: const Color(0xFFE1F5EE),
                    iconColor: const Color(0xFF0F6E56),
                    cardBorderColor: cardBorder,
                    textDark: textDark,
                    textMuted: textMuted,
                    route: '/inventario',
                  ),
                  const SizedBox(height: 14),

                  if (login.puedeAcceder('/beneficiarias')) ...[
                    _buildDashboardCard(
                      context,
                      title: 'Beneficiarias',
                      subtitle:
                          'Padrón de comensales y asistencia', // <-- CORREGIDO
                      icon: Icons.people_alt_rounded,
                      accentColor: const Color(0xFF3B82C4),
                      iconBg: const Color(0xFFE3F0FF),
                      iconColor: const Color(0xFF1C5FA8),
                      cardBorderColor: cardBorder,
                      textDark: textDark,
                      textMuted: textMuted,
                      route: '/beneficiarias',
                    ),
                    const SizedBox(height: 14),
                  ],
                  _buildDashboardCard(
                    context,
                    title: 'Predicción DRA',
                    subtitle: 'Alertas de desabastecimiento',
                    icon: Icons.online_prediction_rounded,
                    accentColor: const Color(0xFFC62828),
                    iconBg: const Color(0xFFFFEBEE),
                    iconColor: const Color(0xFFB71C1C),
                    cardBorderColor: cardBorder,
                    textDark: textDark,
                    textMuted: textMuted,
                    route: '/prediccion_dra',
                  ),
                  const SizedBox(height: 14),
                  _buildDashboardCard(
                    context,
                    title: 'Conteo físico',
                    subtitle: 'Comparar almacén con la app',
                    icon: Icons.fact_check_rounded,
                    accentColor: const Color(0xFF00897B),
                    iconBg: const Color(0xFFE0F2F1),
                    iconColor: const Color(0xFF00695C),
                    cardBorderColor: cardBorder,
                    textDark: textDark,
                    textMuted: textMuted,
                    route: '/conteo_fisico',
                  ),
                  const SizedBox(height: 14),
                  _buildDashboardCard(
                    context,
                    title: 'Sincronización',
                    subtitle: 'Cambios guardados sin conexión',
                    icon: Icons.sync_rounded,
                    accentColor: const Color(0xFF6D4C41),
                    iconBg: const Color(0xFFEFEBE9),
                    iconColor: const Color(0xFF4E342E),
                    cardBorderColor: cardBorder,
                    textDark: textDark,
                    textMuted: textMuted,
                    route: '/estado_sync',
                  ),
                  const SizedBox(height: 14),
                  _buildDashboardCard(
                    context,
                    title: 'Mostrador y despacho',
                    subtitle: 'Validar por DNI y entregar raciones',
                    icon: Icons.point_of_sale_rounded,
                    accentColor: const Color(0xFF2E7D32),
                    iconBg: const Color(0xFFE8F5E9),
                    iconColor: const Color(0xFF1B5E20),
                    cardBorderColor: cardBorder,
                    textDark: textDark,
                    textMuted: textMuted,
                    route: '/mostrador',
                  ),
                  const SizedBox(height: 14),
                  if (login.puedeAcceder('/monitor_reservas')) ...[
                    _buildDashboardCard(
                      context,
                      title: 'Monitor de reservas',
                      subtitle: 'Tolerancia, liberación y fila de espera',
                      icon: Icons.alarm_rounded,
                      accentColor: const Color(0xFFB26A00),
                      iconBg: const Color(0xFFFFF4E0),
                      iconColor: const Color(0xFF8A4B00),
                      cardBorderColor: cardBorder,
                      textDark: textDark,
                      textMuted: textMuted,
                      route: '/monitor_reservas',
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (login.puedeAcceder('/reportes'))
                    _buildDashboardCard(
                      context,
                      title: 'Reportes y gestión',
                      subtitle:
                          'Análisis logístico y de consumo', // <-- CORREGIDO
                      icon: Icons.analytics_rounded,
                      accentColor: const Color(0xFF7F77DD),
                      iconBg: const Color(0xFFEEEDFE),
                      iconColor: const Color(0xFF534AB7),
                      cardBorderColor: cardBorder,
                      textDark: textDark,
                      textMuted: textMuted,
                      route: '/reportes',
                    ),
                  const SizedBox(height: 14),
                  _buildDashboardCard(
                    context,
                    title: 'Tu opinión',
                    subtitle: 'Encuesta sobre el uso de la app',
                    icon: Icons.rate_review_rounded,
                    accentColor: const Color(0xFFF9A825),
                    iconBg: const Color(0xFFFFF8E1),
                    iconColor: const Color(0xFFF57F17),
                    cardBorderColor: cardBorder,
                    textDark: textDark,
                    textMuted: textMuted,
                    route: '/encuesta_tam',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --- WIDGET DE TARJETA ---
  Widget _buildDashboardCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required Color iconBg,
    required Color iconColor,
    required Color cardBorderColor,
    required Color textDark,
    required Color textMuted,
    required String route,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: () => Navigator.pushNamed(context, route),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: cardBorderColor.withValues(alpha: 0.55)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.015),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Stack(
            children: [
              Positioned(
                top: 0,
                left: 0,
                bottom: 0,
                child: Container(
                  width: 4,
                  decoration: BoxDecoration(
                    color: accentColor,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(18),
                      bottomLeft: Radius.circular(18),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 16,
                  horizontal: 16,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: iconBg,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(icon, size: 24, color: iconColor),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: GoogleFonts.atkinsonHyperlegible(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: textDark,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            subtitle,
                            style: GoogleFonts.atkinsonHyperlegible(
                              fontSize: 14,
                              color: textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      width: 28,
                      height: 28,
                      decoration: const BoxDecoration(
                        color: Color(0xFFEEF3EE),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: Color(0xFF3B7A57),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
