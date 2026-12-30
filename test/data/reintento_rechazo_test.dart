import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/sync/operacion.dart';
import 'package:alimentaperu_app/data/sync/sync_remoto.dart';

/// Una operación rechazada (por ejemplo, por permisos) deja una marca
/// "rechazada" en sync_ops. Al reintentar se debe aplicar; antes la marca
/// hacía creer que ya estaba procesada y "Reintentar" no hacía nada.
void main() {
  test('reintentar una operación rechazada la aplica', () async {
    final db = FakeFirebaseFirestore();
    final remoto = SyncRemoto(firestore: db);
    final op = Operacion(
      id: 'op-1',
      tipo: TipoOperacion.upsert,
      coleccion: Collections.alertasPrediccion,
      docId: 'Pollo_kg_20261011',
      payload: {'producto': 'Pollo', 'nivel': 'critico'},
      hlc: DateTime(2026, 10, 11).millisecondsSinceEpoch * 1000,
      deviceId: 'tel',
      uid: 'cocina1',
    );

    await remoto.registrarRechazo(op, 'PERMISSION_DENIED');
    final r = await remoto.aplicar(op);

    expect(r.resultado, ResultadoOperacion.aplicada);
    final doc = await db
        .collection(Collections.alertasPrediccion)
        .doc('Pollo_kg_20261011')
        .get();
    expect(doc.data()!['nivel'], 'critico');
    final marca = await db.collection(Collections.syncOps).doc('op-1').get();
    expect(marca.data()!['resultado'], ResultadoOperacion.aplicada);

    // Una operación ya aplicada no se aplica dos veces.
    await db
        .collection(Collections.alertasPrediccion)
        .doc('Pollo_kg_20261011')
        .update({'nivel': 'cambiado', '_sync_ts': Timestamp.now()});
    expect((await remoto.aplicar(op)).resultado, ResultadoOperacion.aplicada);
    expect(
      (await db
              .collection(Collections.alertasPrediccion)
              .doc('Pollo_kg_20261011')
              .get())
          .data()!['nivel'],
      'cambiado',
    );
  });
}
