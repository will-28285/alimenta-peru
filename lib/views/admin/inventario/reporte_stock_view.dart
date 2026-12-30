import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/data/formato.dart';
import 'package:alimentaperu_app/data/algorithm/semaforo_vencimiento.dart';
import 'package:alimentaperu_app/data/catalogo_insumos.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';
import 'package:alimentaperu_app/viewmodels/inventario_viewmodel.dart';

/// Consulta del inventario: todos los productos que hay (también los que no
/// están en el catálogo), con su total y su vencimiento más cercano. Al
/// tocar uno se ven sus lotes, del que vence antes al que vence después.
class ReporteStockView extends StatefulWidget {
  const ReporteStockView({super.key});
  @override
  State<ReporteStockView> createState() => _ReporteStockViewState();
}

/// Resumen de un producto para la lista.
class _Producto {
  _Producto(this.nombre, this.categoria);
  final String nombre;
  final String categoria;
  final totales = <String, double>{};
  final lotes = <LoteModel>[];
  DateTime? vencePrimero;

  bool get agotado => totales.values.every((t) => t <= 0);

  /// "12 kg" o "12 kg + 2 sacos"; un agotado muestra "0 kg".
  String get total {
    final conStock = [
      for (final e in totales.entries)
        if (e.value > 0) Formato.conUnidad(e.value, e.key),
    ];
    return conStock.isEmpty
        ? Formato.conUnidad(0, totales.keys.first)
        : conStock.join(' + ');
  }
}

class _ReporteStockViewState extends State<ReporteStockView> {
  // Una sola fuente de datos para la lista y el detalle.
  late final _lotes = context.read<InventarioViewModel>().todosLosLotes();
  final _buscarCtrl = TextEditingController();
  String _buscar = '';
  String? _categoria;
  String? _seleccionado;

  final Color darkGreen = const Color(0xFF1A4D2E);
  final Color bgColor = const Color(0xFFF0F4F1);

  static const _rojo = Color(0xFFC62828);

