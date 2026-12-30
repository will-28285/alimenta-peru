import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/data/models/encuesta_tam.dart';
import 'package:alimentaperu_app/viewmodels/encuesta_tam_viewmodel.dart';

/// Cuestionario TAM (escala Likert 1–5) sobre el uso de la app.
class EncuestaTamView extends StatefulWidget {
  const EncuestaTamView({super.key});

  @override
  State<EncuestaTamView> createState() => _EncuestaTamViewState();
}

class _EncuestaTamViewState extends State<EncuestaTamView> {
  static const _verde = Color(0xFF1A4D2E);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<EncuestaTamViewModel>().cargar();
    });
  }

  TextStyle _t(double s, {bool bold = false, Color? color}) =>
      GoogleFonts.atkinsonHyperlegible(
        fontSize: s,
        fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        color: color,
      );

  Future<void> _enviar() async {
    final vm = context.read<EncuestaTamViewModel>();
    final error = await vm.enviar();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error ?? '¡Gracias! Tu opinión quedó guardada.',
          style: const TextStyle(fontSize: 16),
        ),
        backgroundColor: error == null
            ? const Color(0xFF2E7D52)
            : Colors.orange.shade800,
      ),
    );
    if (error == null) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<EncuestaTamViewModel>();
    return Scaffold(
      backgroundColor: const Color(0xFFF0F4F1),
      appBar: AppBar(
        backgroundColor: _verde,
        foregroundColor: Colors.white,
        title: Text('Tu opinión sobre la app', style: _t(20, bold: true)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
        children: [
          Text(
            'Marca qué tan de acuerdo estás con cada frase. '
            '1 = totalmente en desacuerdo · 5 = totalmente de acuerdo.',
            style: _t(16),
          ),
          if (vm.yaRespondio)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Ya respondiste este mes. Si respondes de nuevo, se '
                'reemplaza tu respuesta anterior.',
                style: _t(15, color: _verde, bold: true),
              ),
            ),
          for (final c in Tam.constructos.entries) ...[
            const SizedBox(height: 20),
            Text(
              c.value.toUpperCase(),
              style: _t(14, bold: true, color: _verde),
            ),
            for (final p in Tam.preguntas.where((p) => p.constructo == c.key))
              Card(
                color: Colors.white,
                margin: const EdgeInsets.only(top: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.texto, style: _t(17)),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          for (var v = 1; v <= 5; v++)
                            Semantics(
                              label: '$v: ${Tam.escala[v]}',
                              selected: vm.respuestas[p.id] == v,
                              child: ChoiceChip(
                                label: Text('$v', style: _t(18, bold: true)),
                                selected: vm.respuestas[p.id] == v,
                                selectedColor: const Color(0xFFA5D6A7),
                                onSelected: (_) => vm.responder(p.id, v),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
          const SizedBox(height: 24),
          SizedBox(
            height: 56,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _verde,
                foregroundColor: Colors.white,
              ),
              onPressed: vm.guardando ? null : _enviar,
              child: vm.guardando
                  ? const CircularProgressIndicator(color: Colors.white)
                  : Text('Enviar', style: _t(18, bold: true)),
            ),
          ),
        ],
      ),
    );
  }
}
