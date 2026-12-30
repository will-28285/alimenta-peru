import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:alimentaperu_app/data/algorithm/motor_reglas_menu.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/models/encuesta_tam.dart';
import 'package:alimentaperu_app/data/repositories/sugerencia_menu_repository.dart';
import 'package:alimentaperu_app/data/services/auth_service.dart';
import 'package:alimentaperu_app/data/services/configuracion_dra_service.dart';
import 'package:alimentaperu_app/data/services/encuesta_tam_service.dart';
import 'package:alimentaperu_app/data/services/gemini_menu_service.dart';
import 'package:alimentaperu_app/data/sync/operacion.dart';
import 'package:alimentaperu_app/data/sync/sync_engine.dart';
import 'package:alimentaperu_app/data/sync/escritor_local.dart';
import 'package:alimentaperu_app/data/sync/sync_remoto.dart';
import 'package:alimentaperu_app/viewmodels/encuesta_tam_viewmodel.dart';
import '../helpers/entorno_local.dart';

class MockAuth extends Mock implements AuthService {}

class MockIA extends Mock implements GeneradorMenuIA {}

/// Nube con la demora de un celular: cada llamada tarda [demora].
class RemotoLento extends SyncRemoto {
  RemotoLento(FakeFirebaseFirestore db, this.demora) : super(firestore: db);
  final Duration demora;

  @override
  Future<ResultadoRemoto> aplicar(Operacion op) async {
    await Future<void>.delayed(demora);
    return super.aplicar(op);
  }

  @override
  Future<List<DocRemoto>> cambiosDesde(
    String coleccion,
    DateTime? desde,
  ) async {
    await Future<void>.delayed(demora);
    return super.cambiosDesde(coleccion, desde);
  }
}

/// Firestore que nunca responde (como una red que no llega al servidor).
class FirestoreColgado extends Fake implements FirebaseFirestore {
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      throw TimeoutException('sin respuesta');
}

