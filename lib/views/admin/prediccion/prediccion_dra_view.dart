import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:alimentaperu_app/data/algorithm/dra_calculator.dart';
import 'package:alimentaperu_app/data/algorithm/proyeccion_dra.dart';
import 'package:alimentaperu_app/data/ml/predictor_consumo.dart';
import 'package:alimentaperu_app/data/models/alerta_model.dart';
import 'package:alimentaperu_app/data/roles.dart';
import 'package:alimentaperu_app/viewmodels/login_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/prediccion_dra_viewmodel.dart';

class PrediccionDraView extends StatefulWidget {
  const PrediccionDraView({super.key});

  @override
  State<PrediccionDraView> createState() => _PrediccionDraViewState();
}

class _PrediccionDraViewState extends State<PrediccionDraView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<PrediccionDraViewModel>().cargar();
    });
  }

  @override
  Widget build(BuildContext context) {
    const darkGreen = Color(0xFF1A4D2E);
    const bg = Color(0xFFF0F4F1);
    final vm = context.watch<PrediccionDraViewModel>();

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: darkGreen,
        foregroundColor: Colors.white,
        title: Text(
          'Predicción DRA',
          style: GoogleFonts.atkinsonHyperlegible(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            onPressed: vm.loading ? null : vm.cargar,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: vm.loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (vm.error != null)
                  _aviso(vm.error!, _estilos[NivelRiesgo.critico]!),
                if (vm.criticos.any((p) => p.agotado))
                  _aviso(
                    _sinStock(vm.criticos.where((p) => p.agotado).length),
                    _estilos[NivelRiesgo.critico]!,
                  ),
                if (vm.criticos.any((p) => !p.agotado))
                  _aviso(
                    'Reponer ya: '
                    '${_insumos(vm.criticos.where((p) => !p.agotado).length)} '
                    'menos de 48 h más el tiempo de reposición',
                    _estilos[NivelRiesgo.critico]!,
                  ),
                if (vm.medios.isNotEmpty)
                  _aviso(
                    'Riesgo medio: ${_insumos(vm.medios.length)} '
                    'para menos de 7 días',
                    _estilos[NivelRiesgo.medio]!,
                  ),
                Text(
                  'DRA efectivo: días hasta agotar el stock con el consumo '
                  'proyectado (${_metodo(vm.metodo)}), sin contar lo que '
                  'vencerá antes de usarse.',
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontSize: 15,
                    color: const Color(0xFF4F6F5E),
                  ),
                ),
                if (vm.metricasModelo['rmse'] != null)
                  Text(
                    'Modelo: RMSE ${_num(vm.metricasModelo['rmse']!.toDouble())}'
                    ' · R² ${_num(vm.metricasModelo['r2']?.toDouble() ?? 0)}'
                    '${(vm.metricasModelo['fraccion_simulada'] ?? 0) > 0 ? ' · prueba piloto con datos simulados' : ''}',
                    style: GoogleFonts.atkinsonHyperlegible(
                      fontSize: 14,
                      color: const Color(0xFF4F6F5E),
                    ),
                  ),
                const SizedBox(height: 12),
                if (vm.proyecciones.isEmpty && vm.error == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: Text(
                      'No hay datos de inventario o consumo',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.atkinsonHyperlegible(
                        fontSize: 17,
                        color: Colors.grey[700],
                      ),
                    ),
                  ),
                for (final p in vm.proyecciones)
                  _tarjeta(
                    p,
                    vm.alertaDe(p),
                    esAdmin: context.watch<LoginViewModel>().rol == Roles.admin,
                  ),
              ],
            ),
    );
  }

  static const _estilos = {
    NivelRiesgo.critico: (
      'RIESGO CRÍTICO',
      Color(0xFFC62828),
      Color(0xFFFFEBEE),
      Icons.error_rounded,
    ),
    NivelRiesgo.medio: (
      'RIESGO MEDIO',
      Color(0xFFB26A00),
      Color(0xFFFFF4E0),
      Icons.warning_amber_rounded,
    ),
    NivelRiesgo.optimo: (
      'ÓPTIMO',
      Color(0xFF2E7D32),
      Color(0xFFE8F5E9),
      Icons.check_circle_rounded,
    ),
  };

  static String _fechaAlerta(AlertaModel a) =>
      a.fecha == null ? '' : DateFormat('dd/MM HH:mm').format(a.fecha!);

  static String _insumos(int n) =>
      n == 1 ? '1 insumo alcanza' : '$n insumos alcanzan';

  static String _num(double v) =>
      v.toStringAsFixed(v % 1 == 0 ? 0 : 1).replaceAll('.', ',');

  static String _metodo(String m) => switch (m) {
    Metodo.randomForest => 'Random Forest',
    Metodo.ewma => 'promedio exponencial',
    _ => 'sin datos',
  };

  static String _sinStock(int n) => n == 1
      ? 'Sin stock: 1 insumo se acabó. Reponer de inmediato'
      : 'Sin stock: $n insumos se acabaron. Reponer de inmediato';

  static String _tiempo(ProyeccionDra p) {
    final h = p.horasRestantes;
    if (p.agotado) return 'Sin stock: reponer de inmediato';
    if (p.consumoDiario <= 0) return 'Sin consumo reciente';
    if (h == null) return 'Alcanza para más de 60 días';
    final cuando = DateFormat('dd/MM HH:mm').format(p.fechaAgotamiento!);
    if (h < 72) return 'Se agota en ${h.round()} horas ($cuando)';
    return 'Alcanza para ${_num(h / 24)} días ($cuando)';
  }

  /// Tiempo de reposición: cuántas horas tarda el comedor en conseguir el
  /// insumo (comprarlo o recibir la donación). La alerta crítica se adelanta
  /// en ese tiempo, para que el insumo llegue antes de que se acabe.
  Future<void> _editarReposicion(ProyeccionDra p) async {
    // umbral = 48 h + reposición + 1 h de detección + margen por variación.
    final actual = (p.umbralHoras - 48 - 1 - p.margenHoras)
        .clamp(0, 720)
        .roundToDouble();
    final ctrl = TextEditingController(text: actual.toStringAsFixed(0));
    final horas = await showDialog<double>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setDialog) {
          final valor = double.tryParse(ctrl.text.trim());
          final valido = valor != null && valor >= 0 && valor <= 720;
          return AlertDialog(
            title: Text('Tiempo de reposición: ${p.producto}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '¿Cuántas horas tardan en conseguir este insumo '
                    '(comprarlo o recibir la donación)?\n\n'
                    'La alerta se adelanta ese tiempo además de las 48 h, '
                    'para que el insumo llegue antes de que se acabe.',
                    style: TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (h, t) in const [
                        (12, '12 h'),
                        (24, '1 día'),
                        (48, '2 días'),
                        (72, '3 días'),
                      ])
                        ChoiceChip(
                          label: Text(t, style: const TextStyle(fontSize: 16)),
                          selected: valor == h,
                          onSelected: (_) => setDialog(() => ctrl.text = '$h'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: ctrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setDialog(() {}),
                    decoration: InputDecoration(
                      labelText: 'Horas',
                      suffixText: 'h',
                      errorText: valido ? null : 'Escribe entre 0 y 720 horas',
                    ),
                  ),
                  if (valido) ...[
                    const SizedBox(height: 10),
                    Text(
                      'La alerta saldrá cuando quede para unas '
                      '${(48 + valor + 1 + p.margenHoras).round()} horas.',
                      style: const TextStyle(fontSize: 15),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: valido ? () => Navigator.pop(c, valor) : null,
                child: const Text('Guardar'),
              ),
            ],
          );
        },
      ),
    );
    ctrl.dispose();
    if (horas == null || !mounted) return;
    await context.read<PrediccionDraViewModel>().guardarReposicion(
      p.producto,
      horas,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Guardado: ${p.producto} tarda ${horas.round()} h en reponerse.',
        ),
      ),
    );
  }

  Widget _aviso(String texto, (String, Color, Color, IconData) estilo) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: estilo.$3,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: estilo.$2, width: 1.5),
      ),
      child: Row(
        children: [
          Icon(estilo.$4, color: estilo.$2, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              texto,
              style: GoogleFonts.atkinsonHyperlegible(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: estilo.$2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tarjeta(
    ProyeccionDra item,
    AlertaModel? alerta, {
    required bool esAdmin,
  }) {
    final estilo = _estilos[item.nivel]!;
    final dias = _tiempo(item);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border(left: BorderSide(color: estilo.$2, width: 6)),
      ),
      child: Row(
        children: [
          Icon(estilo.$4, color: estilo.$2, size: 32),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  estilo.$1,
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: estilo.$2,
                  ),
                ),
                Text(
                  item.producto,
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF1C3326),
                  ),
                ),
                Text(
                  dias,
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: estilo.$2,
                  ),
                ),
                Text(
                  'Stock ${_num(item.stockActual)} ${item.unidad}'
                  '${item.consumoDiario > 0 ? ' · Usará ${_num(item.consumoDiario)} ${item.unidad}/día' : ''}',
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontSize: 15,
                    color: Colors.grey[700],
                  ),
                ),
                if (item.perdidaPorVencimiento > 0)
                  Text(
                    'Vencerán ${_num(item.perdidaPorVencimiento)} '
                    '${item.unidad} antes de usarse',
                    style: GoogleFonts.atkinsonHyperlegible(
                      fontSize: 15,
                      color: const Color(0xFFB26A00),
                    ),
                  ),
                if (alerta != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          alerta.estado == EstadoAlerta.reconocida
                              ? 'En gestión'
                              : 'Alerta desde ${_fechaAlerta(alerta)}',
                          style: GoogleFonts.atkinsonHyperlegible(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: estilo.$2,
                          ),
                        ),
                        if (alerta.estado == EstadoAlerta.activa)
                          OutlinedButton(
                            onPressed: () => context
                                .read<PrediccionDraViewModel>()
                                .reconocer(item),
                            child: const Text('Ya lo estoy gestionando'),
                          ),
                      ],
                    ),
                  ),
                if (esAdmin)
                  TextButton.icon(
                    onPressed: () => _editarReposicion(item),
                    icon: const Icon(Icons.schedule, size: 18),
                    label: const Text('Tiempo de reposición'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
