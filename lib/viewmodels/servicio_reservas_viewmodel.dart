import 'package:flutter/material.dart';
import 'package:alimentaperu_app/data/models/reserva_model.dart';
import 'package:alimentaperu_app/data/models/reserva_racion.dart';
import 'package:alimentaperu_app/data/services/auth_service.dart';
import 'package:alimentaperu_app/data/services/connectivity_service.dart';
import 'package:alimentaperu_app/data/services/reserva_service.dart';

/// Servicio de raciones del día para el personal: mostrador de la cocina
/// (validar por DNI y confirmar la entrega) y monitor del admin (liberación
/// por tolerancia, fila de espera y horario).
class ServicioReservasViewModel extends ChangeNotifier {
  ServicioReservasViewModel(
    this._reservas,
    this._auth,
    this._connectivity, {
    DateTime Function()? reloj,
  }) : _reloj = reloj ?? DateTime.now;

  final ReservaService _reservas;
  final AuthService _auth;
  final ConnectivityService _connectivity;
  final DateTime Function() _reloj;

  DateTime ahora() => _reloj();

  /// Ids de reservas con una acción en curso (para deshabilitar botones).
  final Set<String> _ocupadas = {};
  bool ocupada(String id) => _ocupadas.contains(id);

  bool _trabajando = false;
  bool get trabajando => _trabajando;

  Stream<List<ReservaRacion>> reservasHoy() =>
      _reservas.reservasDelDiaTodas(_reloj());

  Stream<List<MenuDelDia>> menusHoy() => _reservas.menusDelDiaStream(_reloj());

  Stream<HorarioReservas> horario() => _reservas.horarioStream();

  /// Tablero del servicio con todos los menús del día.
  static TableroServicio tablero(
    List<ReservaRacion> reservas,
    List<MenuDelDia> menus,
  ) {
    final disponibles = menus.fold<int>(0, (t, m) => t + m.raciones);
    final conPreparadas = menus.every((m) => m.preparadas != null);
    return TableroServicio.calcular(
      reservas: reservas,
      disponibles: disponibles,
      preparadas: menus.isNotEmpty && conPreparadas
          ? menus.fold<int>(0, (t, m) => t + m.preparadas!)
          : null,
    );
  }

  /// Reservas del DNI (o de un DNI que empieza así), las pendientes primero.
  static List<ReservaRacion> buscarPorDni(
    List<ReservaRacion> reservas,
    String dni,
  ) {
    final d = dni.trim();
    if (d.isEmpty) return const [];
    return reservas.where((r) => r.dni.startsWith(d)).toList()..sort((a, b) {
      final pa = EstadoReserva.porRecoger(a.estado) ? 0 : 1;
      final pb = EstadoReserva.porRecoger(b.estado) ? 0 : 1;
      return pa.compareTo(pb);
    });
  }

  // ── Acciones (devuelven el error para la usuaria, o null) ─────

  Future<String?> validar(String reservaId) => _enReserva(
    reservaId,
    (uid) => _reservas.validar(reservaId: reservaId, por: uid, ahora: _reloj()),
  );

  Future<String?> entregar(String reservaId) => _enReserva(
    reservaId,
    (uid) =>
        _reservas.entregar(reservaId: reservaId, por: uid, ahora: _reloj()),
  );

  /// Libera ya las no reclamadas (solo después de la tolerancia).
  /// Devuelve el mensaje para mostrar.
  Future<String> liberarNoReclamadas(HorarioReservas h) async {
    if (!h.toleranciaVencida(_reloj())) {
      return 'Se podrá liberar desde las ${HorarioReservas.hhmm(h.tolerancia)}.';
    }
    String? resultado;
    final error = await _accion((uid) async {
      final n = await _reservas.liberarNoReclamadas(
        por: uid,
        ahora: _reloj(),
        horario: h,
      );
      resultado = switch (n) {
        0 => 'No hay raciones por liberar.',
        1 => 'Se liberó 1 ración al stock.',
        _ => 'Se liberaron $n raciones al stock.',
      };
    });
    return error ?? resultado!;
  }

  Future<String?> reasignar({required String nombre, String dni = ''}) =>
      _accion(
        (uid) => _reservas.reasignarAEspera(
          nombre: nombre,
          dni: dni,
          por: uid,
          ahora: _reloj(),
        ),
      );

  Future<String?> guardarHorario(HorarioReservas h) =>
      _accion((_) => _reservas.guardarHorario(h));

  Future<String?> _enReserva(
    String id,
    Future<void> Function(String uid) accion,
  ) async {
    if (_ocupadas.contains(id)) return null;
    _ocupadas.add(id);
    notifyListeners();
    try {
      return await _accion(accion);
    } finally {
      _ocupadas.remove(id);
      notifyListeners();
    }
  }

  Future<String?> _accion(Future<void> Function(String uid) accion) async {
    final uid = _auth.currentUid;
    if (uid == null) return 'Sesión no válida. Vuelve a ingresar.';
    if (!await _connectivity.isOnline) {
      return 'Sin conexión: esta acción necesita internet.';
    }
    _trabajando = true;
    notifyListeners();
    try {
      await accion(uid);
      return null;
    } on ReservaException catch (e) {
      return e.mensaje;
    } catch (_) {
      return 'No se pudo completar. Revisa la conexión e intenta de nuevo.';
    } finally {
      _trabajando = false;
      notifyListeners();
    }
  }
}
