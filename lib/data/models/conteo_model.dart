import 'package:cloud_firestore/cloud_firestore.dart';

/// Conteo físico de un insumo comparado con el registro digital
/// (indicador de exactitud del control de inventario).
class ConteoModel {
  final String id;
  final String producto;
  final String unidad;

  /// Lo contado en el almacén.
  final double fisico;

  /// Lo que decía la app en ese momento (lotes con stock, vencidos incluidos).
  final double digital;
  final DateTime fecha;
  final String usuarioId;

  /// Se registró una salida de ajuste por la diferencia.
  final bool ajustado;

  const ConteoModel({
    required this.id,
    required this.producto,
    required this.unidad,
    required this.fisico,
    required this.digital,
    required this.fecha,
    this.usuarioId = '',
    this.ajustado = false,
  });

  double get diferencia => fisico - digital;

  /// Error porcentual: |físico − digital| / físico × 100. Si no hay nada
  /// físico se divide entre lo digital; si ambos son 0, el error es 0.
  double get errorPorcentual {
    final base = fisico > 0 ? fisico : digital;
    if (base <= 0) return 0;
    final e = (fisico - digital).abs() / base * 100;
    return e > 100 ? 100 : e;
  }

  Map<String, dynamic> toMap() => {
    'producto': producto,
    'unidad': unidad,
    'fisico': fisico,
    'digital': digital,
    'fecha': Timestamp.fromDate(fecha),
    'usuario_id': usuarioId,
    'ajustado': ajustado,
  };

  factory ConteoModel.fromMap(String id, Map<String, dynamic> d) => ConteoModel(
    id: id,
    producto: d['producto'] as String? ?? '',
    unidad: d['unidad'] as String? ?? 'kg',
    fisico: (d['fisico'] as num?)?.toDouble() ?? 0,
    digital: (d['digital'] as num?)?.toDouble() ?? 0,
    fecha: d['fecha'] is Timestamp
        ? (d['fecha'] as Timestamp).toDate()
        : DateTime.fromMillisecondsSinceEpoch(0),
    usuarioId: d['usuario_id'] as String? ?? '',
    ajustado: d['ajustado'] as bool? ?? false,
  );
}
