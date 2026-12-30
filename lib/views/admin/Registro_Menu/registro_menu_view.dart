import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/data/services/connectivity_service.dart';
import 'package:alimentaperu_app/data/formato.dart';
import 'package:alimentaperu_app/data/algorithm/motor_reglas_menu.dart';
import 'package:alimentaperu_app/data/catalogo_insumos.dart';
import 'package:alimentaperu_app/data/models/cocinera_model.dart';
import 'package:alimentaperu_app/data/models/menu_registrado_model.dart';
import 'package:alimentaperu_app/views/admin/registro_menu/sugerencias_menu_sheet.dart';
import 'package:alimentaperu_app/viewmodels/registro_menu_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/sugerencia_menu_viewmodel.dart';

class RegistroMenuView extends StatefulWidget {
  const RegistroMenuView({super.key});
  @override
  State<RegistroMenuView> createState() => _RegistroMenuViewState();
}

class _RegistroMenuViewState extends State<RegistroMenuView> {
  RegistroMenuViewModel get _vm => context.read<RegistroMenuViewModel>();
  late final _cocineras = _vm.cocinerasStream();
  late final _historialReciente = _vm.historialRecienteStream();
  final TextEditingController _racionesController = TextEditingController();

  String? _cocineraSeleccionada;
  String? _platoSeleccionado;
  final List<String> _platos = [...MotorReglasMenu.recetas.keys];
  DateTime _fechaMenu = DateTime.now();
  List<Map<String, dynamic>> insumosParaMenu = [];
  bool _guardando = false;

  final Color darkGreen = const Color(0xFF1A4D2E);
  final Color bgColor = const Color(0xFFF0F4F1);
  final Color accentGreen = const Color(0xFF2E7D52);

