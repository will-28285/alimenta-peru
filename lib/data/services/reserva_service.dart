import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/fecha_lima.dart';
import 'package:alimentaperu_app/data/models/reserva_model.dart';
import 'package:alimentaperu_app/data/models/reserva_racion.dart';

class ReservaException implements Exception {
  const ReservaException(this.mensaje);
  final String mensaje;

  @override
  String toString() => mensaje;
}

/// Estado de faltas del comensal (NO_SHOW).
class FaltasComensal {
  const FaltasComensal({required this.faltas, this.bloqueadoHasta});

  /// Faltas de los últimos [ReservaService.ventanaFaltasDias] días.
  final int faltas;

  /// Último día AAAAMMDD de bloqueo; null si puede reservar.
  final int? bloqueadoHasta;
}

/// RF-08: reservas de raciones y su ciclo de vida (reservada → validada →
/// entregada, o liberada → reasignada / no asistió). No se cobra nada.
///
/// Cada cambio de estado es una transacción que mueve a la vez la reserva,
/// las raciones del menú y, si corresponde, las faltas del comensal: con
/// muchas personas reservando o liberando a la vez el contador del menú
/// siempre cuadra.
class ReservaService {
  ReservaService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  static const maxReservasPorDia = 2;

  /// Con [faltasParaBloqueo] faltas en [ventanaFaltasDias] días, el
  /// comensal no puede reservar durante [diasBloqueo] días.
  static const faltasParaBloqueo = 3;
  static const ventanaFaltasDias = 30;
  static const diasBloqueo = 7;

  static int diaLima(DateTime instante) => FechaLima.dia(instante);

  DocumentReference<Map<String, dynamic>> _usuario(String uid) =>
      _db.collection(Collections.usuarios).doc(uid);

  CollectionReference<Map<String, dynamic>> get _reservas =>
      _db.collection(Collections.reservas);

  /// Faltas del comensal, aparte de `usuarios`: el personal las registra
  /// sin poder leer los datos personales del comensal.
  DocumentReference<Map<String, dynamic>> _faltas(String uid) =>
      _db.collection(Collections.faltasComensal).doc(uid);

  DocumentReference<Map<String, dynamic>> get _horarioRef =>
      _db.collection(Collections.configuracion).doc('horario_reservas');

  // ── Horario ───────────────────────────────────────────────────

  Stream<HorarioReservas> horarioStream() =>
      _horarioRef.snapshots().map((d) => HorarioReservas.fromMap(d.data()));

  Future<HorarioReservas> horario() async {
    try {
      return HorarioReservas.fromMap((await _horarioRef.get()).data());
    } catch (_) {
      return HorarioReservas.porDefecto;
    }
  }

  /// Solo el admin (firestore.rules).
  Future<void> guardarHorario(HorarioReservas h) async {
    final error = h.validar();
    if (error != null) throw ReservaException(error);
    await _horarioRef.set(h.toMap());
  }

  // ── Menú del día ──────────────────────────────────────────────

  /// Menú registrado para el día de [ahora] (el más reciente si hay varios).
  Stream<MenuDelDia?> menuDelDiaStream(DateTime ahora) {
    final inicio = DateTime(ahora.year, ahora.month, ahora.day);
    final fin = inicio.add(const Duration(days: 1));
    return _db
        .collection(Collections.menues)
        .where('fecha', isGreaterThanOrEqualTo: Timestamp.fromDate(inicio))
        .where('fecha', isLessThan: Timestamp.fromDate(fin))
        .orderBy('fecha', descending: true)
        .limit(1)
        .snapshots()
        .map(
          (s) => s.docs.isEmpty ? null : MenuDelDia.fromFirestore(s.docs.first),
        );
  }

  /// Menús del día [dia] en vivo (raciones disponibles y reservadas). El
  /// personal los ve al instante cuando un comensal reserva.
  Stream<List<MenuDelDia>> menusDelDiaStream(DateTime dia) {
    final inicio = DateTime(dia.year, dia.month, dia.day);
    final fin = inicio.add(const Duration(days: 1));
    return _db
        .collection(Collections.menues)
        .where('fecha', isGreaterThanOrEqualTo: Timestamp.fromDate(inicio))
        .where('fecha', isLessThan: Timestamp.fromDate(fin))
        .snapshots()
        .map((s) => s.docs.map(MenuDelDia.fromFirestore).toList());
  }

