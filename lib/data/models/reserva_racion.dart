import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:alimentaperu_app/data/fecha_lima.dart';

/// Estados de una reserva de ración (ciclo de vida determinístico).
///
/// ```
/// RESERVADA ──► VALIDADA ──► ENTREGADA
///    │
///    ├──► LIBERADA_VOLUNTARIA ─────┐
///    ├──► LIBERADA_POR_TOLERANCIA ─┼──► REASIGNADA_ESPERA
///    │              │              │
///    └──────────────┴──► NO_SHOW_PENALIZADO (cierre del día)
/// ```
class EstadoReserva {
  /// El comensal reservó antes de la hora de corte; la ración se aparta.
  static const reservada = 'RESERVADA';

  /// La cocinera validó su llegada en el mostrador (por DNI).
  static const validada = 'VALIDADA';

  /// Ración servida y confirmada.
  static const entregada = 'ENTREGADA';

  /// El comensal canceló a tiempo; la ración vuelve al stock.
  static const liberadaVoluntaria = 'LIBERADA_VOLUNTARIA';

  /// Pasó la hora de tolerancia sin que llegara; la ración vuelve al stock.
  static const liberadaPorTolerancia = 'LIBERADA_POR_TOLERANCIA';

  /// Ración liberada entregada a una persona en la fila de espera.
  static const reasignadaEspera = 'REASIGNADA_ESPERA';

  /// No asistió ni liberó: cuenta como falta.
  static const noShowPenalizado = 'NO_SHOW_PENALIZADO';

  static const todos = [
    reservada,
    validada,
    entregada,
    liberadaVoluntaria,
    liberadaPorTolerancia,
    reasignadaEspera,
    noShowPenalizado,
  ];

  /// Transiciones permitidas. Cualquier otra se rechaza.
  static const transiciones = <String, Set<String>>{
    reservada: {
      validada,
      entregada,
      liberadaVoluntaria,
      liberadaPorTolerancia,
      noShowPenalizado,
    },
    validada: {entregada},
    liberadaVoluntaria: {reasignadaEspera},
    liberadaPorTolerancia: {reasignadaEspera, noShowPenalizado},
    entregada: {},
    reasignadaEspera: {},
    noShowPenalizado: {},
  };

  static bool puedePasar(String de, String a) =>
      transiciones[de]?.contains(a) ?? false;

  /// Ración apartada que aún falta recoger.
  static bool porRecoger(String e) => e == reservada || e == validada;

  /// Ración que volvió al stock.
  static bool liberada(String e) =>
      e == liberadaVoluntaria || e == liberadaPorTolerancia;

  /// Ración que alguien comió.
  static bool servida(String e) => e == entregada || e == reasignadaEspera;

  static String etiqueta(String e) => switch (e) {
    reservada => 'Reservada',
    validada => 'Validada en mostrador',
    entregada => 'Entregada',
    liberadaVoluntaria => 'Liberada por el comensal',
    liberadaPorTolerancia => 'Liberada por tolerancia',
    reasignadaEspera => 'Entregada a persona en espera',
    noShowPenalizado => 'No asistió',
    _ => e,
  };
}

/// Horario del servicio en minutos desde la medianoche (hora de Lima).
/// Se guarda en `Configuracion/horario_reservas`; firestore.rules usa los
/// mismos valores con la hora del servidor.
class HorarioReservas {
  const HorarioReservas({
    this.corteReserva = 11 * 60,
    this.corteLiberacion = 12 * 60 + 30,
    this.inicioRecojo = 12 * 60,
    this.tolerancia = 13 * 60 + 30,
  });

  /// Hasta esta hora se puede reservar (11:00).
  final int corteReserva;

  /// Hasta esta hora el comensal puede liberar su ración (12:30).
  final int corteLiberacion;

  /// Desde esta hora se recoge (12:00).
  final int inicioRecojo;

  /// Hora límite de recojo; después se libera lo no reclamado (13:30).
  final int tolerancia;

  static const porDefecto = HorarioReservas();

  /// Minutos desde la medianoche en Lima.
  static int minutosLima(DateTime instante) {
    final t = instante.toUtc().subtract(const Duration(hours: 5));
    return t.hour * 60 + t.minute;
  }

  bool reservaAbierta(DateTime ahora) => minutosLima(ahora) < corteReserva;
  bool liberacionAbierta(DateTime ahora) =>
      minutosLima(ahora) < corteLiberacion;
  bool toleranciaVencida(DateTime ahora) => minutosLima(ahora) >= tolerancia;

  /// Minutos que le quedan al comensal para recoger (0 si ya pasó).
  int minutosParaReclamar(DateTime ahora) =>
      (tolerancia - minutosLima(ahora)).clamp(0, 24 * 60);

  static String hhmm(int minutos) =>
      '${(minutos ~/ 60).toString().padLeft(2, '0')}:'
      '${(minutos % 60).toString().padLeft(2, '0')}';

  /// Horas válidas y en orden: reserva ≤ liberación ≤ tolerancia y el
  /// recojo empieza antes de la tolerancia.
  String? validar() {
    bool ok(int m) => m >= 0 && m < 24 * 60;
    if (![corteReserva, corteLiberacion, inicioRecojo, tolerancia].every(ok)) {
      return 'Las horas deben estar entre 00:00 y 23:59.';
    }
    if (corteReserva > corteLiberacion) {
      return 'El corte de reservas debe ser antes del corte para liberar.';
    }
    if (corteLiberacion > tolerancia || inicioRecojo >= tolerancia) {
      return 'La hora de tolerancia debe ser la última.';
    }
    return null;
  }

