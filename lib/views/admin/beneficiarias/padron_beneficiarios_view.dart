import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/data/models/beneficiario_model.dart';
import 'package:alimentaperu_app/viewmodels/padron_beneficiarios_viewmodel.dart';

class PadronBeneficiariosView extends StatefulWidget {
  const PadronBeneficiariosView({super.key});

  @override
  State<PadronBeneficiariosView> createState() =>
      _PadronBeneficiariosViewState();
}

class _PadronBeneficiariosViewState extends State<PadronBeneficiariosView> {
  PadronBeneficiariosViewModel get _vm =>
      context.read<PadronBeneficiariosViewModel>();
  late final _padron = _vm.padronStream();

  @override
  void initState() {
    super.initState();
    // Los comensales que se registran en la app entran al padrón solos,
    // también mientras la pantalla está abierta.
    _importaciones = _vm.importacionesEnVivo().listen((n) {
      if (n > 0 && mounted) {
        _mostrarSnackBar(
          n == 1
              ? 'Se agregó 1 comensal registrado al padrón.'
              : 'Se agregaron $n comensales registrados al padrón.',
          accentGreen,
        );
      }
    });
  }

  late final StreamSubscription<int> _importaciones;

  @override
  void dispose() {
    _importaciones.cancel();
    _searchCtrl.dispose();
    _nombreCtrl.dispose();
    _apellidoCtrl.dispose();
    _dniCtrl.dispose();
    super.dispose();
  }

  final TextEditingController _searchCtrl = TextEditingController();
  String _filtro = "";

  // Colores Premium
  final Color darkGreen = const Color(0xFF1A4D2E);
  final Color bgColor = const Color(0xFFF0F4F1);
  final Color accentGreen = const Color(0xFF2E7D52);

  final _nombreCtrl = TextEditingController();
  final _apellidoCtrl = TextEditingController();
  final _dniCtrl = TextEditingController();
  String? _categoria;

  // Ley N.° 29733: la persona aceptó el uso de sus datos (solo al registrar).
  bool _consentimiento = false;

