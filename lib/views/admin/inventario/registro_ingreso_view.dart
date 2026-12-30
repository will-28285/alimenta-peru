import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/data/services/connectivity_service.dart';
import 'package:alimentaperu_app/data/catalogo_insumos.dart';
import 'package:alimentaperu_app/viewmodels/inventario_viewmodel.dart';

class RegistroIngresoView extends StatefulWidget {
  const RegistroIngresoView({super.key});
  @override
  State<RegistroIngresoView> createState() => _RegistroIngresoViewState();
}

class _RegistroIngresoViewState extends State<RegistroIngresoView> {
  final TextEditingController cantCtrl = TextEditingController();
  String? catIng;
  String? prodIng;
  String unidadIng = 'kg';
  DateTime? fechaVence;

  final TextEditingController procedenciaCtrl = TextEditingController();
  final Map<String, List<String>> listaMaestra = CatalogoInsumos.porCategoria;

  @override
  void dispose() {
    cantCtrl.dispose();
    procedenciaCtrl.dispose();
    super.dispose();
  }

  final Color darkGreen = const Color(0xFF1A4D2E);
  final Color bgColor = const Color(0xFFF0F4F1);
  final Color accentGreen = const Color(0xFF2E7D52);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgColor,
      body: Column(
        children: [
          // --- HEADER PREMIUM ---
          _buildHeader(),

          Expanded(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 120),
              child: Container(
                padding: const EdgeInsets.all(25),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(25),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 20,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildLabel("FECHA DE RECEPCIÓN"),
                    _buildReadOnlyDate(),
                    const SizedBox(height: 20),

                    _buildLabel("CATEGORÍA"),
                    _buildDropdown(catIng, listaMaestra.keys.toList(), (val) {
                      setState(() {
                        catIng = val;
                        prodIng = null;
                      });
                    }),

                    if (catIng != null) ...[
                      const SizedBox(height: 20),
                      _buildLabel("PRODUCTO"),
                      _buildDropdown(prodIng, listaMaestra[catIng!]!, (val) {
                        setState(() => prodIng = val);
                      }),
                    ],
                    const SizedBox(height: 20),

                    _buildCantidadUnidadRow(),
                    const SizedBox(height: 20),

                    _buildLabel("PROCEDENCIA"),
                    _buildProcedencia(),
                    const SizedBox(height: 20),

                    _buildLabel("FECHA DE VENCIMIENTO (CRÍTICO PARA FIFO)"),
                    _buildDatePicker(),
                    const SizedBox(height: 35),

                    _buildSubmitButton(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --- COMPONENTES DE UI ---

  Widget _buildHeader() => Stack(
    children: [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.only(
          top: 60,
          bottom: 40,
          left: 22,
          right: 22,
        ),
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
              icon: const Icon(
                Icons.arrow_back_ios_new_rounded,
                color: Colors.white,
                size: 20,
              ),
              onPressed: () => Navigator.pop(context),
            ),
            Expanded(
              child: Text(
                "Ingreso de productos",
                textAlign: TextAlign.center,
                style: GoogleFonts.atkinsonHyperlegible(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  letterSpacing: 1.5,
                ),
              ),
            ),
            const SizedBox(width: 40),
          ],
        ),
      ),
    ],
  );