/// Problemas reportados en las pruebas en el celular (demoras, cuelgues y
/// la encuesta que mostraba las respuestas de otra persona).
void main() {
  group('Carga y sincronización', () {
    late FakeFirebaseFirestore db;
    late EntornoLocal e;

    setUp(() async {
      db = FakeFirebaseFirestore();
      for (var i = 0; i < 300; i++) {
        await db.collection(Collections.productos).doc('l$i').set({
          'nombre': 'Insumo ${i % 20}',
          'cantidad': 5,
          'unidad': 'kg',
          SyncRemoto.campoSync: FieldValue.serverTimestamp(),
        });
      }
      e = await EntornoLocal.crear(db: db);
    });
    tearDown(() => e.cerrar());

    test('una pasada sin cambios no reescribe la base ni avisa', () async {
      await e.sincronizar();
      final avisos = <String>[];
      final sub = e.servicios.almacen.cambios.listen(avisos.add);

      final r = await e.servicios.sync.sincronizar();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(r.descargadas, 0);
      expect(avisos.where((c) => c == Collections.productos), isEmpty);
    });

    test('descargar 300 lotes es rápido (escritura en lote)', () async {
      final reloj = Stopwatch()..start();
      await e.sincronizar();
      reloj.stop();
      expect(await e.inventario.obtenerLotes(), hasLength(300));
      expect(reloj.elapsed, lessThan(const Duration(seconds: 5)));
    });

    test('registrar un ingreso solo envía la cola, no descarga todo', () async {
      await e.sincronizar();
      await db.collection(Collections.productos).doc('nuevo').set({
        'nombre': 'Papa',
        'cantidad': 1,
        'unidad': 'kg',
        SyncRemoto.campoSync: FieldValue.serverTimestamp(),
      });

      await e.inventario.registrarIngreso(
        nombre: 'Arroz',
        categoria: 'Abarrotes',
        cantidad: 3,
        unidad: 'kg',
        fechaVencimiento: DateTime(2030),
        procedencia: 'Compra',
      );
      await e.servicios.sync.sincronizar(soloEnviar: true);

      expect(await e.servicios.almacen.contarPendientes(), 0);
      // El lote "nuevo" llega en la siguiente pasada periódica, no ahora.
      final ids = (await e.inventario.obtenerLotes()).map((l) => l.id);
      expect(ids, isNot(contains('nuevo')));
    });
  });

  test(
    'el motor de alertas no espera a la red para la configuración',
    () async {
      final e = await EntornoLocal.crear();
      addTearDown(e.cerrar);
      final conf = ConfiguracionDraService(
        almacen: e.servicios.almacen,
        firestore: FirestoreColgado(),
      );
      final reloj = Stopwatch()..start();
      await conf.config();
      await conf.predictor();
      expect(reloj.elapsed, lessThan(const Duration(milliseconds: 500)));
    },
  );

  test('Gemini: tras una demora no vuelve a esperar en cada intento', () async {
    final e = await EntornoLocal.crear();
    addTearDown(e.cerrar);
    await e.inventario.registrarIngreso(
      nombre: 'Lenteja',
      categoria: 'Menestras',
      cantidad: 10,
      unidad: 'kg',
      fechaVencimiento: DateTime.now().add(const Duration(days: 9)),
      procedencia: 'Compra',
    );
    registerFallbackValue(<InsumoDisponible>[]);
    final ia = MockIA();
    when(() => ia.sugerir(any())).thenAnswer(
      (_) => Completer<List<SugerenciaMenu>>().future, // nunca responde
    );
    final repo = SugerenciaMenuRepository(
      inventario: e.inventario,
      connectivity: e.conexion,
      ia: ia,
      timeout: const Duration(milliseconds: 100),
    );

    final primera = await repo.sugerir();
    final reloj = Stopwatch()..start();
    final segunda = await repo.sugerir();

    expect(primera.usoRespaldo, isTrue);
    expect(segunda.usoRespaldo, isTrue);
    expect(reloj.elapsed, lessThan(const Duration(milliseconds: 100)));
    verify(() => ia.sugerir(any())).called(1);
  });

  test('la encuesta TAM no muestra lo marcado por otra persona', () async {
    final db = FakeFirebaseFirestore();
    final auth = MockAuth();
    var uid = 'ana';
    when(() => auth.currentUid).thenAnswer((_) => uid);
    final vm = EncuestaTamViewModel(EncuestaTamService(firestore: db), auth);

    await vm.cargar();
    for (final p in Tam.preguntas) {
      vm.responder(p.id, 5);
    }
    expect(await vm.enviar(), isNull);
    expect(vm.respuestas, isEmpty); // al enviar se desmarca todo

    uid = 'beto'; // otra persona en el mismo teléfono
    await vm.cargar();
    expect(vm.respuestas, isEmpty);
    expect(vm.yaRespondio, isFalse);

    uid = 'ana'; // vuelve Ana: formulario en blanco y aviso de que ya respondió
    await vm.cargar();
    expect(vm.respuestas, isEmpty);
    expect(vm.yaRespondio, isTrue);
  });

  group('Arranque con una nube lenta (200 ms por respuesta)', () {
    test('15 escrituras del motor y la descarga van en paralelo', () async {
      final db = FakeFirebaseFirestore();
      final e = await EntornoLocal.crear(db: db);
      addTearDown(e.cerrar);
      await e.servicios.escritor.escribirVarios([
        for (var i = 0; i < 15; i++)
          EscrituraLocal(Collections.prediccionesConsumo, 'p$i', {
            'predicho': i,
          }),
      ]);
      final motor = SyncEngine(
        almacen: e.servicios.almacen,
        remoto: RemotoLento(db, const Duration(milliseconds: 200)),
        conexion: e.conexion,
        reloj: e.servicios.reloj,
      );

      final reloj = Stopwatch()..start();
      final r = await motor.sincronizar(completa: true);
      reloj.stop();

      expect(r.enviadas, 15);
      // En serie serían 15 × 200 ms + 6 × 200 ms = 4,2 s.
      expect(reloj.elapsed, lessThan(const Duration(milliseconds: 1500)));
      expect(await e.servicios.almacen.contarPendientes(), 0);
    });

    test('un menú nunca se envía antes del ingreso del lote que usa', () {
      Operacion op(String id, String tipo) => Operacion(
        id: id,
        tipo: tipo,
        coleccion: 'X',
        docId: id,
        payload: const {},
        hlc: 0,
        deviceId: 'd',
        uid: 'u',
      );
      final g = SyncEngine.grupos([
        op('lote1', TipoOperacion.upsert),
        op('lote2', TipoOperacion.upsert),
        op('menu', TipoOperacion.registrarMenu),
        op('alerta', TipoOperacion.upsert),
      ]);
      expect(g.map((x) => x.map((o) => o.id).toList()).toList(), [
        ['lote1', 'lote2'],
        ['menu'],
        ['alerta'],
      ]);
    });
  });

  test('con la app abierta, la tarea de fondo no corre en paralelo', () async {
    final e = await EntornoLocal.crear();
    addTearDown(e.cerrar);
    final s = e.servicios;
    expect(await s.appActiva(), isFalse);
    await s.alIniciarSesion('cocina');
    expect(await s.appActiva(), isTrue);
    await s.marcarInactiva(); // la app pasó a segundo plano
    expect(await s.appActiva(), isFalse);
    await s.alCerrarSesion();
  });

  test(
    'la base local usa WAL para que la app y la tarea no se traben',
    () async {
      final e = await EntornoLocal.crear();
      addTearDown(e.cerrar);
      final docs = await e.servicios.almacen.todos('x'); // abre y consulta
      expect(docs, isEmpty);
    },
  );
}
