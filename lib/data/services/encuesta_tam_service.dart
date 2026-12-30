import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/models/encuesta_tam.dart';

class EncuestaTamService {
  EncuestaTamService({FirebaseFirestore? firestore, DateTime Function()? ahora})
    : _db = firestore ?? FirebaseFirestore.instance,
      _ahora = ahora ?? DateTime.now;

  final FirebaseFirestore _db;
  final DateTime Function() _ahora;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection(Collections.encuestasTam);

  String get periodoActual => DateFormat('yyyy-MM').format(_ahora());

  Future<EncuestaTam?> mia(String uid) async {
    final id = '${uid}_$periodoActual';
    DocumentSnapshot<Map<String, dynamic>> d;
    try {
      d = await _col.doc(id).get().timeout(const Duration(seconds: 4));
    } catch (_) {
      d = await _col.doc(id).get(const GetOptions(source: Source.cache));
    }
    return d.exists ? EncuestaTam.fromMap(id, d.data()!) : null;
  }

  /// Sin conexión queda en la cola de Firestore.
  Future<void> guardar({
    required String uid,
    required String rol,
    required Map<String, int> respuestas,
  }) async {
    final escritura = _col.doc('${uid}_$periodoActual').set({
      'uid': uid,
      'rol': rol,
      'periodo': periodoActual,
      'respuestas': respuestas,
      'fecha': FieldValue.serverTimestamp(),
    });
    await escritura.timeout(const Duration(seconds: 5), onTimeout: () {});
  }

  /// Encuestas de los periodos (AAAA-MM) entre [desde] y [hasta].
  Future<List<EncuestaTam>> entre(DateTime desde, DateTime hasta) async {
    final f = DateFormat('yyyy-MM');
    final snap = await _col
        .where('periodo', isGreaterThanOrEqualTo: f.format(desde))
        .where('periodo', isLessThanOrEqualTo: f.format(hasta))
        .get();
    return [for (final d in snap.docs) EncuestaTam.fromMap(d.id, d.data())];
  }
}