  /// Total de raciones reservadas por los comensales el día [dia].
  Stream<int> reservadasDelDiaStream(DateTime dia) => menusDelDiaStream(
    dia,
  ).map((menus) => menus.fold(0, (t, m) => t + m.reservadas));

  // ── Lecturas de reservas ──────────────────────────────────────

  static List<ReservaRacion> _ordenar(Iterable<ReservaRacion> r) => r.toList()
    ..sort(
      (a, b) => (b.creada ?? DateTime(0)).compareTo(a.creada ?? DateTime(0)),
    );

  /// Todas las reservas del día de [ahora] (solo personal, firestore.rules).
  Stream<List<ReservaRacion>> reservasDelDiaTodas(DateTime ahora) => _reservas
      .where('dia', isEqualTo: diaLima(ahora))
      .snapshots()
      .map((s) => _ordenar(s.docs.map(ReservaRacion.fromFirestore)));

  /// Reservas del comensal del día de [ahora].
  Stream<List<ReservaRacion>> misReservasDelDia(String uid, DateTime ahora) =>
      _reservas
          .where('uid', isEqualTo: uid)
          .where('dia', isEqualTo: diaLima(ahora))
          .snapshots()
          .map((s) => _ordenar(s.docs.map(ReservaRacion.fromFirestore)));

  /// Últimas reservas del comensal (historial).
  Stream<List<ReservaRacion>> historialStream(String uid) => _reservas
      .where('uid', isEqualTo: uid)
      .snapshots()
      .map(
        (s) =>
            _ordenar(s.docs.map(ReservaRacion.fromFirestore)).take(30).toList(),
      );

  /// Reservas que el comensal ya hizo el día de [ahora].
  Stream<int> reservasDelDiaStream(String uid, DateTime ahora) {
    final hoy = diaLima(ahora);
    return _usuario(uid).snapshots().map((doc) {
      final data = doc.data() ?? {};
      if (data['diaReserva'] != hoy) return 0;
      return (data['conteoReservas'] as num?)?.toInt() ?? 0;
    });
  }

  /// Faltas y bloqueo del comensal, en vivo.
  Stream<FaltasComensal> faltasStream(String uid, DateTime ahora) =>
      _faltas(uid).snapshots().map((d) => faltasDe(d.data() ?? {}, ahora));

  static FaltasComensal faltasDe(Map<String, dynamic> u, DateTime ahora) {
    final hoy = diaLima(ahora);
    final desde = FechaLima.sumarDias(hoy, -ventanaFaltasDias);
    final faltas = ((u['faltas'] as List?) ?? const [])
        .whereType<num>()
        .where((d) => d > desde)
        .length;
    final hasta = (u['bloqueadoHasta'] as num?)?.toInt();
    return FaltasComensal(
      faltas: faltas,
      bloqueadoHasta: hasta != null && hasta >= hoy ? hasta : null,
    );
  }

  // ── Reservar (comensal) ───────────────────────────────────────

