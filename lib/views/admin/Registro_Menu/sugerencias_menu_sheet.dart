import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/data/algorithm/motor_reglas_menu.dart';
import 'package:alimentaperu_app/viewmodels/sugerencia_menu_viewmodel.dart';

/// Panel con los menús sugeridos (RF-05). Devuelve la sugerencia elegida.
Future<SugerenciaMenu?> mostrarSugerenciasMenu(BuildContext context) {
  context.read<SugerenciaMenuViewModel>().sugerir();
  return showModalBottomSheet<SugerenciaMenu>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _SugerenciasSheet(),
  );
}

class _SugerenciasSheet extends StatelessWidget {
  const _SugerenciasSheet();

  static const _verde = Color(0xFF1A4D2E);

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SugerenciaMenuViewModel>();
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Text(
              'Menús sugeridos',
              style: GoogleFonts.atkinsonHyperlegible(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: _verde,
              ),
            ),
            Text(
              'Según el stock, primero lo que vence antes',
              style: GoogleFonts.atkinsonHyperlegible(
                fontSize: 16,
                color: Colors.grey[700],
              ),
            ),
            const SizedBox(height: 16),
            if (vm.cargando)
              Padding(
                padding: const EdgeInsets.all(30),
                child: Column(
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Text(
                      'Consultando a la IA con el stock de hoy…\n'
                      'Puede tardar unos segundos.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.atkinsonHyperlegible(
                        fontSize: 16,
                        color: Colors.grey[700],
                      ),
                    ),
                  ],
                ),
              ),
            if (!vm.cargando && vm.aviso != null)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF4E0),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  vm.aviso!,
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontSize: 16,
                    color: const Color(0xFF7A4A00),
                  ),
                ),
              ),
            if (!vm.cargando && vm.porVencer.isNotEmpty)
              _porVencer(vm.porVencer),
            if (!vm.cargando)
              for (final s in vm.sugerencias) _tarjeta(context, s),
          ],
        ),
      ),
    );
  }

  Widget _porVencer(List<InsumoDisponible> insumos) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEBEE),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFC62828)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Por vencer pronto',
            style: GoogleFonts.atkinsonHyperlegible(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: const Color(0xFFC62828),
            ),
          ),
          const SizedBox(height: 4),
          for (final i in insumos.take(6))
            Text(
              '• ${i.nombre}: ${_num(i.cantidad)} ${i.unidad}, vence '
              '${MotorReglasMenu.enDias(i.diasParaVencer!)}',
              style: GoogleFonts.atkinsonHyperlegible(fontSize: 16),
            ),
        ],
      ),
    );
  }

  static String _num(double v) =>
      v.toStringAsFixed(v % 1 == 0 ? 0 : 1).replaceAll('.', ',');

  Widget _tarjeta(BuildContext context, SugerenciaMenu s) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.pop(context, s),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.plato,
                      style: GoogleFonts.atkinsonHyperlegible(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                        color: _verde,
                      ),
                    ),
                  ),
                  Chip(
                    label: Text(
                      s.origen == OrigenSugerencia.ia ? 'IA' : 'Reglas',
                      style: const TextStyle(fontSize: 14),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              if (s.motivo.isNotEmpty)
                Text(
                  s.motivo,
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFFB26A00),
                  ),
                ),
              const SizedBox(height: 6),
              Text(
                'Insumos: ${s.insumos.join(', ')}',
                style: GoogleFonts.atkinsonHyperlegible(fontSize: 16),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'Usar este plato ›',
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: _verde,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
