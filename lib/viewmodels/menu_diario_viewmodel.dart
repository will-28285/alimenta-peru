import 'dart:async';
import 'package:flutter/material.dart';
import 'package:alimentaperu_app/data/models/reserva_model.dart';
import 'package:alimentaperu_app/data/models/reserva_racion.dart';
import 'package:alimentaperu_app/data/services/auth_service.dart';
import 'package:alimentaperu_app/data/services/connectivity_service.dart';
import 'package:alimentaperu_app/data/services/reserva_service.dart';

/// RF-08: menú del día, contador de raciones y reserva (máximo 2 al día).
class MenuDiarioViewModel extends ChangeNotifier {
  MenuDiarioViewModel(
    this._reservas,
    this._auth,
    this._connectivity, {
    DateTime Function()? reloj,
  }) : _reloj = reloj ?? DateTime.now;

  final ReservaService _reservas;
  final AuthService _auth;
  final ConnectivityService _connectivity;
  final DateTime Function() _reloj;

  StreamSubscription<MenuDelDia?>? _menuSub;
  StreamSubscription<int>? _conteoSub;
  StreamSubscription<HorarioReservas>? _horarioSub;
  StreamSubscription<FaltasComensal>? _faltasSub;

  DateTime ahora() => _reloj();

  HorarioReservas _horario = HorarioReservas.porDefecto;
  HorarioReservas get horario => _horario;

  FaltasComensal _faltas = const FaltasComensal(faltas: 0);
  FaltasComensal get faltas => _faltas;
  bool get bloqueado => _faltas.bloqueadoHasta != null;

  bool get reservaAbierta => _horario.reservaAbierta(_reloj());

  final Set<String> _liberando = {};
  bool liberando(String id) => _liberando.contains(id);

  bool _isLoading = true;
  bool get isLoading => _isLoading;

  bool _reservando = false;
  bool get reservando => _reservando;

  MenuDelDia? _menu;
  bool get hayMenu => _menu != null;
  String get platoPrincipal => _menu?.plato ?? 'No hay menú registrado hoy';
  int get racionesDisponibles => _menu?.raciones ?? 0;

  int _reservasHoy = 0;
  int get reservasHoy => _reservasHoy;
  int get reservasRestantes =>
      (ReservaService.maxReservasPorDia - _reservasHoy).clamp(0, 99);

  bool get puedeReservar =>
      hayMenu &&
      racionesDisponibles > 0 &&
      reservasRestantes > 0 &&
      reservaAbierta &&
      !bloqueado;

  /// Se llama al abrir la pantalla, ya con sesión iniciada: las reglas de
  /// Firestore rechazan lecturas anónimas.
  void escucharMenu() {
    _menuSub?.cancel();
    _conteoSub?.cancel();
    _horarioSub?.cancel();
    _faltasSub?.cancel();
    _isLoading = true;
    final ahora = _reloj();

    _menuSub = _reservas
        .menuDelDiaStream(ahora)
        .listen(
          (menu) {
            _menu = menu;
            _isLoading = false;
            notifyListeners();
          },
          onError: (_) {
            _isLoading = false;
            notifyListeners();
          },
        );

    _horarioSub = _reservas.horarioStream().listen((h) {
      _horario = h;
      notifyListeners();
    }, onError: (_) {});

    final uid = _auth.currentUid;
    if (uid != null) {
      _conteoSub = _reservas.reservasDelDiaStream(uid, ahora).listen((n) {
        _reservasHoy = n;
        notifyListeners();
      }, onError: (_) {});
      _faltasSub = _reservas.faltasStream(uid, ahora).listen((f) {
        _faltas = f;
        notifyListeners();
      }, onError: (_) {});
    }
  }

  /// Reservas del comensal de hoy, con su estado en vivo.
  Stream<List<ReservaRacion>> misReservasHoy() {
    final uid = _auth.currentUid;
    if (uid == null) return const Stream.empty();
    return _reservas.misReservasDelDia(uid, _reloj());
  }

  Stream<List<ReservaRacion>> historialReservas() {
    final uid = _auth.currentUid;
    if (uid == null) return const Stream.empty();
    return _reservas.historialStream(uid);
  }

  /// "No podré asistir": la ración vuelve al stock para otra familia.
  /// `null` = liberada; si no, el motivo.
  Future<String?> liberar(String reservaId) async {
    final uid = _auth.currentUid;
    if (uid == null) return 'Sesión no válida. Vuelve a ingresar.';
    if (!await _connectivity.isOnline) {
      return 'Sin conexión: liberar la ración necesita internet.';
    }
    _liberando.add(reservaId);
    notifyListeners();
    try {
      await _reservas.liberarVoluntaria(
        uid: uid,
        reservaId: reservaId,
        ahora: _reloj(),
        horario: _horario,
      );
      return null;
    } on ReservaException catch (e) {
      return e.mensaje;
    } catch (_) {
      return 'No se pudo liberar la ración. Intenta de nuevo.';
    } finally {
      _liberando.remove(reservaId);
      notifyListeners();
    }
  }

  /// `null` = reserva hecha; si no, el motivo para mostrar en la vista.
  Future<String?> reservar() async {
    final uid = _auth.currentUid;
    if (uid == null) return 'Sesión no válida. Vuelve a ingresar.';
    if (!hayMenu) return 'No hay menú registrado hoy.';
    if (racionesDisponibles <= 0) return 'Ya no quedan raciones de este menú.';
    if (reservasRestantes <= 0) {
      return 'Ya hiciste ${ReservaService.maxReservasPorDia} reservas hoy. '
          'Es el máximo por día.';
    }
    if (!reservaAbierta) {
      return 'Las reservas de hoy cerraron a las '
          '${HorarioReservas.hhmm(_horario.corteReserva)}.';
    }
    if (!await _connectivity.isOnline) {
      return 'Sin conexión: la reserva necesita internet.';
    }

    _reservando = true;
    notifyListeners();
    try {
      await _reservas.reservar(
        uid: uid,
        menuId: _menu!.id,
        ahora: _reloj(),
        horario: _horario,
      );
      return null;
    } on ReservaException catch (e) {
      return e.mensaje;
    } catch (_) {
      return 'No se pudo completar la reserva. Intenta de nuevo.';
    } finally {
      _reservando = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _menuSub?.cancel();
    _conteoSub?.cancel();
    _horarioSub?.cancel();
    _faltasSub?.cancel();
    super.dispose();
  }
}
