import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/data/models/reserva_racion.dart';
import 'package:alimentaperu_app/data/services/procesador_reservas.dart';
import 'package:alimentaperu_app/viewmodels/servicio_reservas_viewmodel.dart';

/// Va en el panel del personal. Mientras el panel está abierto:
/// - mantiene activa la liberación automática por tolerancia;
/// - avisa (ámbar 30 min antes, rojo después) si hay raciones por recoger.
class AlarmaReservas extends StatefulWidget {
  const AlarmaReservas({super.key, required this.ruta});

  /// Pantalla que se abre al tocar el aviso.
  final String ruta;

  @override
  State<AlarmaReservas> createState() => _AlarmaReservasState();
}

class _AlarmaReservasState extends State<AlarmaReservas> {
  late final _procesador = context.read<ProcesadorReservas>();
  late final _vm = context.read<ServicioReservasViewModel>();
  late final _reservas = _vm.reservasHoy();
  late final _horario = _vm.horario();
  Timer? _reloj;

  @override
  void initState() {
    super.initState();
    _procesador.iniciar();
    _reloj = Timer.periodic(
      const Duration(seconds: 30),
      (_) => mounted ? setState(() {}) : null,
    );
  }

  @override
  void dispose() {
    _reloj?.cancel();
    _procesador.detener();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<HorarioReservas>(
      stream: _horario,
      builder: (context, hSnap) => StreamBuilder<List<ReservaRacion>>(
        stream: _reservas,
        builder: (context, rSnap) {
          final h = hSnap.data ?? HorarioReservas.porDefecto;
          final reservas = rSnap.data;
          if (reservas == null) return const SizedBox.shrink();
          final pendientes = reservas
              .where((r) => EstadoReserva.porRecoger(r.estado))
              .length;
          final ahora = _vm.ahora();
          final vencida = h.toleranciaVencida(ahora);
          final faltan = h.minutosParaReclamar(ahora);
          if (pendientes == 0 || (!vencida && faltan > 30)) {
            return const SizedBox.shrink();
          }
          final color = vencida
              ? const Color(0xFFC62828)
              : const Color(0xFFB26A00);
          return Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Material(
              color: vencida
                  ? const Color(0xFFFFEBEE)
                  : const Color(0xFFFFF4E0),
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => Navigator.pushNamed(context, widget.ruta),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: color, width: 2),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.alarm_rounded, color: color, size: 30),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          vencida
                              ? 'Hay $pendientes ${pendientes == 1 ? 'ración reservada que aún no ha sido recogida' : 'raciones reservadas que aún no han sido recogidas'}.'
                              : 'Faltan $faltan min para la tolerancia y hay '
                                    '$pendientes ${pendientes == 1 ? 'ración' : 'raciones'} por recoger.',
                          style: GoogleFonts.atkinsonHyperlegible(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: color,
                          ),
                        ),
                      ),
                      Icon(Icons.chevron_right, color: color),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