  @override
  void initState() {
    super.initState();
    // Arregla en la nube los nombres mal escritos, sin avisos: en pantalla
    // ya se ven corregidos. Sin conexión no hace nada.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<InventarioViewModel>().corregirNombres(),
    );
  }

  @override
  void dispose() {
    _buscarCtrl.dispose();
    super.dispose();
  }

  /// Agrupa los lotes por producto, con el nombre corregido.
  static List<_Producto> _agrupar(List<LoteModel> lotes) {
    final porNombre = <String, _Producto>{};
    for (final l in lotes) {
      final nombre = CatalogoInsumos.normalizar(l.nombre);
      if (nombre.isEmpty) continue;
      final p = porNombre.putIfAbsent(
        nombre,
        () => _Producto(nombre, CatalogoInsumos.categoriaDe(nombre)),
      );
      final unidad = l.unidad.trim();
      p.totales[unidad] =
          (p.totales[unidad] ?? 0) + (l.disponible ? l.cantidad : 0);
      if (l.disponible) {
        p.lotes.add(l);
        final fv = l.fechaVencimiento;
        if (fv != null &&
            (p.vencePrimero == null || fv.isBefore(p.vencePrimero!))) {
          p.vencePrimero = fv;
        }
      }
    }
    return porNombre.values.toList()..sort(
      (a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _seleccionado == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _seleccionado = null);
      },
      child: Scaffold(
        backgroundColor: bgColor,
        body: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: StreamBuilder<List<LoteModel>>(
                stream: _lotes,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return _mensaje(
                      'No se pudo cargar el inventario',
                      Icons.cloud_off,
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final productos = _agrupar(snapshot.data!);
                  final elegido = productos
                      .where((p) => p.nombre == _seleccionado)
                      .firstOrNull;
                  return elegido != null
                      ? _buildDetalle(elegido)
                      : _buildLista(productos);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() => Container(
    width: double.infinity,
    padding: const EdgeInsets.only(top: 60, bottom: 30, left: 22, right: 22),
    decoration: BoxDecoration(
      color: darkGreen,
      borderRadius: const BorderRadius.only(
        bottomLeft: Radius.circular(40),
        bottomRight: Radius.circular(40),
      ),
    ),
    child: Row(
      children: [
        IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.white),
          onPressed: () => _seleccionado == null
              ? Navigator.pop(context)
              : setState(() => _seleccionado = null),
        ),
        Expanded(
          child: Text(
            _seleccionado ?? 'Inventario de productos',
            textAlign: TextAlign.center,
            style: GoogleFonts.atkinsonHyperlegible(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 20,
            ),
          ),
        ),
        const SizedBox(width: 40),
      ],
    ),
  );

  Widget _buildLista(List<_Producto> todos) {
    final texto = _buscar.trim().toLowerCase();
    final categorias = [
      ...CatalogoInsumos.categorias,
      if (todos.any((p) => p.categoria == CatalogoInsumos.otros))
        CatalogoInsumos.otros,
    ];
    final visibles = todos
        .where((p) => _categoria == null || p.categoria == _categoria)
        .where((p) => texto.isEmpty || p.nombre.toLowerCase().contains(texto))
        .toList();
    final agotados = todos.where((p) => p.agotado).length;

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      children: [
        TextField(
          controller: _buscarCtrl,
          onChanged: (v) => setState(() => _buscar = v),
          style: GoogleFonts.atkinsonHyperlegible(fontSize: 17),
          decoration: const InputDecoration(
            hintText: 'Buscar producto',
            prefixIcon: Icon(Icons.search),
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final c in [null, ...categorias])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(
                      c ?? 'Todos',
                      style: GoogleFonts.atkinsonHyperlegible(fontSize: 16),
                    ),
                    selected: _categoria == c,
                    onSelected: (_) => setState(() => _categoria = c),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          '${todos.length} productos'
          '${agotados > 0 ? ' · $agotados sin stock' : ''}',
          style: GoogleFonts.atkinsonHyperlegible(
            fontSize: 15,
            color: Colors.grey[700],
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        if (visibles.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: _mensaje(
              todos.isEmpty
                  ? 'No hay productos registrados'
                  : 'Ningún producto coincide con la búsqueda',
              Icons.search_off,
            ),
          ),
        for (final p in visibles) _buildProducto(p),
      ],
    );
  }

  Widget _buildProducto(_Producto p) {
    final color = p.agotado ? _rojo : darkGreen;
    final vence = p.vencePrimero;
    final semaforo = vence == null
        ? null
        : SemaforoVencimiento.de(vence, hoy: DateTime.now());
    final lotes = p.lotes.length == 1 ? '1 lote' : '${p.lotes.length} lotes';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        onTap: () => setState(() => _seleccionado = p.nombre),
        leading: Icon(
          p.agotado
              ? Icons.remove_shopping_cart_outlined
              : Icons.inventory_2_outlined,
          color: color,
          size: 30,
        ),
        title: Text(
          p.nombre,
          style: GoogleFonts.atkinsonHyperlegible(
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        subtitle: Text(
          p.agotado
              ? 'Agotado · reponer de inmediato'
              : '${p.categoria} · $lotes'
                    '${vence == null ? '' : ' · vence ${DateFormat('dd/MM').format(vence)}'}',
          style: GoogleFonts.atkinsonHyperlegible(
            fontSize: 15,
            color: p.agotado
                ? _rojo
                : semaforo == null
                ? Colors.grey[700]
                : _colorSemaforo[semaforo],
            fontWeight: p.agotado ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        trailing: Text(
          p.total.replaceAll(' + ', '\n'),
          textAlign: TextAlign.right,
          style: GoogleFonts.atkinsonHyperlegible(
            fontWeight: FontWeight.w800,
            fontSize: 17,
            color: color,
          ),
        ),
      ),
    );
  }

  Widget _buildDetalle(_Producto p) {
    final lotes = InventarioViewModel.ordenarPorVencimiento(p.lotes);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: p.agotado
                ? const Color(0xFFFFEBEE)
                : const Color(0xFFE8F5E9),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                p.agotado ? 'SIN STOCK' : 'TOTAL DISPONIBLE',
                style: GoogleFonts.atkinsonHyperlegible(
                  fontWeight: FontWeight.bold,
                  color: p.agotado ? _rojo : const Color(0xFF2E7D52),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  p.total,
                  textAlign: TextAlign.right,
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: p.agotado ? _rojo : darkGreen,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (lotes.isEmpty)
          _mensaje(
            'No quedan lotes de ${p.nombre}. '
            'Registra un ingreso para reponerlo.',
            Icons.remove_shopping_cart_outlined,
          ),
        for (final l in lotes) _buildLoteItem(l),
      ],
    );
  }

  Widget _mensaje(String texto, IconData icono) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, size: 64, color: darkGreen.withValues(alpha: 0.25)),
          const SizedBox(height: 12),
          Text(
            texto,
            textAlign: TextAlign.center,
            style: GoogleFonts.atkinsonHyperlegible(
              fontSize: 16,
              color: Colors.grey[700],
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    ),
  );

  static const _colorSemaforo = {
    Semaforo.rojo: Color(0xFFC62828),
    Semaforo.amarillo: Color(0xFFB26A00),
    Semaforo.verde: Color(0xFF2E7D32),
    Semaforo.sinFecha: Color(0xFF616161),
  };

  String _textoVencimiento(LoteModel lote) {
    final fv = lote.fechaVencimiento;
    if (fv == null) return "Sin fecha de vencimiento";
    final dias = SemaforoVencimiento.diasRestantes(fv, DateTime.now());
    final fecha = DateFormat('dd/MM/yyyy').format(fv);
    if (dias < 0) return "VENCIDO · $fecha";
    if (dias == 0) return "Vence HOY · $fecha";
    if (dias == 1) return "Vence mañana · $fecha";
    return "Vence en $dias días · $fecha";
  }

  Widget _buildLoteItem(LoteModel lote) {
    final semaforo = lote.semaforo();
    final estadoColor = _colorSemaforo[semaforo]!;
    final esAlerta = semaforo == Semaforo.rojo || semaforo == Semaforo.amarillo;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: esAlerta
              ? estadoColor.withValues(alpha: 0.5)
              : Colors.transparent,
          width: 2,
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.circle, size: 16, color: estadoColor),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  lote.nombre,
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),
                Text(
                  _textoVencimiento(lote),
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontSize: 15,
                    color: estadoColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (lote.procedencia.isNotEmpty)
                  Text(
                    lote.procedencia,
                    style: GoogleFonts.atkinsonHyperlegible(
                      fontSize: 14,
                      color: Colors.grey[700],
                    ),
                  ),
              ],
            ),
          ),
          Text(
            Formato.conUnidad(lote.cantidad, lote.unidad),
            style: GoogleFonts.atkinsonHyperlegible(
              fontWeight: FontWeight.bold,
              fontSize: 17,
              color: darkGreen,
            ),
          ),
        ],
      ),
    );
  }
}
