import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:alimentaperu_app/data/collections.dart';

/// Corrige en Firestore el nombre de los lotes mal escritos ("arroz ",
/// "Arros" → "Arroz"). Cambia solo el nombre: la cantidad no se toca, así no
/// se pisa un descuento hecho desde otro teléfono. Requiere conexión; sin
/// ella no hace nada y se intenta la próxima vez.
class CorreccionNombresService {
  CorreccionNombresService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// [porCorregir]: id del lote → nombre correcto. Devuelve cuántos corrigió.
  Future<int> corregir(Map<String, String> porCorregir) async {
    if (porCorregir.isEmpty) return 0;
    final col = _db.collection(Collections.productos);
    final entradas = porCorregir.entries.toList();
    // Firestore admite hasta 500 escrituras por lote.
    for (var i = 0; i < entradas.length; i += 400) {
      final batch = _db.batch();
      for (final e in entradas.skip(i).take(400)) {
        batch.update(col.doc(e.key), {
          'nombre': e.value,
          'nombre_busqueda': e.value.toUpperCase(),
          '_sync_ts': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit().timeout(const Duration(seconds: 15));
    }
    return porCorregir.length;
  }
}
