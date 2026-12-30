import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/data/models/cocinera_model.dart';
import 'package:alimentaperu_app/viewmodels/registro_cocinera_viewmodel.dart';

class RegistroCocineraView extends StatefulWidget {
  const RegistroCocineraView({super.key});

  @override
  State<RegistroCocineraView> createState() => _RegistroCocineraViewState();
}

class _RegistroCocineraViewState extends State<RegistroCocineraView> {
  RegistroCocineraViewModel get _vm =>
      context.read<RegistroCocineraViewModel>();
  late final _cocineras = _vm.cocinerasStream();

  // Controladores para capturar el texto de los inputs
  final TextEditingController _comedorCtrl = TextEditingController(
    text: "Villa el Salvador",
  );
  final TextEditingController _nombreCtrl = TextEditingController();
  final TextEditingController _apellidoCtrl = TextEditingController();
  final TextEditingController _edadCtrl = TextEditingController();

  // Paleta de Colores del Dashboard (Verde Premium)
  final Color darkGreen = const Color(0xFF1A4D2E);
  final Color bgColor = const Color(0xFFF0F4F1);
  final Color accentColor = const Color(0xFF2E7D52);
  final Color textDark = const Color(0xFF1C3326);

  // --- LÓGICA DE GUARDADO ---
  Future<void> _guardarRegistro() async {
    if (_comedorCtrl.text.isEmpty ||
        _nombreCtrl.text.isEmpty ||
        _apellidoCtrl.text.isEmpty ||
        _edadCtrl.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Completa todos los campos obligatorios",
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    int? edad = int.tryParse(_edadCtrl.text.trim());
    if (edad == null || edad < 18 || edad > 99) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Ingresa una edad válida (entre 18 y 99 años)",
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    try {
      await _vm.registrar(
        comedor: _comedorCtrl.text.trim(),
        nombre: _nombreCtrl.text.trim(),
        apellido: _apellidoCtrl.text.trim(),
        edad: edad,
      );

      setState(() {
        _nombreCtrl.clear();
        _apellidoCtrl.clear();
        _edadCtrl.clear();
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "Cocinera registrada con éxito",
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
            backgroundColor: Color(0xFF2E7D52),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error: $e"),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  // --- LÓGICA DE ELIMINADO ---
  Future<void> _eliminarCocinera(String id) async {
    bool? confirmar = await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          "Eliminar Registro",
          style: GoogleFonts.atkinsonHyperlegible(
            fontWeight: FontWeight.bold,
            color: darkGreen,
          ),
        ),
        content: Text(
          "¿Estás seguro de eliminar a esta cocinera?",
          style: GoogleFonts.atkinsonHyperlegible(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancelar", style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              "Eliminar",
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirmar == true) {
      await _vm.eliminar(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgColor,
      body: Column(
        children: [
          // --- HEADER PREMIUM (Limpio, sin círculos) ---
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: darkGreen,
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(35),
                bottomRight: Radius.circular(35),
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
                child: Column(
                  children: [
                    Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          "Gestión de personal",
                          style: GoogleFonts.atkinsonHyperlegible(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.5,
                          ),
                        ),
                        const Spacer(),
                        const SizedBox(width: 40),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      "Registro de Cocinera",
                      style: GoogleFonts.atkinsonHyperlegible(
                        fontSize: 28,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // --- CUERPO ---
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 25, 22, 30),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(25),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(25),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        _buildInputField(
                          "Nombre del Comedor",
                          Icons.store_rounded,
                          _comedorCtrl,
                        ),
                        const SizedBox(height: 15),
                        _buildInputField(
                          "Nombre completo",
                          Icons.person_outline_rounded,
                          _nombreCtrl,
                          isTextoSoloLetras: true, // 🛡️ Solo letras
                        ),
                        const SizedBox(height: 15),
                        _buildInputField(
                          "Apellidos",
                          Icons.badge_outlined,
                          _apellidoCtrl,
                          isTextoSoloLetras: true, // 🛡️ Solo letras
                        ),
                        const SizedBox(height: 15),
                        _buildInputField(
                          "Edad",
                          Icons.cake_outlined,
                          _edadCtrl,
                          isNumber: true, // 🛡️ Solo números
                          maxLength: 2, // 🛡️ Máximo 2 dígitos
                        ),
                        const SizedBox(height: 25),

                        // Botón Guardar
                        SizedBox(
                          width: double.infinity,
                          height: 55,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: accentColor,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                              elevation: 0,
                            ),
                            onPressed: _guardarRegistro,
                            child: Text(
                              "Guardar registro",
                              style: GoogleFonts.atkinsonHyperlegible(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.1,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 35),

                  Text(
                    "PERSONAL REGISTRADO",
                    style: GoogleFonts.atkinsonHyperlegible(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.5,
                      color: Colors.grey[600],
                    ),
                  ),
                  const SizedBox(height: 15),

                  StreamBuilder<List<CocineraModel>>(
                    stream: _cocineras,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (!snapshot.hasData || snapshot.data!.isEmpty) {
                        return Center(
                          child: Text(
                            "No hay personal registrado aún.",
                            style: GoogleFonts.atkinsonHyperlegible(
                              color: Colors.grey,
                            ),
                          ),
                        );
                      }

                      return Column(
                        children: snapshot.data!.map((c) {
                          return _buildCookCard(
                            id: c.id,
                            name: c.nombreCompleto,
                            comedor: "Comedor: ${c.comedor}",
                            edad: "${c.edad} años",
                            emoji: "🌿",
                          );
                        }).toList(),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --- INPUT CON VALIDACIÓN ESTRICTA ---
  Widget _buildInputField(
    String label,
    IconData icon,
    TextEditingController ctrl, {
    bool isNumber = false,
    bool isTextoSoloLetras = false,
    int? maxLength,
  }) {
    List<TextInputFormatter> formatters = [];

    if (isNumber) {
      formatters.add(FilteringTextInputFormatter.digitsOnly);
    } else if (isTextoSoloLetras) {
      formatters.add(
        FilteringTextInputFormatter.allow(RegExp(r'[a-zA-ZáéíóúÁÉÍÓÚñÑ\s]')),
      );
    }

    if (maxLength != null) {
      formatters.add(LengthLimitingTextInputFormatter(maxLength));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: GoogleFonts.atkinsonHyperlegible(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: accentColor.withValues(alpha: 0.7),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: ctrl,
          keyboardType: isNumber ? TextInputType.number : TextInputType.text,
          inputFormatters: formatters,
          style: GoogleFonts.atkinsonHyperlegible(
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            prefixIcon: Icon(
              icon,
              size: 20,
              color: darkGreen.withValues(alpha: 0.5),
            ),
            filled: true,
            fillColor: bgColor.withValues(alpha: 0.5),
            counterText: "",
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: accentColor, width: 1.5),
            ),
            contentPadding: const EdgeInsets.symmetric(
              vertical: 15,
              horizontal: 15,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCookCard({
    required String id,
    required String name,
    required String comedor,
    required String edad,
    required String emoji,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Center(
              child: Text(emoji, style: const TextStyle(fontSize: 22)),
            ),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: textDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  comedor,
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontSize: 14,
                    color: Colors.grey[600],
                  ),
                ),
                Text(
                  "Edad: $edad",
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontSize: 14,
                    color: Colors.grey[600],
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => _eliminarCocinera(id),
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: Colors.redAccent,
              size: 22,
            ),
          ),
        ],
      ),
    );
  }
}
