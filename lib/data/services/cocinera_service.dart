import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/models/cocinera_model.dart';

class CocineraService {
  CocineraService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference get _col => _db.collection(Collections.cocineras);

  /// Cocineras, las registradas más recientemente primero.
  Stream<List<CocineraModel>> cocinerasStream() {
    return _col
        .orderBy('fecha_registro', descending: true)
        .snapshots()
        .map((s) => s.docs.map(CocineraModel.fromFirestore).toList());
  }

  Future<void> registrar({
    required String comedor,
    required String nombre,
    required String apellido,
    required int edad,
  }) {
    return _col.add({
      'comedor': comedor,
      'nombre': nombre,
      'apellido': apellido,
      'edad': edad,
      'fecha_registro': FieldValue.serverTimestamp(),
    });
  }

  Future<void> eliminar(String id) => _col.doc(id).delete();
}
