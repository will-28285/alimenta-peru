import 'package:cloud_firestore/cloud_firestore.dart';

class EstadoAlerta {
  static const activa = 'activa';
  static const reconocida = 'reconocida';
  static const resuelta = 'resuelta';
}

/// Alerta de desabastecimiento (`alertas_prediccion`, RF-04 y RF-07).
///
/// Un documento por episodio: se abre al entrar en riesgo, puede escalar de
/// medio a crítico y se resuelve cuando el insumo vuelve a estar cubierto.
class AlertaModel {
  final String id;
  final String producto;
  final String unidad;
  final double stockActual;
  final double consumoDiario;
  final double? dra;
  final String nivel;
  final String estado;

  /// Apertura del episodio.
  final DateTime? fecha;
  final double? horasRestantes;
  final DateTime? fechaAgotamiento;

  /// Cuándo pasó a crítico y cuántas horas faltaban entonces para el
  /// agotamiento proyectado (indicador "alertas con ≥ 48 h").
  final DateTime? criticaDesde;
  final double? horasAlDispararCritica;
  final double? umbralHoras;
  final String metodo;
  final String? reconocidaPor;
  final DateTime? reconocidaEn;
  final DateTime? resueltaEn;
  final DateTime? actualizadaEn;

  const AlertaModel({
    required this.producto,
    required this.unidad,
    required this.stockActual,
    required this.consumoDiario,
    required this.dra,
    required this.nivel,
    this.id = '',
    this.estado = EstadoAlerta.activa,
    this.fecha,
    this.horasRestantes,
    this.fechaAgotamiento,
    this.criticaDesde,
    this.horasAlDispararCritica,
    this.umbralHoras,
    this.metodo = '',
    this.reconocidaPor,
    this.reconocidaEn,
    this.resueltaEn,
    this.actualizadaEn,
  });

  bool get abierta => estado != EstadoAlerta.resuelta;
  bool get esCritica => nivel == 'critico';

  AlertaModel copyWith({
    double? stockActual,
    double? consumoDiario,
    double? Function()? dra,
    String? nivel,
    String? estado,
    double? Function()? horasRestantes,
    DateTime? Function()? fechaAgotamiento,
    DateTime? criticaDesde,
    double? horasAlDispararCritica,
    double? umbralHoras,
    String? metodo,
    String? reconocidaPor,
    DateTime? reconocidaEn,
    DateTime? resueltaEn,
    DateTime? actualizadaEn,
  }) => AlertaModel(
    id: id,
    producto: producto,
    unidad: unidad,
    stockActual: stockActual ?? this.stockActual,
    consumoDiario: consumoDiario ?? this.consumoDiario,
    dra: dra != null ? dra() : this.dra,
    nivel: nivel ?? this.nivel,
    estado: estado ?? this.estado,
    fecha: fecha,
    horasRestantes: horasRestantes != null
        ? horasRestantes()
        : this.horasRestantes,
    fechaAgotamiento: fechaAgotamiento != null
        ? fechaAgotamiento()
        : this.fechaAgotamiento,
    criticaDesde: criticaDesde ?? this.criticaDesde,
    horasAlDispararCritica:
        horasAlDispararCritica ?? this.horasAlDispararCritica,
    umbralHoras: umbralHoras ?? this.umbralHoras,
    metodo: metodo ?? this.metodo,
    reconocidaPor: reconocidaPor ?? this.reconocidaPor,
    reconocidaEn: reconocidaEn ?? this.reconocidaEn,
    resueltaEn: resueltaEn ?? this.resueltaEn,
    actualizadaEn: actualizadaEn ?? this.actualizadaEn,
  );

  static Timestamp? _ts(DateTime? d) =>
      d == null ? null : Timestamp.fromDate(d);
  static DateTime? _fecha(Object? v) => v is Timestamp ? v.toDate() : null;

  Map<String, dynamic> toMap() => {
    'producto': producto,
    'unidad': unidad,
    'stock_actual': stockActual,
    'consumo_diario': consumoDiario,
    'dra': dra,
    'nivel': nivel,
    'estado': estado,
    'fecha': _ts(fecha),
    'horas_restantes': horasRestantes,
    'fecha_agotamiento': _ts(fechaAgotamiento),
    'critica_desde': _ts(criticaDesde),
    'horas_al_disparar_critica': horasAlDispararCritica,
    'umbral_horas': umbralHoras,
    'metodo': metodo,
    'reconocida_por': reconocidaPor,
    'reconocida_en': _ts(reconocidaEn),
    'resuelta_en': _ts(resueltaEn),
    'actualizada_en': _ts(actualizadaEn),
  };

  factory AlertaModel.fromFirestore(DocumentSnapshot doc) =>
      AlertaModel.fromMap(doc.id, doc.data() as Map<String, dynamic>? ?? {});

  factory AlertaModel.fromMap(String id, Map<String, dynamic> d) {
    double? n(String k) => (d[k] as num?)?.toDouble();
    return AlertaModel(
      id: id,
      producto: d['producto'] as String? ?? '',
      unidad: d['unidad'] as String? ?? 'kg',
      stockActual: n('stock_actual') ?? 0,
      consumoDiario: n('consumo_diario') ?? 0,
      dra: n('dra'),
      nivel: d['nivel'] as String? ?? '',
      // Las alertas antiguas (una por día) no tienen estado.
      estado: d['estado'] as String? ?? EstadoAlerta.resuelta,
      fecha: _fecha(d['fecha']),
      horasRestantes: n('horas_restantes'),
      fechaAgotamiento: _fecha(d['fecha_agotamiento']),
      criticaDesde: _fecha(d['critica_desde']),
      horasAlDispararCritica: n('horas_al_disparar_critica'),
      umbralHoras: n('umbral_horas'),
      metodo: d['metodo'] as String? ?? '',
      reconocidaPor: d['reconocida_por'] as String?,
      reconocidaEn: _fecha(d['reconocida_en']),
      resueltaEn: _fecha(d['resuelta_en']),
      actualizadaEn: _fecha(d['actualizada_en']),
    );
  }
}
