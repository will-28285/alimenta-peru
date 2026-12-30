import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:alimentaperu_app/data/catalogo_insumos.dart';

/// Causa de una merma. "Vencimiento" alimenta el indicador de merma por
/// caducidad (kg por mes).
class CausaMerma {
  static const vencimiento = 'VENCIMIENTO';
  static const deterioro = 'DETERIORO';
  static const otra = 'OTRA';
  static const todas = [vencimiento, deterioro, otra];

  static String etiqueta(String c) => switch (c) {
    vencimiento => 'Vencimiento (caducidad)',
    deterioro => 'Deterioro o malogrado',
    _ => 'Otra causa',
  };
}

/// Merma, transferencia o ajuste (colección `Salidas`).
class SalidaModel {
  final String id;
  final String producto;
  final double cantidad;
  final String unidad;
  final String tipo;
  final String motivo;

  /// Solo en mermas. Las antiguas no la tienen: ver [esPorCaducidad].
  final String? causa;
  final DateTime? fecha;
  final List<Map<String, dynamic>> faltantes;
  final bool pendiente;

  const SalidaModel({
    required this.id,
    required this.producto,
    required this.cantidad,
    required this.unidad,
    required this.tipo,
    required this.motivo,
    this.causa,
    this.fecha,
    this.faltantes = const [],
    this.pendiente = false,
  });

  /// Merma por caducidad. Las mermas antiguas sin causa cuentan si el
  /// motivo menciona el vencimiento.
  bool get esPorCaducidad {
    if (tipo != 'MERMA') return false;
    if (causa != null) return causa == CausaMerma.vencimiento;
    final m = motivo.toLowerCase();
    return m.contains('venc') || m.contains('caduc');
  }

  factory SalidaModel.fromMap(
    String id,
    Map<String, dynamic> d, {
    bool pendiente = false,
  }) => SalidaModel(
    id: id,
    producto: CatalogoInsumos.normalizar(d['producto']?.toString() ?? ''),
    cantidad: (d['cantidad_utilizada'] as num?)?.toDouble() ?? 0,
    unidad: d['unidad']?.toString() ?? 'kg',
    tipo: d['tipo'] as String? ?? 'MERMA',
    motivo: (d['motivo'] as String? ?? '').trim(),
    causa: d['causa'] as String?,
    fecha: d['fecha'] is Timestamp ? (d['fecha'] as Timestamp).toDate() : null,
    faltantes: [
      for (final f in (d['faltantes'] as List?) ?? const [])
        Map<String, dynamic>.from(f as Map),
    ],
    pendiente: pendiente,
  );
}
