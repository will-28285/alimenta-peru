import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:alimentaperu_app/data/services/reserva_service.dart';

/// Liberación automática sin Cloud Functions (plan Spark): mientras la app
/// del personal (cocina o admin) está abierta, cada minuto libera al stock
/// las reservas no recogidas después de la hora de tolerancia y, una vez
/// por sesión, cierra los días anteriores como "no asistió".
///
/// Cada liberación es una transacción que revisa el estado: si dos
/// teléfonos la corren a la vez, la ración se libera una sola vez.
class ProcesadorReservas {
  ProcesadorReservas(
    this._reservas, {
    required String? Function() uid,
    DateTime Function()? reloj,
    this.cada = const Duration(minutes: 1),
  }) : _uid = uid,
       _reloj = reloj ?? DateTime.now;

  final ReservaService _reservas;
  final String? Function() _uid;
  final DateTime Function() _reloj;
  final Duration cada;

  Timer? _timer;
  bool _diasCerrados = false;
  bool _corriendo = false;

  bool get activo => _timer != null;

  void iniciar() {
    if (_timer != null) return;
    unawaited(revisar());
    _timer = Timer.periodic(cada, (_) => unawaited(revisar()));
  }

  void detener() {
    _timer?.cancel();
    _timer = null;
  }

  /// Una pasada. Devuelve cuántas reservas liberó hoy en esta pasada.
  Future<int> revisar() async {
    final uid = _uid();
    if (uid == null || _corriendo) return 0;
    _corriendo = true;
    try {
      final ahora = _reloj();
      if (!_diasCerrados) {
        final n = await _reservas.cerrarDiasAnteriores(por: uid, ahora: ahora);
        _diasCerrados = true;
        if (n > 0) debugPrint('Reservas: $n de días anteriores sin asistir');
      }
      final liberadas = await _reservas.liberarNoReclamadas(
        por: uid,
        ahora: ahora,
      );
      if (liberadas > 0) {
        debugPrint('Reservas: $liberadas liberadas por tolerancia');
      }
      return liberadas;
    } catch (e) {
      // Sin conexión o sin permiso: se intenta en la siguiente pasada.
      debugPrint('Reservas: no se pudo revisar la tolerancia ($e)');
      return 0;
    } finally {
      _corriendo = false;
    }
  }
}
