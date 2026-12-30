import 'package:cloud_firestore/cloud_firestore.dart';

class CocineraModel {
  final String id;
  final String nombre;
  final String apellido;
  final String comedor;
  final int edad;

  const CocineraModel({
    required this.id,
    required this.nombre,
    required this.apellido,
    required this.comedor,
    required this.edad,
  });

  String get nombreCompleto => '$nombre $apellido'.trim();

  factory CocineraModel.fromFirestore(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>? ?? {};
    return CocineraModel(
      id: doc.id,
      nombre: d['nombre']?.toString() ?? '',
      apellido: d['apellido']?.toString() ?? '',
      comedor: d['comedor']?.toString() ?? '',
      edad: (d['edad'] as num?)?.toInt() ?? 0,
    );
  }
}
