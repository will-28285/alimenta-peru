import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:alimentaperu_app/data/algorithm/semaforo_vencimiento.dart';
import 'package:alimentaperu_app/data/catalogo_insumos.dart';

class LoteModel {
  static const estadoDisponible = 'Disponible';
  static const estadoAgotado = 'Agotado';

  final String id;
  final String nombre;
  final String categoria;
  final double cantidad;
  final String unidad;

  /// Null en lotes antiguos registrados sin fecha: van al final de FIFO.
  final DateTime? fechaVencimiento;
  final DateTime? fechaIngreso;
  final String estado;
  final String procedencia;

  const LoteModel({
    required this.id,
    required this.nombre,
    required this.categoria,
    required this.cantidad,
    required this.unidad,
    required this.fechaVencimiento,
    this.fechaIngreso,
    this.estado = estadoDisponible,
    this.procedencia = '',
  });

  /// Los lotes antiguos no tienen `estado`: se consideran disponibles.
  bool get disponible => estado != estadoAgotado && cantidad > 0;

  LoteModel copyWith({double? cantidad, String? estado}) {
    return LoteModel(
      id: id,
      nombre: nombre,
      categoria: categoria,
      cantidad: cantidad ?? this.cantidad,
      unidad: unidad,
      fechaVencimiento: fechaVencimiento,
      fechaIngreso: fechaIngreso,
      estado: estado ?? this.estado,
      procedencia: procedencia,
    );
  }

  Semaforo semaforo({DateTime? hoy}) =>
      SemaforoVencimiento.de(fechaVencimiento, hoy: hoy);

  factory LoteModel.fromFirestore(DocumentSnapshot doc) =>
      LoteModel.fromMap(doc.id, doc.data() as Map<String, dynamic>? ?? {});

  /// Documento de Firestore o su copia local (ver CodecFirestore).
  factory LoteModel.fromMap(String id, Map<String, dynamic> data) {
    return LoteModel(
      id: id,
      nombre: CatalogoInsumos.normalizar(data['nombre'] as String? ?? ''),
      categoria: data['categoria'] as String? ?? 'General',
      cantidad: (data['cantidad'] as num?)?.toDouble() ?? 0,
      unidad: data['unidad'] as String? ?? 'kg',
      fechaVencimiento: data['fecha_vencimiento'] is Timestamp
          ? (data['fecha_vencimiento'] as Timestamp).toDate()
          : null,
      fechaIngreso: data['fecha_ingreso'] is Timestamp
          ? (data['fecha_ingreso'] as Timestamp).toDate()
          : null,
      estado: data['estado'] as String? ?? estadoDisponible,
      procedencia: data['procedencia'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() => {
    'nombre': nombre,
    'nombre_busqueda': nombre.toUpperCase(),
    'categoria': categoria,
    'cantidad': cantidad,
    'unidad': unidad,
    'procedencia': procedencia,
    'estado': estado,
    'fecha_vencimiento': fechaVencimiento == null
        ? null
        : Timestamp.fromDate(fechaVencimiento!),
    'fecha_ingreso': fechaIngreso == null
        ? null
        : Timestamp.fromDate(fechaIngreso!),
  };
}
