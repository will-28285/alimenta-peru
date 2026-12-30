import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:alimentaperu_app/data/models/reserva_racion.dart';

/// Colores de cada estado de la reserva (fondo, texto).
(Color, Color) coloresEstado(String estado) => switch (estado) {
  EstadoReserva.reservada => (const Color(0xFFE3F2FD), const Color(0xFF0D47A1)),
  EstadoReserva.validada => (const Color(0xFFEDE7F6), const Color(0xFF4527A0)),
  EstadoReserva.entregada => (const Color(0xFFE8F5E9), const Color(0xFF1B5E20)),
  EstadoReserva.liberadaVoluntaria || EstadoReserva.liberadaPorTolerancia => (
    const Color(0xFFFFF3E0),
    const Color(0xFF8A4B00),
  ),
  EstadoReserva.reasignadaEspera => (
    const Color(0xFFE0F2F1),
    const Color(0xFF00574B),
  ),
  EstadoReserva.noShowPenalizado => (
    const Color(0xFFFFEBEE),
    const Color(0xFFB71C1C),
  ),
  _ => (const Color(0xFFEEEEEE), const Color(0xFF424242)),
};

class EstadoChip extends StatelessWidget {
  const EstadoChip(this.estado, {super.key});
  final String estado;

  @override
  Widget build(BuildContext context) {
    final (fondo, texto) = coloresEstado(estado);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        EstadoReserva.etiqueta(estado),
        style: GoogleFonts.atkinsonHyperlegible(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: texto,
        ),
      ),
    );
  }
}

/// Recuadro del tablero en vivo (número grande y su nombre).
class CifraTablero extends StatelessWidget {
  const CifraTablero({
    super.key,
    required this.valor,
    required this.titulo,
    required this.color,
    required this.icono,
  });

  final int valor;
  final String titulo;
  final Color color;
  final IconData icono;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border(left: BorderSide(color: color, width: 5)),
      ),
      child: Row(
        children: [
          Icon(icono, color: color, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$valor',
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                Text(
                  titulo,
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF4F6F5E),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Tablero de 4 cifras: cocinados, servidos, por recoger y liberados.
class TableroCuatro extends StatelessWidget {
  const TableroCuatro(this.t, {super.key});
  final TableroServicio t;

  @override
  Widget build(BuildContext context) {
    Widget fila(Widget a, Widget b) => Row(
      children: [
        Expanded(child: a),
        const SizedBox(width: 10),
        Expanded(child: b),
      ],
    );
    return Column(
      children: [
        fila(
          CifraTablero(
            valor: t.preparadas,
            titulo: 'Cocinados',
            color: const Color(0xFF1A4D2E),
            icono: Icons.soup_kitchen_rounded,
          ),
          CifraTablero(
            valor: t.servidas,
            titulo: 'Servidos',
            color: const Color(0xFF2E7D32),
            icono: Icons.check_circle_rounded,
          ),
        ),
        const SizedBox(height: 10),
        fila(
          CifraTablero(
            valor: t.porRecoger,
            titulo: 'Por recoger',
            color: const Color(0xFF0D47A1),
            icono: Icons.hourglass_top_rounded,
          ),
          CifraTablero(
            valor: t.liberadas,
            titulo: 'Liberados',
            color: const Color(0xFF8A4B00),
            icono: Icons.volunteer_activism_rounded,
          ),
        ),
      ],
    );
  }
}

/// Aviso flotante con el color del resultado.
void avisar(BuildContext context, String texto, {bool ok = true}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          texto,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        backgroundColor: ok ? const Color(0xFF2E7D52) : Colors.orange.shade800,
        duration: const Duration(seconds: 4),
      ),
    );
}
