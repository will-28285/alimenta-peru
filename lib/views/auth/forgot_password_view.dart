import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/viewmodels/forgot_password_viewmodel.dart';

class ForgotPasswordView extends StatefulWidget {
  const ForgotPasswordView({super.key});

  @override
  State<ForgotPasswordView> createState() => _ForgotPasswordViewState();
}

class _ForgotPasswordViewState extends State<ForgotPasswordView> {
  final _emailController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  Future<void> _resetPassword() async {
    if (!_formKey.currentState!.validate()) return;
    final vm = context.read<ForgotPasswordViewModel>();
    final ok = await vm.enviarCorreo(_emailController.text.trim());
    if (!mounted) return;
    if (ok) {
      _mostrarExito();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(vm.errorMessage ?? 'Error al enviar el correo'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _mostrarExito() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          "Correo Enviado",
          style: GoogleFonts.atkinsonHyperlegible(fontWeight: FontWeight.bold),
        ),
        content: Text(
          "Revisa tu bandeja de entrada para restablecer tu clave.",
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context); // Cierra diálogo
              Navigator.pop(context); // Vuelve al login
            },
            child: const Text("Volver"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF4),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1B5E20),
        title: Text(
          "Recuperar Clave",
          style: GoogleFonts.atkinsonHyperlegible(),
        ),
        elevation: 0,
      ),
      body: Padding(
        padding: const EdgeInsets.all(30.0),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              const Icon(Icons.lock_reset, size: 80, color: Color(0xFF1B5E20)),
              const SizedBox(height: 20),
              Text(
                "Ingresa tu correo para recibir el enlace de recuperación",
                textAlign: TextAlign.center,
                style: GoogleFonts.atkinsonHyperlegible(
                  color: Colors.grey[700],
                ),
              ),
              const SizedBox(height: 30),
              TextFormField(
                controller: _emailController,
                decoration: InputDecoration(
                  hintText: "Email",
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(15),
                    borderSide: BorderSide.none,
                  ),
                ),
                validator: (v) => v!.isEmpty ? "Ingresa tu correo" : null,
              ),
              const SizedBox(height: 30),
              SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1B5E20),
                  ),
                  onPressed: context.watch<ForgotPasswordViewModel>().isLoading
                      ? null
                      : _resetPassword,
                  child: context.watch<ForgotPasswordViewModel>().isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text(
                          "Enviar correo",
                          style: TextStyle(color: Colors.white),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
