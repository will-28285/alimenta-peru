import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/data/catalogo_insumos.dart';
import 'package:alimentaperu_app/data/models/conteo_model.dart';
import 'package:alimentaperu_app/viewmodels/conteo_fisico_viewmodel.dart';

/// Conteo físico del almacén: compara lo contado con lo que dice la app
/// (indicador de exactitud del control de inventario). Funciona sin conexión.
class ConteoFisicoView extends StatefulWidget {
  const ConteoFisicoView({super.key});

  @override
  State<ConteoFisicoView> createState() => _ConteoFisicoViewState();
}

class _ConteoFisicoViewState extends State<ConteoFisicoView> {
  static const _verde = Color(0xFF1A4D2E);
  static const _fondo = Color(0xFFF0F4F1);

  final _fisicoCtrl = TextEditingController();
  String? _categoria;
  String? _producto;
  String _unidad = 'kg';
  bool _ajustar = true;
  double? _digital;
  late Future<List<ConteoModel>> _historial;

  @override
  void initState() {
    super.initState();
    _historial = context.read<ConteoFisicoViewModel>().historial();
  }

  @override
  void dispose() {
    _fisicoCtrl.dispose();
    super.dispose();
  }

  Future<void> _actualizarDigital() async {
    if (_producto == null) return;
    final d = await context.read<ConteoFisicoViewModel>().stockDigital(
      _producto!,
      _unidad,
    );
    if (mounted) setState(() => _digital = d);
  }

  Future<void> _guardar() async {
    final vm = context.read<ConteoFisicoViewModel>();
    try {
      final c = await vm.registrar(
        producto: _producto,
        unidad: _unidad,
        fisico: double.tryParse(_fisicoCtrl.text.replaceAll(',', '.')),
        ajustar: _ajustar,
      );
      if (!mounted) return;
      final dif = c.diferencia;
      _avisar(
        dif.abs() < 1e-9
            ? 'Conteo guardado: coincide con la app'
            : 'Conteo guardado: diferencia de '
                  '${dif > 0 ? '+' : ''}${_n(dif)} ${c.unidad} '
                  '(${_n(c.errorPorcentual)} %)',
        const Color(0xFF2E7D52),
      );
      setState(() {
        _fisicoCtrl.clear();
        _historial = vm.historial();
      });
      await _actualizarDigital();
    } on ArgumentError catch (e) {
      _avisar('${e.message}', Colors.orange.shade800);
    } catch (_) {
      _avisar('No se pudo guardar. Intenta de nuevo.', Colors.red.shade700);
    }
  }

  void _avisar(String msg, Color color) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg, style: const TextStyle(fontSize: 16)),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  static String _n(double v) =>
      v.toStringAsFixed(v % 1 == 0 ? 0 : 1).replaceAll('.', ',');

  TextStyle _t(double size, {bool bold = false, Color? color}) =>
      GoogleFonts.atkinsonHyperlegible(
        fontSize: size,
        fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        color: color,
      );

  InputDecoration get _deco => InputDecoration(
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
  );

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8, top: 16),
    child: Text(t, style: _t(14, bold: true, color: _verde)),
  );

  Widget _dropdown(
    String? valor,
    List<String> opciones,
    ValueChanged<String?> onChanged,
  ) => DropdownButtonFormField<String>(
    key: ValueKey('${opciones.first}-$valor'),
    initialValue: valor,
    isExpanded: true,
    hint: Text('Elige una opción', style: _t(17)),
    decoration: _deco,
    items: [
      for (final o in opciones)
        DropdownMenuItem(
          value: o,
          child: Text(o, style: _t(17)),
        ),
    ],
    onChanged: onChanged,
  );

  @override
  Widget build(BuildContext context) {
    final guardando = context.watch<ConteoFisicoViewModel>().guardando;
    return Scaffold(
      backgroundColor: _fondo,
      appBar: AppBar(
        backgroundColor: _verde,
        foregroundColor: Colors.white,
        title: Text('Conteo físico', style: _t(20, bold: true)),
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
        children: [
          Text(
            'Cuenta lo que hay en el almacén y escríbelo. La app lo compara '
            'con lo que tiene registrado.',
            style: _t(16, color: const Color(0xFF4F6F5E)),
          ),
          _label('CATEGORÍA'),
          _dropdown(_categoria, CatalogoInsumos.categorias, (v) {
            setState(() {
              _categoria = v;
              _producto = null;
              _digital = null;
            });
          }),
          if (_categoria != null) ...[
            _label('INSUMO'),
            _dropdown(_producto, CatalogoInsumos.porCategoria[_categoria!]!, (
              v,
            ) {
              setState(() => _producto = v);
              _actualizarDigital();
            }),
          ],
          _label('UNIDAD'),
          _dropdown(_unidad, CatalogoInsumos.unidades, (v) {
            setState(() => _unidad = v!);
            _actualizarDigital();
          }),
          if (_digital != null)
            Container(
              margin: const EdgeInsets.only(top: 16),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFE8F5E9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'La app registra ${_n(_digital!)} $_unidad de $_producto',
                style: _t(17, bold: true, color: _verde),
              ),
            ),
          _label('CANTIDAD CONTADA'),
          TextField(
            controller: _fisicoCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d+[.,]?\d{0,2}')),
            ],
            style: _t(18),
            decoration: _deco,
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            value: _ajustar,
            onChanged: (v) => setState(() => _ajustar = v),
            activeThumbColor: _verde,
            contentPadding: EdgeInsets.zero,
            title: Text('Corregir el stock si falta producto', style: _t(17)),
            subtitle: Text(
              'Registra una salida de ajuste por la diferencia',
              style: _t(14, color: Colors.grey[700]),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 56,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _verde,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              onPressed: guardando ? null : _guardar,
              child: guardando
                  ? const CircularProgressIndicator(color: Colors.white)
                  : Text('Guardar conteo', style: _t(18, bold: true)),
            ),
          ),
          const SizedBox(height: 28),
          Text('ÚLTIMOS CONTEOS', style: _t(14, bold: true, color: _verde)),
          const SizedBox(height: 8),
          FutureBuilder<List<ConteoModel>>(
            future: _historial,
            builder: (context, snap) {
              final lista = snap.data ?? const [];
              if (lista.isEmpty) {
                return Text('Aún no hay conteos.', style: _t(16));
              }
              return Column(
                children: [
                  for (final c in lista.take(15))
                    Card(
                      color: Colors.white,
                      child: ListTile(
                        title: Text(
                          '${c.producto} · ${DateFormat('dd/MM HH:mm').format(c.fecha)}',
                          style: _t(16, bold: true),
                        ),
                        subtitle: Text(
                          'Contado ${_n(c.fisico)} · App ${_n(c.digital)} '
                          '${c.unidad}${c.ajustado ? ' · ajustado' : ''}',
                          style: _t(15),
                        ),
                        trailing: Text(
                          '${_n(c.errorPorcentual)} %',
                          style: _t(
                            17,
                            bold: true,
                            color: c.errorPorcentual < 5
                                ? const Color(0xFF2E7D32)
                                : const Color(0xFFC62828),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
