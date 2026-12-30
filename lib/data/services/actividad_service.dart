import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/fecha_lima.dart';

/// Día en que un usuario usó la app.
class DiaActivo {
  final String uid;
  final String rol;

  /// AAAAMMDD en hora de Lima.
  final int dia;
  const DiaActivo(this.uid, this.rol, this.dia);

  DateTime get fecha => DateTime(dia ~/ 10000, dia ~/ 100 % 100, dia % 100);
}

/// Registro de uso diario (indicador "usuarios activos recurrentes").
/// Un documento por usuario y día; sin conexión queda en la cola de
/// Firestore.
class ActividadService {
  ActividadService({FirebaseFirestore? firestore, DateTime Function()? ahora})
    : _db = firestore ?? FirebaseFirestore.instance,
      _ahora = ahora ?? DateTime.now;

  final FirebaseFirestore _db;
  final DateTime Function() _ahora;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection(Collections.actividadUsuarios);

  Future<void> registrar(String uid, String rol) async {
    final dia = FechaLima.dia(_ahora());
    final escritura = _col.doc('${uid}_$dia').set({
      'uid': uid,
      'rol': rol,
      'dia': dia,
      'fecha': FieldValue.serverTimestamp(),
    });
    // Sin conexión no se espera: Firestore la envía al volver la señal.
    await escritura.timeout(const Duration(seconds: 3), onTimeout: () {});
  }

  Future<List<DiaActivo>> entre(DateTime desde, DateTime hasta) async {
    final snap = await _col
        .where('dia', isGreaterThanOrEqualTo: FechaLima.dia(desde))
        .where('dia', isLessThan: FechaLima.dia(hasta))
        .get();
    return [
      for (final d in snap.docs)
        DiaActivo(
          d.data()['uid'] as String? ?? '',
          d.data()['rol'] as String? ?? '',
          (d.data()['dia'] as num).toInt(),
        ),
    ];
  }
}
