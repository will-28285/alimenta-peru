import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';
import 'package:alimentaperu_app/data/models/salida_model.dart';
import 'package:alimentaperu_app/data/services/auth_service.dart';
import 'package:alimentaperu_app/data/services/inventario_service.dart';
import 'package:alimentaperu_app/viewmodels/inventario_viewmodel.dart';
import '../helpers/entorno_local.dart';

class MockAuth extends Mock implements AuthService {}

/// InventarioViewModel con la base local real y Firestore simulado.
void main() {
  late FakeFirebaseFirestore db;
  late EntornoLocal e;
  late InventarioViewModel vm;
  final hoy = DateTime.now();

  Future<void> crear({bool online = true}) async {
    e = await EntornoLocal.crear(db: db, online: online);
    final auth = MockAuth();
    when(() => auth.currentUid).thenReturn('cocina1');
    vm = InventarioViewModel(e.inventario, auth);
  }

  setUp(() async {
    db = FakeFirebaseFirestore();
    await crear();
  });
  tearDown(() => e.cerrar());

  test('lotesDisponibles: solo con stock y del que vence antes', () async {
    final col = db.collection(Collections.productos);
    Future<void> lote(String id, double cant, int dias, {String? estado}) =>
        col.doc(id).set({
          'nombre': id.startsWith('viejo') ? 'Frejol' : 'Frijol',
          'cantidad': cant,
          'unidad': 'kg',
          'fecha_vencimiento': Timestamp.fromDate(
            hoy.add(Duration(days: dias)),
          ),
          'estado': ?estado,
        });
    await lote('tarde', 5, 90);
    await lote('viejo_pronto', 3, 5);
    await lote('agotado', 0, 1, estado: LoteModel.estadoAgotado);
    await col.doc('sin_fecha').set({'nombre': 'Frijol', 'cantidad': 2});
    await e.sincronizar();

    final lotes = await vm.lotesDisponibles('Frijol').first;

    expect(lotes.map((l) => l.id), ['viejo_pronto', 'tarde', 'sin_fecha']);
    expect(lotes.first.nombre, 'Frijol');
  });

  test('salidasConsolidadas junta menús y salidas del rango', () async {
    final enRango = Timestamp.fromDate(hoy);
    final fuera = Timestamp.fromDate(hoy.subtract(const Duration(days: 40)));
    await db.collection(Collections.salidas).add({
      'producto': 'Arroz',
      'cantidad_utilizada': 2,
      'unidad': 'kg',
      'tipo': 'MERMA',
      'motivo': 'Gorgojo',
      'fecha': enRango,
    });
    await db.collection(Collections.salidas).add({
      'producto': 'Arroz',
      'cantidad_utilizada': 9,
      'fecha': fuera,
    });
    await db.collection(Collections.salidas).add({'producto': 'sin fecha'});
    await db.collection(Collections.menues).add({
      'plato': 'Arroz con pollo',
      'fecha': enRango,
      'insumos': [
        {'producto': 'Pollo', 'cantidad': 4, 'unidad': 'kg'},
      ],
    });
    await e.sincronizar();

    final filas = await vm.salidasConsolidadas(start: hoy, end: hoy);

    expect(filas, hasLength(2));
    final merma = filas.firstWhere((f) => f.esExtraordinaria);
    expect(merma.motivo, 'Merma: Gorgojo');
    final menu = filas.firstWhere((f) => !f.esExtraordinaria);
    expect(menu.motivo, 'ARROZ CON POLLO');
    expect(menu.producto, 'Pollo');
  });

  test('salida sin conexión queda en el teléfono y se envía después', () async {
    await db.collection(Collections.productos).doc('a').set({
      'nombre': 'Arroz',
      'cantidad': 10,
      'unidad': 'kg',
      'fecha_vencimiento': Timestamp.fromDate(hoy.add(const Duration(days: 9))),
    });
    await e.sincronizar();
    await e.cerrar();
    await crear(online: false);
    await e.sincronizar(); // la base nueva descarga antes de perder la señal

    final error = await vm.registrarSalidaExtraordinaria(
      producto: 'Arroz',
      cantidad: 2,
      unidad: 'kg',
      tipo: TipoSalida.merma,
      causa: CausaMerma.deterioro,
      motivo: 'Gorgojo',
    );

    expect(error, isNull);
    expect((await vm.lotesDisponibles('Arroz').first).single.cantidad, 8);
    expect(await e.cantidadRemota('a'), 10); // aún no llega a la nube
    await e.sincronizar(); // vuelve la señal
    expect(await e.cantidadRemota('a'), 8);
  });

  test('salida extraordinaria con conexión descuenta y registra', () async {
    await db.collection(Collections.productos).doc('a').set({
      'nombre': 'Arroz',
      'cantidad': 10,
      'unidad': 'kg',
      'fecha_vencimiento': Timestamp.fromDate(hoy.add(const Duration(days: 9))),
    });
    await e.sincronizar();

    final error = await vm.registrarSalidaExtraordinaria(
      producto: 'Arroz',
      cantidad: 4,
      unidad: 'kg',
      tipo: TipoSalida.transferencia,
      motivo: 'Comedor vecino',
    );
    await e.sincronizar();

    expect(error, isNull);
    final salida = (await db.collection(Collections.salidas).get()).docs.single;
    expect(salida['usuario_id'], 'cocina1');
    expect(salida['tipo'], TipoSalida.transferencia);
  });

  test('una merma exige la causa', () async {
    final error = await vm.registrarSalidaExtraordinaria(
      producto: 'Arroz',
      cantidad: 1,
      unidad: 'kg',
      tipo: TipoSalida.merma,
      motivo: 'x',
    );
    expect(error, contains('causa'));
  });

  test('ingreso sin conexión no bloquea a la usuaria', () async {
    await e.cerrar();
    await crear(online: false);

    final error = await vm.registrarIngreso(
      nombre: 'Papa',
      categoria: 'Verduras',
      cantidad: 20,
      unidad: 'kg',
      fechaVencimiento: hoy.add(const Duration(days: 20)),
      procedencia: 'Donación de parroquia',
    );

    expect(error, isNull);
    expect((await vm.lotesConStock().first).single.nombre, 'Papa');
  });
}
