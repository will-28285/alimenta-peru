import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/data/catalogo_insumos.dart';
import 'package:alimentaperu_app/data/models/salida_model.dart';
import 'package:alimentaperu_app/data/services/inventario_service.dart';
import 'package:alimentaperu_app/viewmodels/inventario_viewmodel.dart';
import 'package:alimentaperu_app/views/admin/inventario/registro_salida_view.dart';

/// RF-03: salidas que no son del menú (merma, transferencia, ajuste).
class SalidaExtraordinariaView extends StatefulWidget {
  const SalidaExtraordinariaView({super.key});

  @override
  State<SalidaExtraordinariaView> createState() =>
      _SalidaExtraordinariaViewState();
}

class _SalidaExtraordinariaViewState extends State<SalidaExtraordinariaView> {
  final _cantidadCtrl = TextEditingController();
  final _motivoCtrl = TextEditingController();
  String? _categoria;
  String? _producto;
  String _unidad = 'kg';
  String? _tipo;
  String? _causa;

  static const _darkRed = Color(0xFF1A4D2E);
  static const _bgColor = Color(0xFFF0F4F1);
  static const _textDark = Color(0xFF1C3326);

  static const _tipos = {
    TipoSalida.merma: (
      'Merma',
      'Producto vencido o malogrado',
      Icons.delete_outline,
    ),
    TipoSalida.transferencia: (
      'Transferencia',
      'Enviado a otro comedor',
      Icons.local_shipping_outlined,
    ),
    TipoSalida.ajuste: ('Ajuste', 'Corrección del conteo', Icons.tune),
  };