  // --- LÓGICA DE GUARDADO (SIN CAMBIOS EN TU LÓGICA FIFO) ---
  Future<void> _guardarMenu() async {
    final double? raciones = double.tryParse(_racionesController.text);
    if (raciones == null || raciones <= 0) {
      _notificar("Las raciones deben ser un número positivo", Colors.orange);
      return;
    }
    if (_platoSeleccionado == null ||
        _cocineraSeleccionada == null ||
        insumosParaMenu.isEmpty) {
      _notificar("Datos incompletos", Colors.orange);
      return;
    }

    setState(() => _guardando = true);

    try {
      final error = await _vm.guardarMenu(
        insumos: insumosParaMenu,
        plato: _platoSeleccionado!,
        cocinera: _cocineraSeleccionada!,
        raciones: raciones,
        fechaMenu: _fechaMenu,
      );
      if (!mounted) return;
      if (error != null) {
        _notificar(error, Colors.red);
        return;
      }
      final enLinea = await context.read<ConnectivityService>().isOnline;
      if (!mounted) return;
      _notificar(
        enLinea
            ? "Menú registrado correctamente"
            : "Menú guardado en el teléfono. Se enviará al volver la conexión.",
        darkGreen,
      );
      _limpiarForm();
    } catch (e) {
      if (mounted) _notificar("Error al guardar", Colors.red);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _sugerirMenu() async {
    final elegido = await mostrarSugerenciasMenu(context);
    if (elegido == null || !mounted) return;
    setState(() {
      if (!_platos.contains(elegido.plato)) _platos.add(elegido.plato);
      _platoSeleccionado = elegido.plato;
    });
    _precargarInsumos(
      elegido.insumos,
      context.read<SugerenciaMenuViewModel>().stock,
    );
  }

  /// Llena los insumos del plato con cantidades para las raciones escritas
  /// (100 si aún no hay). La usuaria puede editarlas o quitarlas.
  void _precargarInsumos(
    List<String> insumos, [
    Map<String, InsumoDisponible> stock = const {},
  ]) {
    var raciones = num.tryParse(_racionesController.text) ?? 0;
    if (raciones <= 0) {
      raciones = 100;
      _racionesController.text = '100';
    }
    final lista = MotorReglasMenu.cantidadesPara(
      insumos,
      raciones,
      stock: stock,
    );
    setState(() => insumosParaMenu = lista);
    _notificar(
      lista.isEmpty
          ? "Plato elegido. Agrega los insumos con el botón +."
          : "Se agregaron ${lista.length} insumos para $raciones raciones. "
                "Revisa las cantidades antes de guardar.",
      darkGreen,
    );
  }

  // --- DIÁLOGO DE INSUMOS ACTUALIZADO (PERMITE EDITAR) ---
  void _abrirDialogoInsumos({Map<String, dynamic>? editInsumo, int? index}) {
    String? cat;
    String? prod = editInsumo?['producto'];
    String unit = editInsumo?['unidad'] ?? 'kg';
    TextEditingController cantC = TextEditingController(
      text: editInsumo?['cantidad']?.toString() ?? '',
    );

    const productosPorCategoria = CatalogoInsumos.porCategoria;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setS) => AlertDialog(
          backgroundColor: bgColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(25),
          ),
          title: Row(
            children: [
              Icon(
                editInsumo == null ? Icons.add_box_outlined : Icons.edit_note,
                color: darkGreen,
              ),
              const SizedBox(width: 10),
              Text(
                editInsumo == null ? "Nuevo Insumo" : "Editar Insumo",
                style: GoogleFonts.atkinsonHyperlegible(
                  fontWeight: FontWeight.bold,
                  color: darkGreen,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Solo mostramos selección de producto si es nuevo
              if (editInsumo == null) ...[
                _buildDropWithIcon(
                  "Categoría",
                  Icons.category_outlined,
                  cat,
                  productosPorCategoria.keys.toList(),
                  (v) => setS(() {
                    cat = v;
                    prod = null;
                  }),
                ),
                const SizedBox(height: 15),
                if (cat != null)
                  _buildDropWithIcon(
                    "Producto",
                    Icons.shopping_basket_outlined,
                    prod,
                    productosPorCategoria[cat]!,
                    (v) => setS(() => prod = v),
                  ),
              ] else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle, color: accentGreen, size: 20),
                      const SizedBox(width: 10),
                      Text(
                        "Editando: ",
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(prod!),
                    ],
                  ),
                ),
              const SizedBox(height: 15),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: cantC,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'(^\d*\.?\d*)'),
                        ),
                      ],
                      decoration: _inputStyle("Cantidad", Icons.numbers),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildDrop(
                      "Unid",
                      unit,
                      CatalogoInsumos.unidades,
                      (v) => setS(() => unit = v!),
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text("Cerrar", style: TextStyle(color: Colors.grey[600])),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: darkGreen,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                double? val = double.tryParse(cantC.text);
                if (val == null || val <= 0) {
                  _notificar("Ingrese cantidad válida", Colors.orange);
                  return;
                }
                if (prod == null) {
                  _notificar("Elija producto", Colors.orange);
                  return;
                }
                setState(() {
                  if (index != null) {
                    // EDITAR EXISTENTE
                    insumosParaMenu[index] = {
                      'producto': prod,
                      'cantidad': val,
                      'unidad': unit,
                    };
                  } else {
                    // AÑADIR NUEVO
                    insumosParaMenu.add({
                      'producto': prod,
                      'cantidad': val,
                      'unidad': unit,
                    });
                  }
                });
                Navigator.pop(context);
              },
              child: Text(
                editInsumo == null ? "Añadir" : "Guardar",
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgColor,
      body: Column(
        children: [
          _buildHeader(),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  _buildFormCard(),
                  const SizedBox(height: 25),
                  _buildHistorialDesplegable(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() => Container(
    width: double.infinity,
    padding: const EdgeInsets.only(top: 60, bottom: 25, left: 10, right: 10),
    decoration: BoxDecoration(
      color: darkGreen,
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
    ),
    child: Stack(
      alignment: Alignment.center,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(
              Icons.chevron_left_rounded,
              color: Colors.white,
              size: 35,
            ),
          ),
        ),
        Text(
          "Registro de menú",
          style: GoogleFonts.atkinsonHyperlegible(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      ],
    ),
  );

  Widget _buildFormCard() => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(25),
      boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 10)],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel("FECHA DE SERVICIO"),
        _buildDatePicker(),
        const SizedBox(height: 15),
        _buildLabel("RESPONSABLE Y PLATO"),
        _buildCocineraStream(),
        const SizedBox(height: 10),
        _buildDrop("Plato del día", _platoSeleccionado, _platos, (v) {
          setState(() => _platoSeleccionado = v);
          // Al elegir un plato del recetario se precargan sus insumos.
          final receta = MotorReglasMenu.recetas[v];
          if (receta != null && insumosParaMenu.isEmpty) {
            _precargarInsumos(receta);
          }
        }),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: darkGreen,
              side: BorderSide(color: darkGreen, width: 1.5),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
            onPressed: _sugerirMenu,
            icon: const Icon(Icons.auto_awesome),
            label: Text(
              "Sugerir menú con el stock",
              style: GoogleFonts.atkinsonHyperlegible(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        const SizedBox(height: 15),
        _buildLabel("CANTIDAD DE RACIONES"),
        TextField(
          controller: _racionesController,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'(^\d*\.?\d*)')),
          ],
          decoration: _inputStyle("Personas", Icons.groups_outlined),
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildLabel("INSUMOS A UTILIZAR"),
            IconButton(
              onPressed: () => _abrirDialogoInsumos(),
              icon: Icon(Icons.add_circle, color: accentGreen, size: 30),
            ),
          ],
        ),
        _buildListaInsumos(), // Aquí está la lista con opción de editar
        const SizedBox(height: 25),
        SizedBox(
          width: double.infinity,
          height: 55,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: darkGreen,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
            onPressed: _guardando ? null : _guardarMenu,
            child: _guardando
                ? const CircularProgressIndicator(color: Colors.white)
                : const Text(
                    "Guardar menú",
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
          ),
        ),
      ],
    ),
  );

  Widget _buildListaInsumos() => Column(
    children: insumosParaMenu
        .asMap()
        .entries
        .map(
          (entry) => Card(
            elevation: 0,
            color: bgColor.withValues(alpha: 0.5),
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: Icon(Icons.flatware, color: accentGreen),
              title: Text(
                entry.value['producto'],
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                Formato.conUnidad(
                  entry.value['cantidad'] as num,
                  '${entry.value['unidad']}',
                ),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // BOTÓN EDITAR
                  IconButton(
                    icon: const Icon(
                      Icons.edit_outlined,
                      color: Colors.blue,
                      size: 20,
                    ),
                    onPressed: () => _abrirDialogoInsumos(
                      editInsumo: entry.value,
                      index: entry.key,
                    ),
                  ),
                  // BOTÓN ELIMINAR
                  IconButton(
                    icon: const Icon(
                      Icons.remove_circle_outline,
                      color: Colors.red,
                      size: 20,
                    ),
                    onPressed: () =>
                        setState(() => insumosParaMenu.removeAt(entry.key)),
                  ),
                ],
              ),
            ),
          ),
        )
        .toList(),
  );

  // --- COMPONENTES AUXILIARES ---
  Widget _buildDatePicker() => InkWell(
    onTap: () async {
      DateTime? p = await showDatePicker(
        context: context,
        initialDate: _fechaMenu,
        firstDate: DateTime.now(),
        lastDate: DateTime(2030),
      );
      if (p != null) setState(() => _fechaMenu = p);
    },
    child: Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(DateFormat('dd/MM/yyyy').format(_fechaMenu)),
          Icon(Icons.calendar_month, color: accentGreen),
        ],
      ),
    ),
  );

  Widget _buildDropWithIcon(
    String h,
    IconData icon,
    String? v,
    List<String> i,
    Function(String?) onC,
  ) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: BoxDecoration(
      color: bgColor,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Icon(icon, size: 20, color: accentGreen),
        const SizedBox(width: 10),
        Expanded(
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              isExpanded: true,
              value: v,
              hint: Text(h),
              items: i
                  .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                  .toList(),
              onChanged: onC,
            ),
          ),
        ),
      ],
    ),
  );

  void _notificar(String m, Color c) =>
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(m),
          backgroundColor: c,
          behavior: SnackBarBehavior.floating,
        ),
      );
  Widget _buildLabel(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Text(
      t,
      style: GoogleFonts.atkinsonHyperlegible(
        fontSize: 13,
        fontWeight: FontWeight.bold,
        color: accentGreen,
      ),
    ),
  );
  InputDecoration _inputStyle(String h, IconData i) => InputDecoration(
    prefixIcon: Icon(i, size: 18, color: accentGreen),
    hintText: h,
    filled: true,
    fillColor: bgColor,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
  );
  Widget _buildDrop(
    String h,
    String? v,
    List<String> i,
    Function(String?) onC,
  ) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: BoxDecoration(
      color: bgColor,
      borderRadius: BorderRadius.circular(12),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        isExpanded: true,
        value: v,
        hint: Text(h),
        items: i
            .map((e) => DropdownMenuItem(value: e, child: Text(e)))
            .toList(),
        onChanged: onC,
      ),
    ),
  );

  Widget _buildCocineraStream() => StreamBuilder<List<CocineraModel>>(
    stream: _cocineras,
    builder: (context, snap) {
      if (!snap.hasData) return const LinearProgressIndicator();
      final list = snap.data!.map((c) => c.nombre).toSet().toList();
      return _buildDrop(
        "Responsable",
        _cocineraSeleccionada,
        list,
        (v) => setState(() => _cocineraSeleccionada = v),
      );
    },
  );

  Widget _buildHistorialDesplegable() =>
      StreamBuilder<List<MenuRegistradoModel>>(
        stream: _historialReciente,
        builder: (context, snap) {
          if (!snap.hasData) return const SizedBox();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "REGISTROS RECIENTES",
                style: GoogleFonts.atkinsonHyperlegible(
                  fontWeight: FontWeight.bold,
                  color: darkGreen,
                ),
              ),
              const SizedBox(height: 10),
              ...snap.data!.map(
                (d) => Card(
                  child: ExpansionTile(
                    leading: const Icon(Icons.history),
                    title: Text(
                      d.plato,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      d.fecha == null
                          ? 'Guardando…'
                          : DateFormat('dd/MM/yyyy').format(d.fecha!),
                    ),
                    children: d.insumos
                        .map(
                          (i) => ListTile(
                            title: Text(i.producto),
                            trailing: Text(
                              Formato.conUnidad(i.cantidad, i.unidad),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),
            ],
          );
        },
      );

  void _limpiarForm() {
    _racionesController.clear();
    setState(() {
      _cocineraSeleccionada = null;
      _platoSeleccionado = null;
      insumosParaMenu.clear();
    });
  }
}
