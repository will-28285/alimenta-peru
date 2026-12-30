import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/data/roles.dart';
import 'package:alimentaperu_app/viewmodels/login_viewmodel.dart';

/// Muestra [child] solo si el rol de la sesión puede abrir [ruta].
/// La protección real de los datos está en firestore.rules; esto evita
/// que la usuaria llegue a pantallas que no le corresponden.
class RutaProtegida extends StatefulWidget {
  const RutaProtegida({super.key, required this.ruta, required this.child});

  final String ruta;
  final Widget child;

  @override
  State<RutaProtegida> createState() => _RutaProtegidaState();
}

class _RutaProtegidaState extends State<RutaProtegida> {
  bool _cargando = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _verificarSesion());
  }

  Future<void> _verificarSesion() async {
    final vm = context.read<LoginViewModel>();
    if (vm.rol != null) return;
    if (vm.currentUser == null) {
      _irA('/login');
      return;
    }
    setState(() => _cargando = true);
    final ruta = await vm.rutaSegunSesion();
    if (!mounted) return;
    setState(() => _cargando = false);
    if (vm.rol == null) _irA(ruta);
  }

  void _irA(String ruta) {
    Navigator.of(context).pushNamedAndRemoveUntil(ruta, (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<LoginViewModel>();
    if (vm.rol == null || _cargando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (vm.puedeAcceder(widget.ruta)) return widget.child;
    return _SinPermiso(panel: Roles.panelDe(vm.rol!));
  }
}

class _SinPermiso extends StatelessWidget {
  const _SinPermiso({required this.panel});

  final String panel;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF0F4F1),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(
                Icons.lock_outline,
                size: 64,
                color: Color(0xFF1A4D2E),
              ),
              const SizedBox(height: 20),
              Text(
                'No tienes permiso para ver esta pantalla',
                textAlign: TextAlign.center,
                style: GoogleFonts.atkinsonHyperlegible(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF1C3326),
                ),
              ),
              const SizedBox(height: 28),
              SizedBox(
                height: 56,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1A4D2E),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => Navigator.of(
                    context,
                  ).pushNamedAndRemoveUntil(panel, (_) => false),
                  child: Text(
                    'Ir a mi panel',
                    style: GoogleFonts.atkinsonHyperlegible(fontSize: 18),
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