  /// Reserva una ración en una transacción: dos comensales no pueden tomar
  /// la misma última ración, y nadie pasa de [maxReservasPorDia] al día.
  /// Lanza [ReservaException] con el motivo si no se puede reservar.
  Future<String> reservar({
    required String uid,
    required String menuId,
    required DateTime ahora,
    HorarioReservas? horario,
  }) async {
    final h = horario ?? await this.horario();
    if (!h.reservaAbierta(ahora)) {
      throw ReservaException(
        'Las reservas de hoy cerraron a las '
        '${HorarioReservas.hhmm(h.corteReserva)}.',
      );
    }
    final hoy = diaLima(ahora);
    final menuRef = _db.collection(Collections.menues).doc(menuId);
    final userRef = _usuario(uid);
    final reservaRef = _reservas.doc();

    try {
      await _db.runTransaction((tx) async {
        final menuSnap = await tx.get(menuRef);
        final userSnap = await tx.get(userRef);
        final faltasSnap = await tx.get(_faltas(uid));

        if (!menuSnap.exists) {
          throw const ReservaException('Este menú ya no está disponible.');
        }
        final menu = menuSnap.data()!;
        final fechaMenu = menu['fecha'];
        if (fechaMenu is! Timestamp || diaLima(fechaMenu.toDate()) != hoy) {
          throw const ReservaException('Solo puedes reservar el menú de hoy.');
        }
        final raciones = (menu['raciones'] as num?) ?? 0;
        if (raciones <= 0) {
          throw const ReservaException('Ya no quedan raciones de este menú.');
        }
        if (!userSnap.exists) {
          throw const ReservaException('Tu cuenta no está registrada.');
        }
        final usuario = userSnap.data()!;
        final bloqueo = faltasDe(faltasSnap.data() ?? {}, ahora).bloqueadoHasta;
        if (bloqueo != null) {
          throw ReservaException(
            'Tienes $faltasParaBloqueo faltas sin avisar en los últimos '
            '$ventanaFaltasDias días. Podrás reservar desde el '
            '${_ddmm(FechaLima.sumarDias(bloqueo, 1))}.',
          );
        }
        final hechasHoy = usuario['diaReserva'] == hoy
            ? (usuario['conteoReservas'] as num?)?.toInt() ?? 0
            : 0;
        if (hechasHoy >= maxReservasPorDia) {
          throw const ReservaException(
            'Ya hiciste $maxReservasPorDia reservas hoy. Es el máximo por día.',
          );
        }

        // `reservadas` alimenta el contador del personal y `_sync_ts` hace
        // que los teléfonos descarguen el cambio en la siguiente pasada.
        tx.update(menuRef, {
          'raciones': raciones - 1,
          'reservadas': ((menu['reservadas'] as num?)?.toInt() ?? 0) + 1,
          '_sync_ts': FieldValue.serverTimestamp(),
        });
        tx.update(userRef, {
          'conteoReservas': hechasHoy + 1,
          'diaReserva': hoy,
          'ultimoMenuReservado': menuId,
        });
        final nombre = '${usuario['nombre'] ?? ''} ${usuario['apellido'] ?? ''}'
            .trim();
        tx.set(reservaRef, {
          'uid': uid,
          'nombre': nombre.isEmpty ? 'Comensal' : nombre,
          'dni': (usuario['dni'] ?? '').toString(),
          'menuId': menuId,
          'plato': menu['plato'] ?? 'Menú del día',
          'dia': hoy,
          'estado': EstadoReserva.reservada,
          'creada': FieldValue.serverTimestamp(),
          'actualizada': FieldValue.serverTimestamp(),
        });
      });
    } on ReservaException {
      rethrow;
    } catch (_) {
      // Con la señal inestable la transacción puede guardarse en el servidor
      // y aun así fallar la respuesta. Si la reserva quedó, se informa como
      // hecha: así la persona no reserva dos veces sin querer.
      if (await _existeEnServidor(reservaRef)) return reservaRef.id;
      rethrow;
    }
    return reservaRef.id;
  }