  Widget _buildReadOnlyDate() => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: bgColor.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Icon(
          Icons.verified_user_outlined,
          size: 20,
          color: darkGreen.withValues(alpha: 0.5),
        ),
        const SizedBox(width: 10),
        Text(
          DateFormat('dd/MM/yyyy').format(DateTime.now()),
          style: GoogleFonts.atkinsonHyperlegible(
            fontWeight: FontWeight.w600,
            color: darkGreen,
          ),
        ),
      ],
    ),
  );

  Widget _buildCantidadUnidadRow() => Row(
    children: [
      Expanded(
        flex: 2,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildLabel("CANTIDAD"),
            TextField(
              controller: cantCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
              ],
              style: GoogleFonts.atkinsonHyperlegible(
                fontWeight: FontWeight.w600,
              ),
              decoration: InputDecoration(
                filled: true,
                fillColor: bgColor.withValues(alpha: 0.5),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 15,
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(width: 15),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildLabel("UNIDAD"),
            _buildDropdown(
              unidadIng,
              CatalogoInsumos.unidades,
              (val) => setState(() => unidadIng = val!),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _buildDatePicker() => InkWell(
    onTap: () async {
      DateTime? p = await showDatePicker(
        context: context,
        initialDate: DateTime.now().add(const Duration(days: 30)),
        firstDate: DateTime.now(),
        lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
      );
      if (p != null) setState(() => fechaVence = p);
    },
    child: Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: fechaVence == null
            ? const Color(0xFFFFF1F1)
            : bgColor.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: fechaVence == null
              ? Colors.red.withValues(alpha: 0.3)
              : Colors.transparent,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            fechaVence == null
                ? "Seleccionar fecha..."
                : DateFormat('dd/MM/yyyy').format(fechaVence!),
            style: GoogleFonts.atkinsonHyperlegible(
              color: fechaVence == null ? Colors.red : darkGreen,
              fontWeight: FontWeight.w600,
            ),
          ),
          Icon(
            Icons.calendar_today_rounded,
            color: fechaVence == null ? Colors.red : accentGreen,
            size: 20,
          ),
        ],
      ),
    ),
  );

  Widget _buildSubmitButton() => SizedBox(
    width: double.infinity,
    height: 55,
    child: ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: darkGreen,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        elevation: 0,
      ),
      onPressed: context.watch<InventarioViewModel>().guardando
          ? null
          : _guardar,
      child: Text(
        "Guardar producto",
        style: GoogleFonts.atkinsonHyperlegible(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
        ),
      ),
    ),
  );

  Future<void> _guardar() async {
    final error = await context.read<InventarioViewModel>().registrarIngreso(
      nombre: prodIng,
      categoria: catIng,
      cantidad: double.tryParse(cantCtrl.text),
      unidad: unidadIng,
      fechaVencimiento: fechaVence,
      procedencia: procedenciaCtrl.text,
    );
    if (!mounted) return;
    if (error != null) {
      _showErrorSnackBar(error);
      return;
    }
    final enLinea = await context.read<ConnectivityService>().isOnline;
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          enLinea
              ? "Lote guardado"
              : "Lote guardado en el teléfono. Se enviará al volver la conexión.",
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        backgroundColor: Color(0xFF2E7D52),
        duration: Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
      ),
    );
    setState(() {
      cantCtrl.clear();
      procedenciaCtrl.clear();
      prodIng = null;
      catIng = null;
      fechaVence = null;
    });
  }

  Widget _buildProcedencia() => TextField(
    controller: procedenciaCtrl,
    textCapitalization: TextCapitalization.sentences,
    style: GoogleFonts.atkinsonHyperlegible(fontWeight: FontWeight.w600),
    decoration: InputDecoration(
      hintText: "Ej.: donación de parroquia, compra, municipalidad",
      hintStyle: GoogleFonts.atkinsonHyperlegible(fontSize: 15),
      filled: true,
      fillColor: bgColor.withValues(alpha: 0.5),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
    ),
  );

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.orange[800],
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _buildLabel(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      t,
      style: GoogleFonts.atkinsonHyperlegible(
        fontSize: 13,
        fontWeight: FontWeight.bold,
        color: accentGreen,
      ),
    ),
  );

  Widget _buildDropdown(
    String? v,
    List<String> i,
    Function(String?) onChanged,
  ) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: BoxDecoration(
      color: bgColor.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(12),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButtonFormField<String>(
        initialValue: v,
        isExpanded: true,
        items: i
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
        onChanged: onChanged,
        decoration: const InputDecoration(
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
        ),
      ),
    ),
  );
}
