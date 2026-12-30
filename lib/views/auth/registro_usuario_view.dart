import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/viewmodels/registro_usuario_viewmodel.dart';

class RegistroUsuarioView extends StatefulWidget {
  const RegistroUsuarioView({super.key});

  @override
  State<RegistroUsuarioView> createState() => _RegistroUsuarioViewState();
}

class _RegistroUsuarioViewState extends State<RegistroUsuarioView> {
  final _formKey = GlobalKey<FormState>();
  bool _obscurePass = true;

  // Con Google el correo y la contraseña salen de la cuenta de Google.
  bool _conGoogle = false;

  // Controladores
  final _nombreCtrl = TextEditingController();
  final _apellidoCtrl = TextEditingController();
  final _dniCtrl = TextEditingController();
  final _edadCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  final List<String> _comedores = ['Comedor Villa El Salvador'];
  String? _comedorSeleccionado;

  // Ley N.° 29733: aceptación expresa del uso de los datos personales.
  bool _aceptaDatos = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final nombre = context
          .read<RegistroUsuarioViewModel>()
          .prepararDesdeSesion();
      if (!context.read<RegistroUsuarioViewModel>().completarGoogle) return;
      final partes = (nombre ?? '').trim().split(RegExp(r'\s+'));
      setState(() {
        _conGoogle = true;
        if (partes.first.isNotEmpty) _nombreCtrl.text = partes.first;
        if (partes.length > 1) _apellidoCtrl.text = partes.sublist(1).join(' ');
      });
    });
  }

  Future<void> _volverAlLogin() async {
    await context.read<RegistroUsuarioViewModel>().cancelarGoogle();
    if (mounted) Navigator.pushReplacementNamed(context, '/login');
  }

  Future<void> _ejecutarRegistro() async {
    setState(() => _conGoogle = false);
    if (!_formKey.currentState!.validate()) return;
    final vm = context.read<RegistroUsuarioViewModel>();
    final ok = await vm.registrar(
      nombre: _nombreCtrl.text,
      apellido: _apellidoCtrl.text,
      dni: _dniCtrl.text,
      edad: _edadCtrl.text,
      email: _emailCtrl.text,
      password: _passCtrl.text,
      comedor: _comedorSeleccionado,
      aceptaDatos: _aceptaDatos,
    );
    if (!mounted) return;
    if (ok) {
      // La guarda de rutas carga el rol de la cuenta recién creada.
      Navigator.pushReplacementNamed(context, '/comensal_dashboard');
    } else {
      _mostrarError(vm.errorMessage ?? 'Error al registrar');
    }
  }

  Future<void> _registrarConGoogle() async {
    setState(() => _conGoogle = true);
    if (!_formKey.currentState!.validate()) return;
    final vm = context.read<RegistroUsuarioViewModel>();
    final ok = await vm.registrarConGoogle(
      nombre: _nombreCtrl.text,
      apellido: _apellidoCtrl.text,
      dni: _dniCtrl.text,
      edad: _edadCtrl.text,
      comedor: _comedorSeleccionado,
      aceptaDatos: _aceptaDatos,
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pushReplacementNamed(context, '/comensal_dashboard');
    } else if (vm.errorMessage != null) {
      _mostrarError(vm.errorMessage!);
    }
  }

  void _mostrarError(String msg) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.red));
  }

  @override
  Widget build(BuildContext context) {
    final completarGoogle = context
        .watch<RegistroUsuarioViewModel>()
        .completarGoogle;
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF4),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // Cabecera Profesional (Sin la X)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.only(top: 60, bottom: 40),
              decoration: const BoxDecoration(
                color: Color(0xFF1B5E20),
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(40),
                  bottomRight: Radius.circular(40),
                ),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.person_add_rounded,
                    size: 50,
                    color: Colors.white,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    "Únete a Alimenta Perú",
                    style: GoogleFonts.atkinsonHyperlegible(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 20,
                      letterSpacing: 1.5,
                    ),
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(24.0),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (completarGoogle)
                      Container(
                        margin: const EdgeInsets.only(bottom: 20),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE8F5E9),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Entraste con Google '
                          '(${context.read<RegistroUsuarioViewModel>().correoGoogle ?? ''}). '
                          'Completa tus datos una sola vez para usar la app.',
                          style: GoogleFonts.atkinsonHyperlegible(fontSize: 16),
                        ),
                      ),
                    _buildLabel("Datos Personales"),
                    Row(
                      children: [
                        Expanded(
                          child: _buildInput(
                            _nombreCtrl,
                            "Nombre",
                            Icons.person_outline,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildInput(
                            _apellidoCtrl,
                            "Apellido",
                            Icons.person_outline,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 15),

                    // Campo DNI con validación
                    _buildInput(
                      _dniCtrl,
                      "DNI (8 dígitos)",
                      Icons.badge_outlined,
                      isNumber: true,
                      isDni: true,
                    ),

                    const SizedBox(height: 15),
                    _buildInput(
                      _edadCtrl,
                      "Edad",
                      Icons.cake_outlined,
                      isNumber: true,
                    ),

                    const SizedBox(height: 25),
                    _buildLabel("Ubicación"),
                    _buildDropdown(),

                    if (!completarGoogle) ...[
                      const SizedBox(height: 25),
                      _buildLabel("Cuenta"),
                      _buildInput(
                        _emailCtrl,
                        "Correo Electrónico",
                        Icons.email_outlined,
                        esCuenta: true,
                      ),
                      const SizedBox(height: 15),
                      _buildInput(
                        _passCtrl,
                        "Contraseña",
                        Icons.lock_outline,
                        isPass: true,
                        esCuenta: true,
                      ),
                    ],

                    const SizedBox(height: 15),
                    CheckboxListTile(
                      value: _aceptaDatos,
                      onChanged: (v) =>
                          setState(() => _aceptaDatos = v ?? false),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      activeColor: const Color(0xFF1B5E20),
                      title: Text(
                        'Acepto que el comedor use mis datos personales '
                        '(nombre, DNI y edad) para atenderme, según la '
                        'Ley N.° 29733.',
                        style: GoogleFonts.atkinsonHyperlegible(fontSize: 15),
                      ),
                    ),

                    const SizedBox(height: 15),

                    // Botón de Registro Principal
                    SizedBox(
                      width: double.infinity,
                      height: 55,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1B5E20),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                        ),
                        onPressed:
                            context.watch<RegistroUsuarioViewModel>().isLoading
                            ? null
                            : (completarGoogle
                                  ? _registrarConGoogle
                                  : _ejecutarRegistro),
                        child:
                            context.watch<RegistroUsuarioViewModel>().isLoading
                            ? const CircularProgressIndicator(
                                color: Colors.white,
                              )
                            : Text(
                                completarGoogle
                                    ? "Crear mi cuenta"
                                    : "Finalizar registro",
                                style: GoogleFonts.atkinsonHyperlegible(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                    ),

                    if (!completarGoogle) ...[
                      const SizedBox(height: 20),

                      // Separador
                      Row(
                        children: [
                          const Expanded(child: Divider()),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Text(
                              "O también",
                              style: GoogleFonts.atkinsonHyperlegible(
                                color: Colors.grey,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          const Expanded(child: Divider()),
                        ],
                      ),

                      const SizedBox(height: 20),

                      // Registro con la cuenta de Google
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Colors.grey),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                          ),
                          icon: const Icon(
                            Icons.account_circle,
                            color: Colors.redAccent,
                          ),
                          label: Text(
                            "Registrarse con Google",
                            style: GoogleFonts.atkinsonHyperlegible(
                              color: Colors.black87,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          onPressed:
                              context
                                  .watch<RegistroUsuarioViewModel>()
                                  .isLoading
                              ? null
                              : _registrarConGoogle,
                        ),
                      ),
                    ],

                    const SizedBox(height: 25),

                    // Volver al login
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          "¿Ya tienes una cuenta?",
                          style: GoogleFonts.atkinsonHyperlegible(
                            color: Colors.grey[600],
                          ),
                        ),
                        TextButton(
                          onPressed: _volverAlLogin,
                          child: Text(
                            "Inicia sesión",
                            style: GoogleFonts.atkinsonHyperlegible(
                              color: const Color(0xFF1B5E20),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLabel(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10, left: 5),
    child: Text(
      text,
      style: GoogleFonts.atkinsonHyperlegible(
        fontWeight: FontWeight.bold,
        color: Colors.green[900],
      ),
    ),
  );

  Widget _buildInput(
    TextEditingController ctrl,
    String hint,
    IconData icon, {
    bool isPass = false,
    bool isNumber = false,
    bool isDni = false,
    bool esCuenta = false,
  }) {
    return TextFormField(
      controller: ctrl,
      obscureText: isPass ? _obscurePass : false,
      keyboardType: isNumber ? TextInputType.number : TextInputType.text,
      inputFormatters: [
        if (isNumber) FilteringTextInputFormatter.digitsOnly,
        if (isDni) LengthLimitingTextInputFormatter(8),
      ],
      style: GoogleFonts.atkinsonHyperlegible(fontSize: 16),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon, color: const Color(0xFF639922), size: 20),
        suffixIcon: isPass
            ? IconButton(
                icon: Icon(
                  _obscurePass ? Icons.visibility : Icons.visibility_off,
                  color: Colors.grey,
                ),
                onPressed: () => setState(() => _obscurePass = !_obscurePass),
              )
            : null,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 15),
      ),
      validator: (v) {
        if (esCuenta && _conGoogle) return null;
        if (v == null || v.isEmpty) return "Obligatorio";
        if (isDni && v.length != 8) return "DNI de 8 dígitos";
        return null;
      },
    );
  }

  Widget _buildDropdown() {
    return DropdownButtonFormField<String>(
      decoration: InputDecoration(
        prefixIcon: const Icon(
          Icons.storefront,
          color: Color(0xFF639922),
          size: 20,
        ),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
      hint: Text(
        "Selecciona tu comedor",
        style: GoogleFonts.atkinsonHyperlegible(fontSize: 16),
      ),
      initialValue: _comedorSeleccionado,
      items: _comedores
          .map(
            (c) => DropdownMenuItem(
              value: c,
              child: Text(
                c,
                style: GoogleFonts.atkinsonHyperlegible(fontSize: 16),
              ),
            ),
          )
          .toList(),
      onChanged: (val) => setState(() => _comedorSeleccionado = val),
      validator: (v) => v == null ? "Selecciona un local" : null,
    );
  }
}
