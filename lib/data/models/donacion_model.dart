import 'package:cloud_firestore/cloud_firestore.dart';

class DonacionModel {
  final String id;
  final String producto;
  final double cantidad;
  final String unidad;
  final String estado;
  final String procedencia;
  final DateTime? fechaRegistro;
  final DateTime? fechaVencimiento;

  const DonacionModel({
    required this.id,
    required this.producto,
    required this.cantidad,
    required this.unidad,
    required this.estado,
    this.procedencia = '',
    this.fechaRegistro,
    this.fechaVencimiento,
  });

  factory DonacionModel.fromFirestore(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>? ?? {};
    DateTime? fecha(String campo) =>
        d[campo] is Timestamp ? (d[campo] as Timestamp).toDate() : null;
    return DonacionModel(
      id: doc.id,
      producto: d['producto'] as String? ?? '',
      cantidad: (d['cantidad'] as num?)?.toDouble() ?? 0,
      unidad: d['unidad'] as String? ?? 'kg',
      estado: d['estado'] as String? ?? '',
      procedencia: d['procedencia'] as String? ?? '',
      fechaRegistro: fecha('fecha_registro'),
      fechaVencimiento: fecha('fecha_vencimiento'),
    );
  }
}
