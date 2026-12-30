import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';
import 'package:alimentaperu_app/data/models/alerta_model.dart';
import 'package:alimentaperu_app/data/services/cocinera_service.dart';
import 'package:alimentaperu_app/data/services/connectivity_service.dart';
import 'package:alimentaperu_app/data/services/donacion_service.dart';
import '../helpers/entorno_local.dart' show EntornoLocal;

class MockConnectivity extends Mock implements Connectivity {}

void main() {
  late FakeFirebaseFirestore db;
  setUp(() => db = FakeFirebaseFirestore());

  group('Donaciones', () {
    late DonacionService servicio;
    setUp(() => servicio = DonacionService(firestore: db));

    Future<String> donar(
      String uid, {
      String producto = 'Aceite vegetal',
    }) async {
      await servicio.registrar(
        donanteId: uid,
        productoNombre: producto,
        cantidadDonada: 3,
        unidad: 'lt',
        categoria: 'Abarrotes',
        fechaVencimiento: DateTime(2030),
        procedencia: 'Donación de comensal',
      );
      return (await db.collection(Collections.donaciones).get()).docs.last.id;
    }

    test('registrar usa el nombre del catálogo y queda pendiente', () async {
      await donar('com1');
      final d = (await servicio.porDonanteStream('com1').first).single;
      expect(d.producto, 'Aceite');
      expect(d.estado, DonacionService.estadoPendiente);
      expect(d.procedencia, 'Donación de comensal');
      expect((await servicio.pendientesStream().first), hasLength(1));
      expect(await servicio.porDonanteStream('otro').first, isEmpty);
    });

    test('aprobar ingresa un lote disponible y completa la donación', () async {
      final id = await donar('com1');

      await servicio.validarEIngresarInventario(id);

      final lote = LoteModel.fromFirestore(
        (await db.collection(Collections.productos).get()).docs.single,
      );
      expect(lote.nombre, 'Aceite');
      expect(lote.cantidad, 3);
      expect(lote.estado, LoteModel.estadoDisponible);
      expect(lote.procedencia, 'Donación de comensal');
      expect(await servicio.pendientesStream().first, isEmpty);
      expect(
        (await db.collection(Collections.movimientos).get())
            .docs
            .single['tipo'],
        'INGRESO',
      );
    });

    test('aprobar dos veces la misma donación no duplica el stock', () async {
      final id = await donar('com1');
      await servicio.validarEIngresarInventario(id);

      await expectLater(
        servicio.validarEIngresarInventario(id),
        throwsA(isA<DonacionYaProcesadaException>()),
      );
      expect(
        (await db.collection(Collections.productos).get()).docs,
        hasLength(1),
      );
    });

    test('aprobar una donación inexistente se rechaza', () async {
      await expectLater(
        servicio.validarEIngresarInventario('no-existe'),
        throwsA(isA<DonacionYaProcesadaException>()),
      );
    });
  });

  group('Cocineras', () {
    test(
      'registrar, listar del más reciente al más antiguo y eliminar',
      () async {
        final servicio = CocineraService(firestore: db);
        await db.collection(Collections.cocineras).add({
          'nombre': 'Antigua',
          'apellido': 'A',
          'comedor': 'VES',
          'edad': 50,
          'fecha_registro': Timestamp.fromDate(DateTime(2020)),
        });
        await servicio.registrar(
          comedor: 'Comedor Villa El Salvador',
          nombre: 'Carmen',
          apellido: 'Quispe',
          edad: 45,
        );

        final lista = await servicio.cocinerasStream().first;
        expect(lista.first.nombreCompleto, 'Carmen Quispe');
        expect(lista.first.edad, 45);
        expect(lista.last.nombre, 'Antigua');

        await servicio.eliminar(lista.first.id);
        expect(await servicio.cocinerasStream().first, hasLength(1));
      },
    );
  });

  group('Menús', () {
    test('historial reciente y menús de un día (copia local)', () async {
      final e = await EntornoLocal.crear(db: db);
      addTearDown(e.cerrar);
      final hoy = DateTime(2026, 10, 2, 12);
      for (final (plato, dias) in [
        ('Guiso', 0),
        ('Sopa', 1),
        ('Tallarines', 3),
      ]) {
        await db.collection(Collections.menues).add({
          'plato': plato,
          'raciones': 40,
          'fecha': Timestamp.fromDate(hoy.subtract(Duration(days: dias))),
          'insumos': [
            {'producto': 'Arroz', 'cantidad': 2, 'unidad': 'kg'},
          ],
        });
      }

      await e.sincronizar();

      final historial = await e.inventario
          .historialMenusStream(limite: 2)
          .first;
      expect(historial.map((m) => m.plato), ['Guiso', 'Sopa']);
      expect(historial.first.insumos.single.producto, 'Arroz');

      final delDia = await e.inventario.menusDelDiaStream(hoy).first;
      expect(delDia.single.plato, 'Guiso');
      expect(delDia.single.raciones, 40);
    });
  });

  group('Alertas', () {
    test('se leen por rango de fechas (copia local)', () async {
      final e = await EntornoLocal.crear(db: db);
      addTearDown(e.cerrar);
      final servicio = e.servicios.alertas;
      final dia = DateTime(2026, 10, 2);
      await e.servicios.escritor.escribir(
        coleccion: Collections.alertasPrediccion,
        docId: 'Arroz_kg_20261002',
        data: AlertaModel(
          producto: 'Arroz',
          unidad: 'kg',
          stockActual: 30,
          consumoDiario: 12,
          dra: 2.5,
          nivel: 'critico',
          fecha: dia,
        ).toMap(),
      );

      final alertas = await servicio.alertasEntre(
        dia,
        dia.add(const Duration(days: 1)),
      );
      expect(alertas.single.nivel, 'critico');
      expect(alertas.single.dra, 2.5);
      expect(alertas.single.fecha, dia);
      expect(
        await servicio.alertasEntre(
          dia.add(const Duration(days: 1)),
          dia.add(const Duration(days: 2)),
        ),
        isEmpty,
      );
    });
  });

  group('Conexión', () {
    test('interpreta el estado de la red', () async {
      final c = MockConnectivity();
      final servicio = ConnectivityService(connectivity: c);

      when(
        () => c.checkConnectivity(),
      ).thenAnswer((_) async => [ConnectivityResult.mobile]);
      expect(await servicio.isOnline, isTrue);
      when(
        () => c.checkConnectivity(),
      ).thenAnswer((_) async => [ConnectivityResult.none]);
      expect(await servicio.isOnline, isFalse);
      when(() => c.checkConnectivity()).thenAnswer((_) async => []);
      expect(await servicio.isOnline, isFalse);

      final cambios = StreamController<List<ConnectivityResult>>();
      when(() => c.onConnectivityChanged).thenAnswer((_) => cambios.stream);
      final esperado = expectLater(
        servicio.onStatus,
        emitsInOrder([false, true]),
      );
      cambios
        ..add([ConnectivityResult.none])
        ..add([ConnectivityResult.wifi]);
      await esperado;
      await cambios.close();
    });
  });
}
