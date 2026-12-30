import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/data/models/reserva_model.dart';
import 'package:alimentaperu_app/data/models/reserva_racion.dart';
import 'package:alimentaperu_app/viewmodels/servicio_reservas_viewmodel.dart';
import 'package:alimentaperu_app/views/reservas/widgets_reservas.dart';

/// Control de mostrador y despacho (cocina): tablero en vivo, validación
/// por DNI y confirmación de la entrega con un toque.
class MostradorView extends StatefulWidget {
  const MostradorView({super.key});

  @override
  State<MostradorView> createState() => _MostradorViewState();
}

class _MostradorViewState extends State<MostradorView> {
  late final _vm = context.read<ServicioReservasViewModel>();
  // Una sola suscripción por pantalla (no se vuelve a escuchar al redibujar).
  late final _reservas = _vm.reservasHoy();
  late final _menus = _vm.menusHoy();

  final _dniCtrl = TextEditingController();
  final _dniFoco = FocusNode();
  final _scroll = ScrollController();
  String _dni = '';

  static const _verde = Color(0xFF1A4D2E);

  @override
  void dispose() {
    _dniCtrl.dispose();
    _dniFoco.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _hacer(Future<String?> accion, String exito) async {
    final error = await accion;
    if (!mounted) return;
    if (error == null) {
      // Confirmación con sonido y vibración para el mostrador.
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.click);
      avisar(context, exito);
    } else {
      HapticFeedback.vibrate();
      avisar(context, error, ok: false);
    }
  }

  void _irADni() {
    _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
    _dniFoco.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mostrador y despacho')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _irADni,
        icon: const Icon(Icons.badge_rounded),
        label: Text(
          'Validar por DNI',
          style: GoogleFonts.atkinsonHyperlegible(
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: StreamBuilder<List<MenuDelDia>>(
        stream: _menus,
        builder: (context, menusSnap) => StreamBuilder<List<ReservaRacion>>(
          stream: _reservas,
          builder: (context, snap) {
            if (snap.hasError || menusSnap.hasError) {
              return _mensaje(
                'No se pudo cargar el servicio de hoy. Revisa la conexión.',
                Icons.cloud_off,
              );
            }
            if (!snap.hasData || !menusSnap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final reservas = snap.data!;
            final menus = menusSnap.data!;
            final t = ServicioReservasViewModel.tablero(reservas, menus);
            final encontradas = ServicioReservasViewModel.buscarPorDni(
              reservas,
              _dni,
            );
            final pendientes = reservas
                .where((r) => EstadoReserva.porRecoger(r.estado))
                .toList();

            return ListView(
              controller: _scroll,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              children: [
                if (menus.isEmpty)
                  _aviso('Hoy todavía no se registró el menú.'),
                TableroCuatro(t),
                const SizedBox(height: 6),
                Text(
                  '${t.disponibles} raciones libres para quien llegue sin reserva',
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontSize: 15,
                    color: Colors.grey[700],
                  ),
                ),
                const SizedBox(height: 18),
                _titulo('VALIDAR POR DNI'),
                TextField(
                  controller: _dniCtrl,
                  focusNode: _dniFoco,
                  keyboardType: TextInputType.number,
                  maxLength: 8,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (v) => setState(() => _dni = v),
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 4,
                  ),
                  decoration: InputDecoration(
                    hintText: 'DNI del comensal',
                    hintStyle: GoogleFonts.atkinsonHyperlegible(
                      fontSize: 20,
                      letterSpacing: 0,
                    ),
                    prefixIcon: const Icon(Icons.badge_outlined),
                    suffixIcon: _dni.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            tooltip: 'Borrar',
                            onPressed: () => setState(() {
                              _dniCtrl.clear();
                              _dni = '';
                            }),
                          ),
                  ),
                ),
                if (_dni.isNotEmpty && encontradas.isEmpty)
                  _aviso(
                    _dni.length < 8
                        ? 'Sigue escribiendo el DNI…'
                        : 'No hay reservas de hoy con el DNI $_dni.',
                  ),
                for (final r in encontradas) _tarjeta(r, destacada: true),
                const SizedBox(height: 18),
                _titulo('POR RECOGER (${pendientes.length})'),
                if (pendientes.isEmpty)
                  _aviso('No quedan raciones reservadas por recoger.'),
                for (final r in pendientes)
                  if (!encontradas.contains(r)) _tarjeta(r),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _tarjeta(ReservaRacion r, {bool destacada = false}) {
    final vm = context.watch<ServicioReservasViewModel>();
    final ocupada = vm.ocupada(r.id);
    final puedeEntregar = EstadoReserva.puedePasar(
      r.estado,
      EstadoReserva.entregada,
    );
    final puedeValidar = EstadoReserva.puedePasar(
      r.estado,
      EstadoReserva.validada,
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: destacada
            ? const BorderSide(color: _verde, width: 2)
            : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    r.nombre,
                    style: GoogleFonts.atkinsonHyperlegible(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                EstadoChip(r.estado),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'DNI ${r.dni.isEmpty ? '—' : r.dni} · ${r.plato} · Ticket ${r.codigo}',
              style: GoogleFonts.atkinsonHyperlegible(
                fontSize: 15,
                color: Colors.grey[700],
              ),
            ),
            if (puedeEntregar || puedeValidar) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  if (puedeValidar) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: ocupada
                            ? null
                            : () => _hacer(
                                vm.validar(r.id),
                                'Llegada validada: ${r.nombre}',
                              ),
                        child: const Text('Validar llegada'),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: ocupada
                          ? null
                          : () => _hacer(
                              vm.entregar(r.id),
                              'Entrega confirmada: ${r.nombre}',
                            ),
                      icon: ocupada
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check_rounded),
                      label: const Text('Confirmar entrega'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _titulo(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      t,
      style: GoogleFonts.atkinsonHyperlegible(
        fontSize: 14,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.2,
        color: _verde,
      ),
    ),
  );

  Widget _aviso(String t) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(
      t,
      style: GoogleFonts.atkinsonHyperlegible(
        fontSize: 16,
        color: Colors.grey[700],
        fontWeight: FontWeight.bold,
      ),
    ),
  );

  Widget _mensaje(String texto, IconData icono) => Center(
    child: Padding(
      padding: const EdgeInsets.all(30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, size: 60, color: Colors.grey[400]),
          const SizedBox(height: 12),
          Text(
            texto,
            textAlign: TextAlign.center,
            style: GoogleFonts.atkinsonHyperlegible(fontSize: 17),
          ),
        ],
      ),
    ),
  );
}