  void _mostrarSnackBar(String mensaje, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          mensaje,
          style: GoogleFonts.atkinsonHyperlegible(
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        backgroundColor: color,
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Future<void> _importar() async {
    final mensaje = await _vm.importarPadronAnterior();
    if (mounted) _mostrarSnackBar(mensaje, accentGreen);
  }

  Future<void> _eliminarUsuario(String docId) async {
    bool confirmar =
        await showDialog(
          context: context,
          builder: (context) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(25),
            ),
            title: Text(
              "¿Confirmar eliminación?",
              style: GoogleFonts.atkinsonHyperlegible(
                fontWeight: FontWeight.bold,
              ),
            ),
            content: const Text("El registro se borrará permanentemente."),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text("Cancelar"),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text(
                  "Eliminar",
                  style: TextStyle(
                    color: Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ) ??
        false;

    if (confirmar) {
      final error = await _vm.eliminar(docId);
      _mostrarSnackBar(error ?? "Registro eliminado", Colors.black87);
    }
  }

  Future<void> _guardarDatos({String? docId}) async {
    final error = await _vm.guardar(
      dniOriginal: docId,
      dni: _dniCtrl.text,
      nombres: _nombreCtrl.text,
      apellidos: _apellidoCtrl.text,
      categoria: _categoria,
      consentimiento: _consentimiento,
    );
    if (!mounted) return;
    if (error != null) {
      _mostrarSnackBar(error, Colors.orange.shade800);
      return;
    }
    Navigator.pop(context);
    _mostrarSnackBar("Registro guardado", accentGreen);
  }

  void _mostrarFormulario({BeneficiarioModel? actual}) {
    final docId = actual?.dni;
    _nombreCtrl.text = actual?.nombres ?? '';
    _apellidoCtrl.text = actual?.apellidos ?? '';
    _dniCtrl.text = actual?.dni ?? '';
    _categoria = actual?.categoria;
    _consentimiento = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(25.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    docId == null ? "Nuevo Registro" : "Editar Registro",
                    style: GoogleFonts.atkinsonHyperlegible(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: darkGreen,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _buildInputManual(_nombreCtrl, "Nombres", Icons.person_outline),
              const SizedBox(height: 12),
              _buildInputManual(
                _apellidoCtrl,
                "Apellidos",
                Icons.badge_outlined,
              ),
              const SizedBox(height: 12),
              _buildInputManual(
                _dniCtrl,
                "DNI",
                Icons.assignment_ind_outlined,
                isNumber: true,
              ),
              const SizedBox(height: 12),
              StatefulBuilder(
                builder: (context, setS) => DropdownButtonFormField<String>(
                  initialValue: _categoria,
                  isExpanded: true,
                  hint: const Text("Categoría"),
                  decoration: InputDecoration(
                    prefixIcon: Icon(Icons.favorite_border, color: darkGreen),
                    filled: true,
                    fillColor: bgColor.withValues(alpha: 0.4),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  items: [
                    for (final c in CategoriaVulnerabilidad.todas)
                      DropdownMenuItem(
                        value: c,
                        child: Text(
                          c,
                          style: GoogleFonts.atkinsonHyperlegible(fontSize: 16),
                        ),
                      ),
                  ],
                  onChanged: (v) => setS(() => _categoria = v),
                ),
              ),
              if (docId == null) ...[
                const SizedBox(height: 12),
                StatefulBuilder(
                  builder: (context, setS) => CheckboxListTile(
                    value: _consentimiento,
                    onChanged: (v) => setS(() => _consentimiento = v ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    activeColor: darkGreen,
                    title: Text(
                      'La persona aceptó que el comedor use sus datos '
                      '(Ley N.° 29733).',
                      style: GoogleFonts.atkinsonHyperlegible(fontSize: 15),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 30),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: darkGreen,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                  onPressed: () => _guardarDatos(docId: docId),
                  child: Text(
                    docId == null ? "Registrar" : "Actualizar",
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgColor,
      floatingActionButton: FloatingActionButton(
        backgroundColor: darkGreen,
        onPressed: () => _mostrarFormulario(),
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: Column(
        children: [
          // Header con BOTÓN DE SALIDA
          Container(
            width: double.infinity,
            padding: const EdgeInsets.only(
              top: 50,
              bottom: 30,
              left: 20,
              right: 20,
            ),
            decoration: BoxDecoration(
              color: darkGreen,
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(40),
                bottomRight: Radius.circular(40),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.arrow_back_ios_new,
                        color: Colors.white,
                        size: 22,
                      ),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: _importar,
                      icon: const Icon(Icons.download, color: Colors.white),
                      label: Text(
                        "Agregar comensales",
                        style: GoogleFonts.atkinsonHyperlegible(
                          color: Colors.white,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Padrón de",
                        style: GoogleFonts.atkinsonHyperlegible(
                          color: Colors.white70,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 2,
                        ),
                      ),
                      Text(
                        "Beneficiarios",
                        style: GoogleFonts.atkinsonHyperlegible(
                          color: Colors.white,
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 25),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 15),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: TextField(
                    controller: _searchCtrl,
                    style: const TextStyle(color: Colors.white),
                    onChanged: (v) => setState(() => _filtro = v.toLowerCase()),
                    decoration: InputDecoration(
                      icon: const Icon(Icons.search, color: Colors.white70),
                      hintText: "Buscar por nombre o DNI...",
                      hintStyle: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ),
              ],
            ),
          ),

          Expanded(
            child: StreamBuilder<List<BeneficiarioModel>>(
              stream: _padron,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      "No se pudo cargar el padrón",
                      style: GoogleFonts.atkinsonHyperlegible(fontSize: 17),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final lista = PadronBeneficiariosViewModel.filtrar(
                  snapshot.data!,
                  _filtro,
                );
                if (lista.isEmpty) {
                  return Center(
                    child: Text(
                      "No hay beneficiarios registrados",
                      style: GoogleFonts.atkinsonHyperlegible(
                        fontSize: 17,
                        color: Colors.grey[700],
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
                  itemCount: lista.length,
                  itemBuilder: (context, index) {
                    final b = lista[index];
                    final porEvaluar =
                        b.categoria == CategoriaVulnerabilidad.porEvaluar;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        title: Text(
                          b.nombreCompleto,
                          style: GoogleFonts.atkinsonHyperlegible(
                            fontWeight: FontWeight.bold,
                            fontSize: 17,
                            color: darkGreen,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "DNI: ${b.dni}",
                              style: GoogleFonts.atkinsonHyperlegible(
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              b.categoria,
                              style: GoogleFonts.atkinsonHyperlegible(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: porEvaluar
                                    ? Colors.orange.shade900
                                    : accentGreen,
                              ),
                            ),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: "Editar",
                              icon: const Icon(Icons.edit, color: Colors.blue),
                              onPressed: () => _mostrarFormulario(actual: b),
                            ),
                            IconButton(
                              tooltip: "Eliminar",
                              icon: const Icon(Icons.delete, color: Colors.red),
                              onPressed: () => _eliminarUsuario(b.dni),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputManual(
    TextEditingController ctrl,
    String label,
    IconData icon, {
    bool isNumber = false,
  }) {
    return TextField(
      controller: ctrl,
      keyboardType: isNumber ? TextInputType.number : TextInputType.text,
      inputFormatters: isNumber
          ? [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(8),
            ]
          : [],
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: darkGreen),
        filled: true,
        fillColor: bgColor.withValues(alpha: 0.4),
        counterText: "",
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}