  Future<bool> _existeEnServidor(DocumentReference ref) async {
    for (var i = 0; i < 3; i++) {
      try {
        final d = await ref
            .get(const GetOptions(source: Source.server))
            .timeout(const Duration(seconds: 5));
        return d.exists;
      } catch (_) {
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
    return false;
  }

  // ── Liberar (comensal) ────────────────────────────────────────

  /// El comensal no podrá asistir: la ración vuelve de inmediato al stock.
  /// Solo antes del corte de liberación.
  Future<void> liberarVoluntaria({
    required String uid,
    required String reservaId,
    required DateTime ahora,
    HorarioReservas? horario,
  }) async {
    final h = horario ?? await this.horario();
    if (!h.liberacionAbierta(ahora)) {
      throw ReservaException(
        'Solo se puede liberar hasta las '
        '${HorarioReservas.hhmm(h.corteLiberacion)}.',
      );
    }
    await _cambiarEstado(
      reservaId: reservaId,
      a: EstadoReserva.liberadaVoluntaria,
      ahora: ahora,
      por: uid,
      validar: (r) {
        if (r['uid'] != uid) {
          throw const ReservaException('Esta reserva no es tuya.');
        }
      },
    );
  }

  // ── Mostrador (cocina) ────────────────────────────────────────

  /// Validación en el mostrador (por DNI).
  Future<void> validar({
    required String reservaId,
    required String por,
    required DateTime ahora,
  }) => _cambiarEstado(
    reservaId: reservaId,
    a: EstadoReserva.validada,
    ahora: ahora,
    por: por,
  );

  /// Ración servida y confirmada (desde reservada o validada).
  Future<void> entregar({
    required String reservaId,
    required String por,
    required DateTime ahora,
  }) => _cambiarEstado(
    reservaId: reservaId,
    a: EstadoReserva.entregada,
    ahora: ahora,
    por: por,
  );

  // ── Liberación por tolerancia y cierre (cocina o admin) ───────

  /// Libera al stock las reservas de hoy aún no recogidas después de la
  /// hora de tolerancia, y cuenta la falta a cada comensal. Devuelve
  /// cuántas liberó. Antes de la tolerancia no hace nada, salvo [forzar].
  Future<int> liberarNoReclamadas({
    required String por,
    required DateTime ahora,
    HorarioReservas? horario,
    bool forzar = false,
  }) async {
    final h = horario ?? await this.horario();
    if (!forzar && !h.toleranciaVencida(ahora)) return 0;
    final pendientes = await _reservas
        .where('dia', isEqualTo: diaLima(ahora))
        .where('estado', isEqualTo: EstadoReserva.reservada)
        .get();
    var liberadas = 0;
    for (final d in pendientes.docs) {
      try {
        await _cambiarEstado(
          reservaId: d.id,
          a: EstadoReserva.liberadaPorTolerancia,
          ahora: ahora,
          por: por,
          contarFalta: true,
        );
        liberadas++;
      } on ReservaException {
        continue; // otro teléfono ya la cambió
      }
    }
    return liberadas;
  }

  /// Cierra los días anteriores: lo que nadie recogió ni liberó queda como
  /// "no asistió" (y cuenta la falta si aún no se contó). Devuelve cuántas
  /// cerró.
  Future<int> cerrarDiasAnteriores({
    required String por,
    required DateTime ahora,
  }) async {
    final hoy = diaLima(ahora);
    final abiertas = await _reservas
        .where(
          'estado',
          whereIn: [
            EstadoReserva.reservada,
            EstadoReserva.liberadaPorTolerancia,
          ],
        )
        .get();
    var cerradas = 0;
    for (final d in abiertas.docs) {
      if (((d.data()['dia'] as num?)?.toInt() ?? hoy) >= hoy) continue;
      try {
        await _cambiarEstado(
          reservaId: d.id,
          a: EstadoReserva.noShowPenalizado,
          ahora: ahora,
          por: por,
          contarFalta: d.data()['penalizada'] != true,
          moverStock: false,
        );
        cerradas++;
      } on ReservaException {
        continue;
      }
    }
    return cerradas;
  }

  /// Entrega una ración liberada a una persona de la fila de espera. Toma
  /// la liberación más antigua del día. Devuelve el id de la reserva
  /// reasignada.
  Future<String> reasignarAEspera({
    required String nombre,
    String dni = '',
    required String por,
    required DateTime ahora,
  }) async {
    final limpio = nombre.trim();
    if (limpio.isEmpty) {
      throw const ReservaException('Escribe el nombre de la persona.');
    }
    if (dni.trim().isNotEmpty && !RegExp(r'^\d{8}$').hasMatch(dni.trim())) {
      throw const ReservaException('El DNI debe tener 8 dígitos.');
    }
    final liberadas =
        (await _reservas.where('dia', isEqualTo: diaLima(ahora)).get()).docs
            .where((d) => EstadoReserva.liberada(d.data()['estado'] as String))
            .toList()
          ..sort((a, b) {
            final ta = a.data()['actualizada'], tb = b.data()['actualizada'];
            if (ta is! Timestamp || tb is! Timestamp) return 0;
            return ta.compareTo(tb);
          });
    for (final d in liberadas) {
      try {
        await _cambiarEstado(
          reservaId: d.id,
          a: EstadoReserva.reasignadaEspera,
          ahora: ahora,
          por: por,
          extra: {
            'asignadaA': {'nombre': limpio, 'dni': dni.trim()},
          },
        );
        return d.id;
      } on _SinRacionEnStock {
        throw const ReservaException(
          'Las raciones liberadas ya se volvieron a reservar: no queda '
          'ninguna en el stock para la fila de espera.',
        );
      } on ReservaException {
        continue;
      }
    }
    throw const ReservaException(
      'Todavía no hay raciones liberadas para la fila de espera.',
    );
  }

  // ── Transición genérica ───────────────────────────────────────

  /// Cambia el estado en una transacción, con los movimientos del menú:
  /// - liberar: la ración vuelve al stock (raciones +1, reservadas −1).
  /// - reasignar: sale del stock (raciones −1).
  /// - entregar: deja de estar pendiente (reservadas −1, entregadas +1).
  Future<void> _cambiarEstado({
    required String reservaId,
    required String a,
    required DateTime ahora,
    required String por,
    bool contarFalta = false,
    bool moverStock = true,
    Map<String, dynamic> extra = const {},
    void Function(Map<String, dynamic> reserva)? validar,
  }) async {
    final reservaRef = _reservas.doc(reservaId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(reservaRef);
      if (!snap.exists) {
        throw const ReservaException('La reserva ya no existe.');
      }
      final r = snap.data()!;
      final de = r['estado'] as String? ?? EstadoReserva.reservada;
      if (!EstadoReserva.puedePasar(de, a)) {
        throw ReservaException(
          'La reserva ya está "${EstadoReserva.etiqueta(de)}".',
        );
      }
      validar?.call(r);
      if (moverStock &&
          r['dia'] != diaLima(ahora) &&
          a != EstadoReserva.noShowPenalizado) {
        throw const ReservaException('La reserva no es de hoy.');
      }

      final menuRef = _db
          .collection(Collections.menues)
          .doc(r['menuId'] as String? ?? '_');
      final faltasRef = _faltas(r['uid'] as String? ?? '_');
      final menuSnap = moverStock ? await tx.get(menuRef) : null;
      final faltasSnap = contarFalta ? await tx.get(faltasRef) : null;

      // Escrituras (después de todas las lecturas).
      if (menuSnap != null && menuSnap.exists) {
        final m = menuSnap.data()!;
        int n(String k) => (m[k] as num?)?.toInt() ?? 0;
        final cambios = <String, dynamic>{};
        if (EstadoReserva.liberada(a)) {
          cambios['raciones'] = n('raciones') + 1;
          cambios['reservadas'] = (n('reservadas') - 1).clamp(0, 1 << 30);
          cambios['liberadas'] = n('liberadas') + 1;
          cambios['ultimaLiberacion'] = reservaId;
        } else if (a == EstadoReserva.reasignadaEspera) {
          if (n('raciones') <= 0) throw const _SinRacionEnStock();
          cambios['raciones'] = n('raciones') - 1;
          cambios['reasignadas'] = n('reasignadas') + 1;
        } else if (a == EstadoReserva.entregada) {
          cambios['reservadas'] = (n('reservadas') - 1).clamp(0, 1 << 30);
          cambios['entregadas'] = n('entregadas') + 1;
        }
        if (cambios.isNotEmpty) {
          cambios['_sync_ts'] = FieldValue.serverTimestamp();
          tx.update(menuRef, cambios);
        }
      }
      if (faltasSnap != null) {
        tx.set(faltasRef, {
          'uid': r['uid'],
          ...faltaRegistrada(
            faltasSnap.data() ?? {},
            r['dia'] as int? ?? diaLima(ahora),
            ahora,
          ),
          // merge: un bloqueo vigente no se pierde al sumar otra falta.
        }, SetOptions(merge: true));
      }
      tx.update(reservaRef, {
        'estado': a,
        'actualizada': FieldValue.serverTimestamp(),
        if (contarFalta) 'penalizada': true,
        if (EstadoReserva.liberada(a))
          'liberada': a == EstadoReserva.liberadaVoluntaria
              ? 'voluntaria'
              : 'tolerancia',
        'historial': FieldValue.arrayUnion([
          {'de': de, 'a': a, 'por': por, 'en': Timestamp.fromDate(ahora)},
        ]),
        ...extra,
      });
    });
  }

  /// Documento de faltas al sumar una falta del día [dia]: guarda las de
  /// los últimos [ventanaFaltasDias] días y, al llegar a
  /// [faltasParaBloqueo], lo bloquea [diasBloqueo] días.
  static Map<String, dynamic> faltaRegistrada(
    Map<String, dynamic> usuario,
    int dia,
    DateTime ahora,
  ) {
    final hoy = diaLima(ahora);
    final desde = FechaLima.sumarDias(hoy, -ventanaFaltasDias);
    final faltas = {
      ...((usuario['faltas'] as List?) ?? const []).whereType<num>().map(
        (d) => d.toInt(),
      ),
      dia,
    }.where((d) => d > desde).toList()..sort();
    return {
      'faltas': faltas,
      if (faltas.length >= faltasParaBloqueo)
        'bloqueadoHasta': FechaLima.sumarDias(hoy, diasBloqueo),
    };
  }

  static String _ddmm(int dia) =>
      '${(dia % 100).toString().padLeft(2, '0')}/'
      '${(dia ~/ 100 % 100).toString().padLeft(2, '0')}';
}

class _SinRacionEnStock implements Exception {
  const _SinRacionEnStock();
}