  factory HorarioReservas.fromMap(Map<String, dynamic>? m) {
    int v(String k, int d) => (m?[k] as num?)?.toInt() ?? d;
    const d = porDefecto;
    return HorarioReservas(
      corteReserva: v('corteReserva', d.corteReserva),
      corteLiberacion: v('corteLiberacion', d.corteLiberacion),
      inicioRecojo: v('inicioRecojo', d.inicioRecojo),
      tolerancia: v('tolerancia', d.tolerancia),
    );
  }

  Map<String, dynamic> toMap() => {
    'corteReserva': corteReserva,
    'corteLiberacion': corteLiberacion,
    'inicioRecojo': inicioRecojo,
    'tolerancia': tolerancia,
  };
}

/// Una ración reservada (colección `reservas`).
class ReservaRacion {
  const ReservaRacion({
    required this.id,
    required this.uid,
    required this.nombre,
    required this.dni,
    required this.menuId,
    required this.plato,
    required this.dia,
    required this.estado,
    this.creada,
    this.actualizada,
    this.penalizada = false,
    this.asignadaNombre,
    this.asignadaDni,
  });

  final String id;
  final String uid;
  final String nombre;
  final String dni;
  final String menuId;
  final String plato;

  /// Día de Lima, AAAAMMDD.
  final int dia;
  final String estado;
  final DateTime? creada;
  final DateTime? actualizada;

  /// Contó como falta del comensal.
  final bool penalizada;

  /// Persona de la fila de espera que recibió la ración liberada.
  final String? asignadaNombre;
  final String? asignadaDni;

  /// Código corto para el ticket (los 6 primeros caracteres del id).
  String get codigo =>
      id.length <= 6 ? id.toUpperCase() : id.substring(0, 6).toUpperCase();

  factory ReservaRacion.fromFirestore(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>? ?? {};
    DateTime? fecha(Object? v) => v is Timestamp ? v.toDate() : null;
    final asignada = d['asignadaA'] as Map<String, dynamic>?;
    return ReservaRacion(
      id: doc.id,
      uid: d['uid'] as String? ?? '',
      nombre: d['nombre'] as String? ?? 'Comensal',
      dni: (d['dni'] ?? '').toString(),
      menuId: d['menuId'] as String? ?? '',
      plato: d['plato'] as String? ?? 'Menú del día',
      dia: (d['dia'] as num?)?.toInt() ?? 0,
      estado: d['estado'] as String? ?? EstadoReserva.reservada,
      creada: fecha(d['creada']),
      actualizada: fecha(d['actualizada']),
      penalizada: d['penalizada'] == true,
      asignadaNombre: asignada?['nombre'] as String?,
      asignadaDni: asignada?['dni'] as String?,
    );
  }

  bool esDeHoy(DateTime ahora) => dia == FechaLima.dia(ahora);
}

/// Resumen del servicio del día para el tablero en vivo.
class TableroServicio {
  const TableroServicio({
    required this.preparadas,
    required this.disponibles,
    required this.servidas,
    required this.porRecoger,
    required this.liberadas,
    required this.reasignadas,
    required this.noShow,
  });

  /// Platos cocinados.
  final int preparadas;

  /// Raciones sin reservar (incluye las liberadas que volvieron al stock).
  final int disponibles;
  final int servidas;
  final int porRecoger;

  /// Liberadas hoy (voluntarias + por tolerancia), reasignadas o no.
  final int liberadas;
  final int reasignadas;
  final int noShow;

  /// Porcentaje de raciones liberadas que se rescataron para alguien de la
  /// fila de espera (desperdicio cero). Null si no se liberó ninguna.
  double? get porcentajeRescate =>
      liberadas == 0 ? null : reasignadas * 100 / liberadas;

  static TableroServicio calcular({
    required List<ReservaRacion> reservas,
    required int disponibles,
    int? preparadas,
  }) {
    var servidas = 0, porRecoger = 0, liberadas = 0, reasignadas = 0;
    var noShow = 0;
    for (final r in reservas) {
      if (EstadoReserva.servida(r.estado)) servidas++;
      if (EstadoReserva.porRecoger(r.estado)) porRecoger++;
      if (EstadoReserva.liberada(r.estado)) liberadas++;
      if (r.estado == EstadoReserva.reasignadaEspera) {
        reasignadas++;
        liberadas++; // fue liberada antes de reasignarse
      }
      // No vino a recoger: liberada por tolerancia (aunque luego se
      // reasignara) o cerrada como "no asistió".
      if (r.penalizada || r.estado == EstadoReserva.noShowPenalizado) {
        noShow++;
      }
    }
    final activas = reservas
        .where(
          (r) =>
              EstadoReserva.porRecoger(r.estado) ||
              EstadoReserva.servida(r.estado) ||
              r.estado == EstadoReserva.noShowPenalizado,
        )
        .length;
    return TableroServicio(
      preparadas: preparadas ?? disponibles + activas,
      disponibles: disponibles,
      servidas: servidas,
      porRecoger: porRecoger,
      liberadas: liberadas,
      reasignadas: reasignadas,
      noShow: noShow,
    );
  }
}