  @override
  void dispose() {
    _cantidadCtrl.dispose();
    _motivoCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirmar() async {
    final vm = context.read<InventarioViewModel>();
    final cantidad = double.tryParse(_cantidadCtrl.text);
    final invalido = vm.validarSalida(
      producto: _producto,
      cantidad: cantidad,
      unidad: _unidad,
      tipo: _tipo,
      motivo: _motivoCtrl.text,
      causa: _causa,
    );
    if (invalido != null) {
      _notificar(invalido, Colors.orange.shade800);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          '¿Registrar salida?',
          style: GoogleFonts.atkinsonHyperlegible(
            fontWeight: FontWeight.bold,
            fontSize: 22,
          ),
        ),
        content: Text(
          'Se descontarán ${_cantidadCtrl.text} $_unidad de '
          '${_producto ?? '—'}, empezando por el lote que vence antes.',
          style: GoogleFonts.atkinsonHyperlegible(fontSize: 17),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'Cancelar',
              style: GoogleFonts.atkinsonHyperlegible(fontSize: 17),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _darkRed,
              foregroundColor: Colors.white,
              minimumSize: const Size(120, 48),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'Sí, registrar',
              style: GoogleFonts.atkinsonHyperlegible(fontSize: 17),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    final error = await vm.registrarSalidaExtraordinaria(
      producto: _producto,
      cantidad: cantidad,
      unidad: _unidad,
      tipo: _tipo,
      motivo: _motivoCtrl.text,
      causa: _causa,
    );
    if (!mounted) return;
    _notificar(
      error ?? 'Salida registrada',
      error == null ? const Color(0xFF2E7D52) : Colors.orange.shade800,
    );
    if (error == null) {
      setState(() {
        _cantidadCtrl.clear();
        _motivoCtrl.clear();
        _categoria = null;
        _producto = null;
        _tipo = null;
        _causa = null;
      });
    }
  }

  void _notificar(String msg, Color color) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            msg,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final guardando = context.watch<InventarioViewModel>().guardando;

    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        backgroundColor: _darkRed,
        foregroundColor: Colors.white,
        title: Text(
          'Salida extraordinaria',
          style: GoogleFonts.atkinsonHyperlegible(
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Ver mermas registradas',
            icon: const Icon(Icons.history),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const RegistroSalidaView(verMermas: true),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        // Arrastrar la lista cierra el teclado; el margen inferior evita que
        // la barra del teclado tape el botón.
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 120),
        children: [
          _label('TIPO DE SALIDA'),
          for (final e in _tipos.entries) _opcionTipo(e.key, e.value),
          if (_tipo == TipoSalida.merma) ...[
            const SizedBox(height: 8),
            _label('CAUSA DE LA MERMA'),
            DropdownButtonFormField<String>(
              key: ValueKey('causa-$_causa'),
              initialValue: _causa,
              isExpanded: true,
              hint: Text(
                'Elige la causa',
                style: GoogleFonts.atkinsonHyperlegible(fontSize: 17),
              ),
              decoration: _decoracion(),
              items: [
                for (final c in CausaMerma.todas)
                  DropdownMenuItem(
                    value: c,
                    child: Text(
                      CausaMerma.etiqueta(c),
                      style: GoogleFonts.atkinsonHyperlegible(fontSize: 17),
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _causa = v),
            ),
          ],
          const SizedBox(height: 16),
          _label('CATEGORÍA'),
          _dropdown(_categoria, CatalogoInsumos.categorias, (v) {
            setState(() {
              _categoria = v;
              _producto = null;
            });
          }),
          if (_categoria != null) ...[
            const SizedBox(height: 16),
            _label('INSUMO'),
            _dropdown(
              _producto,
              CatalogoInsumos.porCategoria[_categoria!]!,
              (v) => setState(() => _producto = v),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label('CANTIDAD'),
                    TextField(
                      controller: _cantidadCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'^\d+\.?\d{0,2}'),
                        ),
                      ],
                      style: GoogleFonts.atkinsonHyperlegible(fontSize: 18),
                      decoration: _decoracion(),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label('UNIDAD'),
                    _dropdown(
                      _unidad,
                      CatalogoInsumos.unidades,
                      (v) => setState(() => _unidad = v!),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _label('MOTIVO'),
          TextField(
            controller: _motivoCtrl,
            maxLines: 2,
            textCapitalization: TextCapitalization.sentences,
            style: GoogleFonts.atkinsonHyperlegible(fontSize: 17),
            decoration: _decoracion(
              hint: 'Ej.: arroz con gorgojo, préstamo al comedor vecino',
            ),
          ),
          const SizedBox(height: 28),
          SizedBox(
            height: 58,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _darkRed,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              onPressed: guardando ? null : _confirmar,
              child: guardando
                  ? const CircularProgressIndicator(color: Colors.white)
                  : Text(
                      'Registrar salida',
                      style: GoogleFonts.atkinsonHyperlegible(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _opcionTipo(String tipo, (String, String, IconData) info) {
    final seleccionado = _tipo == tipo;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: seleccionado ? _darkRed : Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => _tipo = tipo),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(
                  info.$3,
                  size: 28,
                  color: seleccionado ? Colors.white : _darkRed,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        info.$1,
                        style: GoogleFonts.atkinsonHyperlegible(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: seleccionado ? Colors.white : _textDark,
                        ),
                      ),
                      Text(
                        info.$2,
                        style: GoogleFonts.atkinsonHyperlegible(
                          fontSize: 15,
                          color: seleccionado
                              ? Colors.white.withValues(alpha: 0.9)
                              : Colors.grey[700],
                        ),
                      ),
                    ],
                  ),
                ),
                if (seleccionado)
                  const Icon(Icons.check_circle, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      t,
      style: GoogleFonts.atkinsonHyperlegible(
        fontSize: 14,
        fontWeight: FontWeight.bold,
        letterSpacing: 1,
        color: _darkRed,
      ),
    ),
  );

  InputDecoration _decoracion({String? hint}) => InputDecoration(
    hintText: hint,
    hintStyle: GoogleFonts.atkinsonHyperlegible(fontSize: 15),
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 16),
  );

  Widget _dropdown(
    String? valor,
    List<String> opciones,
    ValueChanged<String?> onChanged,
  ) {
    return DropdownButtonFormField<String>(
      key: ValueKey('${opciones.first}-$valor'),
      initialValue: valor,
      isExpanded: true,
      hint: Text(
        'Elige una opción',
        style: GoogleFonts.atkinsonHyperlegible(fontSize: 17),
      ),
      decoration: _decoracion(),
      items: [
        for (final o in opciones)
          DropdownMenuItem(
            value: o,
            child: Text(
              o,
              style: GoogleFonts.atkinsonHyperlegible(fontSize: 17),
            ),
          ),
      ],
      onChanged: onChanged,
    );
  }
}
