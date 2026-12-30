import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:alimentaperu_app/data/formato.dart';
import 'package:alimentaperu_app/data/catalogo_insumos.dart';
import 'package:alimentaperu_app/data/models/donacion_model.dart';
import 'package:alimentaperu_app/viewmodels/donacion_viewmodel.dart';

class DonacionView extends StatefulWidget {
  const DonacionView({super.key});
  @override
  State<DonacionView> createState() => _DonacionViewState();
}

class _DonacionViewState extends State<DonacionView> {
  final TextEditingController _cantidadController = TextEditingController();
  String? _categoriaSeleccionada;
  String? _productoSeleccionado;
  String _unidadSeleccionada = 'kg';
  DateTime _fechaVencimiento = DateTime.now();

  bool _isSaving = false;
  late final _historial = context.read<DonacionViewModel>().historialStream();

  final Color darkGreen = const Color(0xFF1A4D2E);
  final Color accentGreen = const Color(0xFF2E7D52);
  final Color bgColor = const Color(0xFFF4F7F5);

  final Map<String, List<String>> productosPorCategoria =
      CatalogoInsumos.porCategoria;

  // 🔥 NOTIFICACIÓN ULTRARRÁPIDA
  void _notificar(String msg, Color color) {
    ScaffoldMessenger.of(
      context,
    ).hideCurrentSnackBar(); // Cierra cualquier mensaje anterior al instante
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: GoogleFonts.atkinsonHyperlegible(
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
        duration: const Duration(
          milliseconds: 1500,
        ), // 🔥 Desaparece rápido en 1.5 segundos
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    String uid = context.read<DonacionViewModel>().uid;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        title: Text(
          "REGISTRO DE DONACIÓN",
          style: GoogleFonts.atkinsonHyperlegible(
            fontWeight: FontWeight.bold,
            color: Colors.white,
            fontSize: 18,
            letterSpacing: 1.2,
          ),
        ),
        backgroundColor: darkGreen,
        centerTitle: true,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildPremiumFormulario(),
            const SizedBox(height: 35),
            _buildHistorialPremium(uid),
          ],
        ),
      ),
    );
  }

  Widget _buildPremiumFormulario() {
    return Container(
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(25),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: [
          _buildDropdown(
            "Categoría",
            _categoriaSeleccionada,
            productosPorCategoria.keys.toList(),
            (v) {
              setState(() {
                _categoriaSeleccionada = v;
                _productoSeleccionado =
                    null; // Limpia el producto si cambia la categoría
              });
            },
          ),
          const SizedBox(height: 15),
          _buildDropdown(
            "Producto",
            _productoSeleccionado,
            _categoriaSeleccionada != null
                ? productosPorCategoria[_categoriaSeleccionada]!
                : [],
            (v) => setState(() => _productoSeleccionado = v),
          ),
          const SizedBox(height: 15),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: Container(
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: TextField(
                    controller: _cantidadController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                    ],
                    decoration: const InputDecoration(
                      hintText: "Cantidad",
                      prefixIcon: Icon(
                        Icons.scale,
                        color: Colors.grey,
                        size: 20,
                      ),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 15),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 1,
                child: _buildDropdown(
                  null,
                  _unidadSeleccionada,
                  CatalogoInsumos.unidades,
                  (v) => setState(() => _unidadSeleccionada = v!),
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          Container(
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(15),
            ),
            child: ListTile(
              leading: Icon(Icons.calendar_month, color: darkGreen),
              title: Text(
                "Vence: ${DateFormat('dd/MM/yyyy').format(_fechaVencimiento)}",
                style: GoogleFonts.atkinsonHyperlegible(
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
              trailing: const Icon(Icons.edit, size: 18, color: Colors.grey),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
              onTap: () async {
                DateTime? p = await showDatePicker(
                  context: context,
                  initialDate: _fechaVencimiento,
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
                  builder: (context, child) => Theme(
                    data: ThemeData.light().copyWith(
                      colorScheme: ColorScheme.light(primary: darkGreen),
                    ),
                    child: child!,
                  ),
                );
                if (p != null) setState(() => _fechaVencimiento = p);
              },
            ),
          ),
          const SizedBox(height: 25),
          SizedBox(
            width: double.infinity,
            height: 55,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _isSaving ? Colors.grey[600] : darkGreen,
                elevation: _isSaving ? 0 : 5,
                shadowColor: darkGreen.withValues(alpha: 0.4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              onPressed: _isSaving ? null : _confirmarDonacion,
              child: _isSaving
                  ? const SizedBox(
                      height: 25,
                      width: 25,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 3,
                      ),
                    )
                  : Text(
                      "GUARDAR DONACIÓN",
                      style: GoogleFonts.atkinsonHyperlegible(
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
  }

  void _confirmarDonacion() {
    final cant = double.tryParse(_cantidadController.text);
    final error = context.read<DonacionViewModel>().validar(
      productoNombre: _productoSeleccionado,
      cantidadDonada: cant,
      unidad: _unidadSeleccionada,
      fechaVencimiento: _fechaVencimiento,
    );
    if (error != null) {
      _notificar(error, Colors.orange.shade800);
      return;
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
        title: Column(
          children: [
            Icon(Icons.volunteer_activism, size: 55, color: darkGreen),
            const SizedBox(height: 15),
            Text(
              "Confirmar",
              style: GoogleFonts.atkinsonHyperlegible(
                fontWeight: FontWeight.bold,
                fontSize: 22,
              ),
            ),
          ],
        ),
        content: Text(
          "¿Registrar donación de $cant $_unidadSeleccionada de $_productoSeleccionado?",
          textAlign: TextAlign.center,
          style: GoogleFonts.atkinsonHyperlegible(fontSize: 16),
        ),
        actionsAlignment: MainAxisAlignment.spaceEvenly,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              "Cancelar",
              style: GoogleFonts.atkinsonHyperlegible(
                color: Colors.grey,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: darkGreen,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 12),
            ),
            onPressed: () {
              Navigator.pop(context);
              _ejecutarGuardado(cant!);
            },
            child: Text(
              "Sí, Donar",
              style: GoogleFonts.atkinsonHyperlegible(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _ejecutarGuardado(double cant) async {
    setState(() {
      _isSaving = true;
    });

    final vm = Provider.of<DonacionViewModel>(context, listen: false);
    final error = await vm.registrarDonacion(
      productoNombre: _productoSeleccionado,
      cantidadDonada: cant,
      unidad: _unidadSeleccionada,
      categoria: _categoriaSeleccionada,
      fechaVencimiento: _fechaVencimiento,
    );
    final ok = error == null;

    if (mounted) {
      setState(() {
        _isSaving = false;
        // Si se guardó, se limpia el formulario.
        if (ok) {
          _cantidadController.clear();
          _categoriaSeleccionada = null;
          _productoSeleccionado = null;
          _unidadSeleccionada = 'kg';
          _fechaVencimiento = DateTime.now(); // Resetea la fecha a hoy
        }
      });

      if (ok) {
        _notificar("Donación guardada con éxito", Colors.green);
      } else {
        _notificar(error, Colors.red);
      }
    }
  }

  Widget _buildHistorialPremium(String uid) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "MIS REGISTROS RECIENTES",
          style: GoogleFonts.atkinsonHyperlegible(
            fontWeight: FontWeight.bold,
            color: Colors.grey[700],
            fontSize: 16,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 15),
        StreamBuilder<List<DonacionModel>>(
          stream: _historial,
          builder: (context, snap) {
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final docs = snap.data!;

            if (docs.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: Column(
                    children: [
                      Icon(
                        Icons.inventory_2_outlined,
                        size: 60,
                        color: Colors.grey[300],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        "Aún no tienes donaciones",
                        style: GoogleFonts.atkinsonHyperlegible(
                          color: Colors.grey[700],
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            return ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: docs.length,
              itemBuilder: (context, i) {
                final d = docs[i];
                final fecha = d.fechaRegistro == null
                    ? 'Enviando…'
                    : DateFormat('dd/MM/yy - HH:mm').format(d.fechaRegistro!);

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(15),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.03),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    leading: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: darkGreen.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.shopping_basket_rounded,
                        color: darkGreen,
                      ),
                    ),
                    title: Text(
                      "${d.producto.toUpperCase()} (${Formato.conUnidad(d.cantidad, d.unidad)})",
                      style: GoogleFonts.atkinsonHyperlegible(
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF2D3436),
                      ),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        "Registrado: $fecha",
                        style: GoogleFonts.atkinsonHyperlegible(
                          fontSize: 14,
                          color: Colors.grey[700],
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }

  Widget _buildDropdown(
    String? h,
    String? v,
    List<String> items,
    Function(String?) onC,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(15),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          value: v,
          hint: h != null
              ? Text(
                  h,
                  style: GoogleFonts.atkinsonHyperlegible(
                    color: Colors.grey[600],
                  ),
                )
              : null,
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: Colors.grey,
          ),
          items: items
              .map(
                (e) => DropdownMenuItem(
                  value: e,
                  child: Text(
                    e,
                    style: GoogleFonts.atkinsonHyperlegible(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              )
              .toList(),
          onChanged: onC,
        ),
      ),
    );
  }
}
