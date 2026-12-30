import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/local/almacen_local.dart';
import 'package:alimentaperu_app/data/sync/operacion.dart';
import 'package:alimentaperu_app/data/sync/reloj_dispositivo.dart';
import 'package:alimentaperu_app/data/sync/sync_engine.dart';
import 'package:alimentaperu_app/data/sync/sync_remoto.dart';
import '../helpers/entorno_local.dart';

/// Remoto que falla con el error indicado para ciertas operaciones.
class RemotoConFallas extends SyncRemoto {
  RemotoConFallas(FakeFirebaseFirestore db, this.fallas) : super(firestore: db);
  final Map<String, FirebaseException> fallas;
  final aplicadas = <String>[];

  @override
  Future<ResultadoRemoto> aplicar(Operacion op) async {
    final f = fallas[op.docId];
    if (f != null) throw f;
    aplicadas.add(op.docId);
    return super.aplicar(op);
  }
}

void main() {
  late FakeFirebaseFirestore db;
  late EntornoLocal a;

  Map<String, dynamic> menu(double kg) => {
    'insumos': [
      {'producto': 'Arroz', 'cantidad': kg, 'unidad': 'kg'},
    ],
  };

  Future<String?> registrarMenu(EntornoLocal t, double kg) =>
      t.inventario.registrarMenuConFifo(
        insumos: menu(kg)['insumos'] as List<Map<String, dynamic>>,
        plato: 'Arroz con huevo',
        cocinera: 'Rosa',
        raciones: 30,
        fechaMenu: DateTime(2029, 3, 1),
      );

  setUp(() async {
    db = FakeFirebaseFirestore();
    a = await EntornoLocal.crear(db: db);
  });
  tearDown(() => a.cerrar());

  group('cola sin conexión', () {
    test('al volver la señal se aplica y deja la marca en sync_ops', () async {
      final id = await a.crearLoteRemoto('Arroz', 10, DateTime(2030));
      final off = await EntornoLocal.crear(db: db, online: false);
      await off.sincronizar();
      expect(await registrarMenu(off, 3), isNull);
      expect(await off.servicios.almacen.contarPendientes(), 1);

      // Mismo teléfono, ya con red: el motor envía la cola.
      await off.servicios.sync.sincronizar();

      expect(await off.servicios.almacen.contarPendientes(), 0);
      expect(await a.cantidadRemota(id), 7);
      final ops = await db.collection(Collections.syncOps).get();
      expect(ops.docs.single['resultado'], ResultadoOperacion.aplicada);
      expect(ops.docs.single['tipo'], TipoOperacion.registrarMenu);
      final local = await off.inventario.menus();
      expect(local.single.pendiente, isFalse);
      expect((await off.inventario.obtenerLotes()).single.cantidad, 7);
      await off.cerrar();
    });

    test('dos teléfonos usan el mismo stock sin conexión: el segundo queda con '
        'faltante y el stock nunca es negativo', () async {
      final id = await a.crearLoteRemoto('Arroz', 10, DateTime(2030));
      final b = await EntornoLocal.crear(db: db);
      await a.sincronizar();
      await b.sincronizar();

      // Ambos ven 10 kg y cocinan 7 kg cada uno.
      expect(await registrarMenu(a, 7), isNull);
      expect(await registrarMenu(b, 7), isNull);
      await a.sincronizar();
      await b.sincronizar();

      expect(await a.cantidadRemota(id), 0);
      final ops = (await db.collection(Collections.syncOps).get()).docs
          .map((d) => d['resultado'])
          .toList();
      expect(
        ops,
        containsAll([
          ResultadoOperacion.aplicada,
          ResultadoOperacion.aplicadaConFaltante,
        ]),
      );
      final menus = (await db.collection(Collections.menues).get()).docs;
      final faltantes = menus.expand((m) => (m['faltantes'] as List)).toList();
      expect(faltantes.single['cantidad'], 4);
      // El teléfono B ya ve el stock real.
      expect((await b.inventario.obtenerLotes()).single.cantidad, 0);
      await b.cerrar();
    });

    test('una operación repetida no se aplica dos veces', () async {
      final id = await a.crearLoteRemoto('Arroz', 10, DateTime(2030));
      final op = Operacion(
        id: 'op-1',
        tipo: TipoOperacion.registrarMenu,
        coleccion: Collections.menues,
        docId: 'menu-1',
        payload: {
          'plato': 'Sopa',
          'fecha': Timestamp.fromDate(DateTime(2029)),
          ...menu(2),
        },
        hlc: DateTime(2029).millisecondsSinceEpoch * 1000,
        deviceId: 'tel',
        uid: 'cocina1',
      );
      final remoto = SyncRemoto(firestore: db);

      await remoto.aplicar(op);
      final otra = await remoto.aplicar(op); // reintento tras un corte

      expect(otra.resultado, ResultadoOperacion.aplicada);
      expect(await a.cantidadRemota(id), 8);
    });
  });

  group('conflictos (last-write-wins)', () {
    test('gana el cambio con HLC mayor aunque llegue primero', () async {
      final b = await EntornoLocal.crear(db: db);
      Future<void> escribir(EntornoLocal t, String estado) =>
          t.servicios.escritor.escribir(
            coleccion: Collections.alertasPrediccion,
            docId: 'Arroz_kg_20291001',
            data: {'producto': 'Arroz', 'nivel': 'critico', 'estado': estado},
          );

      await escribir(a, 'activa'); // más antiguo
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await escribir(b, 'reconocida'); // más reciente
      await b.sincronizar();
      await a.sincronizar();

      final remoto = await db
          .collection(Collections.alertasPrediccion)
          .doc('Arroz_kg_20291001')
          .get();
      expect(remoto['estado'], 'reconocida');
      final local = await a.servicios.almacen.obtener(
        Collections.alertasPrediccion,
        'Arroz_kg_20291001',
      );
      expect(local!.data['estado'], 'reconocida');
      expect(local.dirty, isFalse);
      expect(await a.servicios.almacen.conflictos(), hasLength(1));
      final ops = (await db.collection(Collections.syncOps).get()).docs;
      expect(
        ops.map((d) => d['resultado']),
        contains(ResultadoOperacion.descartadaLww),
      );
      await b.cerrar();
    });

    test(
      'la descarga no pisa un cambio local más reciente sin enviar',
      () async {
        await db.collection(Collections.conteosInventario).doc('c1').set({
          'fisico': 1,
          'hlc': 1000,
          'device_id': 'otro',
          SyncRemoto.campoSync: FieldValue.serverTimestamp(),
        });
        await a.servicios.escritor.escribir(
          coleccion: Collections.conteosInventario,
          docId: 'c1',
          data: {'fisico': 5},
        );
        // Solo descarga: la operación queda en la cola (reintento futuro).
        final pendiente = (await a.servicios.almacen.pendientes()).single;
        await a.servicios.almacen.reprogramar(
          pendiente,
          'simulado',
          DateTime.now().add(const Duration(hours: 1)),
        );
        await a.sincronizar();

        final local = await a.servicios.almacen.obtener(
          Collections.conteosInventario,
          'c1',
        );
        expect(local!.data['fisico'], 5);
        expect(local.dirty, isTrue);
      },
    );
  });

  group('descarga', () {
    test('incremental: trae lo nuevo por _sync_ts', () async {
      await a.sincronizar();
      await db.collection(Collections.productos).doc('nuevo').set({
        'nombre': 'Papa',
        'cantidad': 4,
        'unidad': 'kg',
        SyncRemoto.campoSync: FieldValue.serverTimestamp(),
      });
      await a.sincronizar();

      final lotes = await a.inventario.obtenerLotes();
      expect(lotes.single.nombre, 'Papa');
    });

    test('la descarga completa borra lo que ya no existe en la nube', () async {
      final id = await a.crearLoteRemoto('Arroz', 1, null);
      await a.sincronizar();
      await db.collection(Collections.productos).doc(id).delete();

      await a.servicios.sync.sincronizar(completa: true);

      expect(await a.inventario.obtenerLotes(), isEmpty);
    });
  });

  group('errores', () {
    late AlmacenLocal almacen;
    late RelojDispositivo reloj;

    setUp(() async {
      sqfliteFfiInit();
      almacen = await AlmacenLocal.abrir(
        factory: databaseFactoryFfi,
        ruta: inMemoryDatabasePath,
      );
      reloj = await RelojDispositivo.cargar(almacen);
    });
    tearDown(() => almacen.cerrar());

    Future<void> encolar(String docId) => almacen.encolar(
      Operacion(
        id: 'op-$docId',
        tipo: TipoOperacion.upsert,
        coleccion: Collections.conteosInventario,
        docId: docId,
        payload: {'fisico': 1, 'digital': 1},
        hlc: reloj.hlc.ahora(),
        deviceId: reloj.deviceId,
        uid: 'cocina1',
      ),
    );

    SyncEngine motor(SyncRemoto remoto) => SyncEngine(
      almacen: almacen,
      remoto: remoto,
      conexion: a.conexion,
      reloj: reloj,
    );

    test(
      'error temporal: reprograma con espera y no sigue con la cola',
      () async {
        await encolar('c1');
        await encolar('c2');
        final remoto = RemotoConFallas(db, {
          'c1': FirebaseException(plugin: 'firestore', code: 'unavailable'),
        });

        final r = await motor(remoto).sincronizar();

        expect(r.interrumpida, isTrue);
        // c2 es otro documento y viaja en el mismo grupo que c1; la cola se
        // detiene después del grupo (los comandos FEFO van siempre solos).
        expect(remoto.aplicadas, ['c2']);
        final ops = await almacen.pendientes();
        expect(ops.single.docId, 'c1');
        expect(ops.first.intentos, 1);
        expect(
          ops.first.proximoIntento,
          greaterThan(DateTime.now().millisecondsSinceEpoch),
        );
      },
    );

    test('error permanente: queda rechazada y la cola sigue', () async {
      await encolar('c1');
      await encolar('c2');
      final remoto = RemotoConFallas(db, {
        'c1': FirebaseException(plugin: 'firestore', code: 'permission-denied'),
      });

      final r = await motor(remoto).sincronizar();

      expect(r.rechazadas, 1);
      expect(remoto.aplicadas, ['c2']);
      expect((await almacen.rechazadas()).single.docId, 'c1');
      final marca = await db.collection(Collections.syncOps).doc('op-c1').get();
      expect(marca['resultado'], ResultadoOperacion.rechazada);
    });

    test('espera exponencial entre reintentos, hasta 30 minutos', () {
      expect(Operacion.espera(0), const Duration(seconds: 30));
      expect(Operacion.espera(1), const Duration(minutes: 1));
      expect(Operacion.espera(3), const Duration(minutes: 4));
      expect(Operacion.espera(20), const Duration(minutes: 30));
    });
  });
}
