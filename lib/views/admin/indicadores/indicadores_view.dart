import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/data/reportes/reporte_pdf.dart';
import 'package:alimentaperu_app/viewmodels/indicadores_viewmodel.dart';

/// Indicadores de la matriz de operacionalización (preprueba y posprueba).
class IndicadoresView extends StatefulWidget {
  const IndicadoresView({super.key});

  @override
  State<IndicadoresView> createState() => _IndicadoresViewState();
}

class _IndicadoresViewState extends State<IndicadoresView> {
  static const _verde = Color(0xFF1A4D2E);
  static final _f = DateFormat('dd/MM/yyyy');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<IndicadoresViewModel>().calcular();
    });
  }

  TextStyle _t(double s, {bool bold = false, Color? color}) =>
      GoogleFonts.atkinsonHyperlegible(
        fontSize: s,
        fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        color: color,
      );

  Future<DateTimeRange?> _elegir(DateTimeRange? inicial, String ayuda) =>
      showDateRangePicker(
        context: context,
        helpText: ayuda,
        saveText: 'Listo',
        initialDateRange: inicial,
        firstDate: DateTime(2024),
        lastDate: DateTime.now(),
      );

  Future<void> _exportar() async {
    final vm = context.read<IndicadoresViewModel>();
    final archivo = await vm.exportarPdf();
    if (archivo == null) return;
    await Printing.sharePdf(bytes: archivo.bytes, filename: archivo.nombre);
  }

  String _rango(DateTimeRange? r) =>
      r == null ? 'Sin elegir' : '${_f.format(r.start)} – ${_f.format(r.end)}';

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<IndicadoresViewModel>();
    final post = vm.resultadoPost;
    final filas = post == null
        ? const <List<String>>[]
        : ReportePdf.filasIndicadores(post, pre: vm.resultadoPre);

    return Scaffold(
      backgroundColor: const Color(0xFFF0F4F1),
      appBar: AppBar(
        backgroundColor: _verde,
        foregroundColor: Colors.white,
        title: Text('Indicadores', style: _t(20, bold: true)),
        actions: [
          IconButton(
            tooltip: 'Exportar PDF',
            onPressed: post == null || vm.cargando ? null : _exportar,
            icon: const Icon(Icons.picture_as_pdf),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: Colors.white,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.history),
                  title: Text('Preprueba (antes de la app)', style: _t(16)),
                  subtitle: Text(_rango(vm.pre), style: _t(15)),
                  trailing: vm.pre == null
                      ? null
                      : IconButton(
                          tooltip: 'Quitar',
                          icon: const Icon(Icons.close),
                          onPressed: () => vm.fijarPeriodos(post: vm.post),
                        ),
                  onTap: () async {
                    final r = await _elegir(vm.pre, 'Periodo de preprueba');
                    if (r != null) vm.fijarPeriodos(pre: r, post: vm.post);
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.today),
                  title: Text('Posprueba (con la app)', style: _t(16)),
                  subtitle: Text(_rango(vm.post), style: _t(15)),
                  onTap: () async {
                    final r = await _elegir(vm.post, 'Periodo de posprueba');
                    if (r != null) vm.fijarPeriodos(pre: vm.pre, post: r);
                  },
                ),
              ],
            ),
          ),
          if (vm.cargando)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (vm.error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(vm.error!, style: _t(16, color: Colors.red.shade700)),
            ),
          if (!vm.cargando)
            for (final f in filas)
              Card(
                color: Colors.white,
                margin: const EdgeInsets.only(top: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(f[0], style: _t(13, bold: true, color: _verde)),
                      Text(f[1], style: _t(17, bold: true)),
                      const SizedBox(height: 6),
                      if (vm.resultadoPre != null)
                        Text('Pre: ${f[2]}', style: _t(15)),
                      Text(
                        '${vm.resultadoPre != null ? 'Post: ' : ''}${f[3]}',
                        style: _t(15),
                      ),
                    ],
                  ),
                ),
              ),
          const SizedBox(height: 16),
          Text(
            'Los indicadores se calculan con los registros de la app en cada '
            'periodo. El RMSE y el R² "de prueba" vienen del entrenamiento '
            '(ml/entrenar.py); los otros comparan la predicción de cada día '
            'con el consumo real registrado.',
            style: _t(14, color: Colors.grey[700]),
          ),
        ],
      ),
    );
  }
}
