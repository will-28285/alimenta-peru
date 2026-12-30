import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:alimentaperu_app/data/fecha_lima.dart';
import 'package:alimentaperu_app/data/models/reserva_racion.dart';
import 'package:alimentaperu_app/data/services/reserva_service.dart';
import 'package:alimentaperu_app/viewmodels/menu_diario_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/login_viewmodel.dart';
import 'package:alimentaperu_app/views/reservas/widgets_reservas.dart';

/// Menú del día del comensal: reservar, "Mis reservas de hoy" con su ticket
/// digital y la opción responsable de liberar la ración.
class MenuDiarioView extends StatefulWidget {
  const MenuDiarioView({super.key});

  @override
  State<MenuDiarioView> createState() => _MenuDiarioViewState();
}

class _MenuDiarioViewState extends State<MenuDiarioView> {
  final Color primaryGreen = const Color(0xFF1B5E20);
  final Color accentGreen = const Color(0xFF2E7D32);
  late final _vm = context.read<MenuDiarioViewModel>();
  late final _historialReservas = _vm.historialReservas();
  late final _misReservas = _vm.misReservasHoy();
  Timer? _reloj;

  @override
  void initState() {
    super.initState();
    _vm.escucharMenu();
    // La cuenta regresiva y los cortes de hora se revisan cada 30 s.
    _reloj = Timer.periodic(
      const Duration(seconds: 30),
      (_) => mounted ? setState(() {}) : null,
    );
  }

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }

  Future<void> _intentarReserva(MenuDiarioViewModel menuVM) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Confirmar reserva?', textAlign: TextAlign.center),
        content: Text(
          'Se reservará 1 ración. Te quedarán '
          '${menuVM.reservasRestantes - 1} de ${ReservaService.maxReservasPorDia} '
          'reservas hoy.\n\nRecógela de '
          '${HorarioReservas.hhmm(menuVM.horario.inicioRecojo)} a '
          '${HorarioReservas.hhmm(menuVM.horario.tolerancia)}.',
          style: const TextStyle(fontSize: 17),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sí, reservar'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;

    final error = await menuVM.reservar();
    if (!mounted) return;
    avisar(context, error ?? '¡Reserva confirmada!', ok: error == null);
  }

  Future<void> _liberar(ReservaRacion r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Liberar tu ración?'),
        content: const Text(
          'Al liberar tu ración, permites que otra familia del comedor pueda '
          'alimentarse hoy. ¿Deseas liberar tu plato?',
          style: TextStyle(fontSize: 17),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('No, sí iré'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Sí, liberar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final error = await _vm.liberar(r.id);
    if (!mounted) return;
    avisar(
      context,
      error ?? 'Gracias. Tu ración ya está disponible para otra familia.',
      ok: error == null,
    );
  }

  void _verTicket(ReservaRacion r) {
    showDialog<void>(
      context: context,
      builder: (c) => Dialog(
        backgroundColor: Colors.black,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'TICKET DE RACIÓN',
                style: GoogleFonts.atkinsonHyperlegible(
                  color: Colors.white70,
                  fontSize: 15,
                  letterSpacing: 2,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                r.nombre,
                textAlign: TextAlign.center,
                style: GoogleFonts.atkinsonHyperlegible(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEB3B),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Text(
                      'DNI',
                      style: GoogleFonts.atkinsonHyperlegible(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      r.dni.isEmpty ? '—' : r.dni,
                      style: GoogleFonts.atkinsonHyperlegible(
                        fontSize: 40,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Código ${r.codigo}',
                style: GoogleFonts.atkinsonHyperlegible(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 3,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${r.plato} · ${DateFormat('dd/MM/yyyy').format(FechaLima.fecha(r.dia))}',
                textAlign: TextAlign.center,
                style: GoogleFonts.atkinsonHyperlegible(
                  color: Colors.white,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                EstadoReserva.etiqueta(r.estado),
                style: GoogleFonts.atkinsonHyperlegible(
                  color: const Color(0xFF81C784),
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Muestra este ticket o di tu DNI en el mostrador.',
                textAlign: TextAlign.center,
                style: GoogleFonts.atkinsonHyperlegible(
                  color: Colors.white70,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Cerrar'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _textoBoton(MenuDiarioViewModel vm) {
    if (vm.reservando) return 'Reservando…';
    if (!vm.hayMenu) return 'Sin menú hoy';
    if (vm.bloqueado) return 'Reservas en pausa';
    if (vm.reservasRestantes <= 0) return 'Ya reservaste 2 hoy';
    if (!vm.reservaAbierta) {
      return 'Reservas cerradas (hasta las '
          '${HorarioReservas.hhmm(vm.horario.corteReserva)})';
    }
    if (vm.racionesDisponibles <= 0) return 'Plato agotado';
    return 'Reservar mi ración';
  }

  @override
  Widget build(BuildContext context) {
    final menuVM = Provider.of<MenuDiarioViewModel>(context);
    final user = context.read<LoginViewModel>().currentUser;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F5),
      appBar: AppBar(title: const Text('Menú de hoy')),
      body: menuVM.isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
              children: [
                _tarjetaMenu(menuVM),
                const SizedBox(height: 24),
                if (menuVM.bloqueado) _avisoBloqueo(menuVM),
                SizedBox(
                  height: 64,
                  child: ElevatedButton(
                    onPressed: menuVM.puedeReservar && !menuVM.reservando
                        ? () => _intentarReserva(menuVM)
                        : null,
                    child: Text(
                      _textoBoton(menuVM),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 18),
                    ),
                  ),
                ),
                if (menuVM.hayMenu) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Te quedan ${menuVM.reservasRestantes} de '
                    '${ReservaService.maxReservasPorDia} reservas hoy · '
                    'reserva hasta las '
                    '${HorarioReservas.hhmm(menuVM.horario.corteReserva)}',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.atkinsonHyperlegible(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: primaryGreen,
                    ),
                  ),
                ],
                if (user != null) ...[
                  const SizedBox(height: 30),
                  _titulo(
                    Icons.confirmation_number_rounded,
                    'Mis reservas de hoy',
                  ),
                  StreamBuilder<List<ReservaRacion>>(
                    stream: _misReservas,
                    builder: (context, snap) {
                      final hoy = snap.data ?? const <ReservaRacion>[];
                      if (snap.connectionState == ConnectionState.waiting) {
                        return const LinearProgressIndicator();
                      }
                      if (hoy.isEmpty) {
                        return _vacio('Hoy no tienes reservas.');
                      }
                      return Column(
                        children: [
                          for (final r in hoy) _tarjetaReserva(menuVM, r),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 30),
                  _titulo(Icons.history_rounded, 'Historial'),
                  StreamBuilder<List<ReservaRacion>>(
                    stream: _historialReservas,
                    builder: (context, snap) {
                      if (snap.connectionState == ConnectionState.waiting) {
                        return const LinearProgressIndicator();
                      }
                      final hoy = FechaLima.dia(menuVM.ahora());
                      final anteriores = (snap.data ?? const <ReservaRacion>[])
                          .where((r) => r.dia != hoy)
                          .toList();
                      if (anteriores.isEmpty) {
                        return _vacio('Aún no tienes reservas anteriores.');
                      }
                      return Column(
                        children: [
                          for (final r in anteriores) _filaHistorial(r),
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
    );
  }

  Widget _tarjetaMenu(MenuDiarioViewModel menuVM) => Container(
    padding: const EdgeInsets.all(26),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(26),
    ),
    child: Column(
      children: [
        const Icon(Icons.restaurant_menu, size: 46, color: Colors.orange),
        const SizedBox(height: 14),
        Text(
          menuVM.platoPrincipal,
          textAlign: TextAlign.center,
          style: GoogleFonts.atkinsonHyperlegible(
            fontSize: 26,
            fontWeight: FontWeight.w900,
            color: const Color(0xFF2D3436),
          ),
        ),
        const Divider(height: 32),
        Text(
          !menuVM.hayMenu
              ? 'Vuelve más tarde'
              : menuVM.racionesDisponibles == 1
              ? 'Queda 1 ración'
              : 'Quedan ${menuVM.racionesDisponibles} raciones',
          style: GoogleFonts.atkinsonHyperlegible(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.grey[800],
          ),
        ),
      ],
    ),
  );

  Widget _avisoBloqueo(MenuDiarioViewModel vm) {
    final hasta = vm.faltas.bloqueadoHasta!;
    final desde = FechaLima.sumarDias(hasta, 1);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEBEE),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        'No viniste a recoger ${vm.faltas.faltas} raciones reservadas sin '
        'avisar en los últimos ${ReservaService.ventanaFaltasDias} días. '
        'Podrás reservar de nuevo desde el '
        '${DateFormat('dd/MM').format(FechaLima.fecha(desde))}. '
        'Si no puedes venir, libera tu ración a tiempo.',
        style: GoogleFonts.atkinsonHyperlegible(
          fontSize: 16,
          color: const Color(0xFFB71C1C),
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _tarjetaReserva(MenuDiarioViewModel vm, ReservaRacion r) {
    final h = vm.horario;
    final ahora = vm.ahora();
    final pendiente = EstadoReserva.porRecoger(r.estado);
    final puedeLiberar =
        r.estado == EstadoReserva.reservada && h.liberacionAbierta(ahora);
    final minutos = h.minutosParaReclamar(ahora);
    final empezo = HorarioReservas.minutosLima(ahora) >= h.inicioRecojo;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: pendiente ? accentGreen : Colors.transparent,
          width: 2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  r.plato,
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              EstadoChip(r.estado),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${DateFormat('dd/MM/yyyy').format(FechaLima.fecha(r.dia))} · '
            'Recojo de ${HorarioReservas.hhmm(h.inicioRecojo)} a '
            '${HorarioReservas.hhmm(h.tolerancia)}',
            style: GoogleFonts.atkinsonHyperlegible(
              fontSize: 15,
              color: Colors.grey[700],
            ),
          ),
          if (pendiente) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: minutos <= 30
                    ? const Color(0xFFFFF4E0)
                    : const Color(0xFFE8F5E9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.timer_outlined,
                    color: minutos <= 30
                        ? const Color(0xFFB26A00)
                        : accentGreen,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      minutos == 0
                          ? 'Ya pasó la hora de recojo.'
                          : empezo
                          ? 'Te quedan ${_duracion(minutos)} para reclamar tu ración'
                          : 'Puedes recogerla desde las '
                                '${HorarioReservas.hhmm(h.inicioRecojo)} '
                                '(quedan ${_duracion(minutos)} hasta el cierre)',
                      style: GoogleFonts.atkinsonHyperlegible(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () => _verTicket(r),
              icon: const Icon(Icons.confirmation_number_outlined),
              label: const Text('Ver mi ticket digital'),
            ),
          ],
          if (puedeLiberar) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: vm.liberando(r.id) ? null : () => _liberar(r),
              icon: const Icon(Icons.volunteer_activism_outlined),
              label: Text(
                'No podré asistir (liberar ración)',
                style: GoogleFonts.atkinsonHyperlegible(fontSize: 16),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Puedes liberarla hasta las '
                '${HorarioReservas.hhmm(h.corteLiberacion)}.',
                textAlign: TextAlign.center,
                style: GoogleFonts.atkinsonHyperlegible(
                  fontSize: 14,
                  color: Colors.grey[700],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _duracion(int minutos) {
    if (minutos < 60) return '$minutos min';
    final h = minutos ~/ 60, m = minutos % 60;
    return m == 0 ? '$h h' : '$h h $m min';
  }

  Widget _filaHistorial(ReservaRacion r) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                r.plato,
                style: GoogleFonts.atkinsonHyperlegible(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              Text(
                DateFormat('dd/MM/yyyy').format(FechaLima.fecha(r.dia)),
                style: GoogleFonts.atkinsonHyperlegible(
                  color: Colors.grey[700],
                  fontSize: 15,
                ),
              ),
            ],
          ),
        ),
        EstadoChip(r.estado),
      ],
    ),
  );

  Widget _titulo(IconData icono, String texto) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Icon(icono, color: primaryGreen),
        const SizedBox(width: 8),
        Text(
          texto,
          style: GoogleFonts.atkinsonHyperlegible(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF2D3436),
          ),
        ),
      ],
    ),
  );

  Widget _vacio(String texto) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Text(
      texto,
      textAlign: TextAlign.center,
      style: GoogleFonts.atkinsonHyperlegible(
        color: Colors.grey[700],
        fontSize: 16,
      ),
    ),
  );
}
