import 'package:flutter_test/flutter_test.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';
import 'package:alimentaperu_app/data/models/salida_model.dart';
import 'package:alimentaperu_app/data/services/inventario_service.dart';
import '../helpers/entorno_local.dart';

/// El repositorio escribe en el teléfono y el SyncEngine aplica en la nube.
/// Cada prueba revisa ambos lados.
void main() {
  late EntornoLocal e;
  final hoy = DateTime.now();
  DateTime en(int dias) => hoy.add(Duration(days: dias));

  setUp(() async => e = await EntornoLocal.crear());
  tearDown(() => e.cerrar());

  Future<Map<String, dynamic>> lote(String id) async =>
      (await e.db.collection(Collections.productos).doc(id).get()).data()!;

  Future<String?> menu(List<Map<String, dynamic>> insumos) =>
      e.inventario.registrarMenuConFifo(
        insumos: insumos,
        plato: 'Arroz con pollo',
        cocinera: 'Carmen',
        raciones: 40,
        fechaMenu: hoy,
      );

  test('obtenerLotes lee los lotes descargados de Firestore', () async {
    final venc = DateTime(2030, 1, 15);
    await e.crearLoteRemoto('Arroz', 12.5, venc);
    await e.sincronizar();

    final lotes = await e.inventario.obtenerLotes();

    expect(lotes, hasLength(1));
    expect(lotes.single.nombre, 'Arroz');
    expect(lotes.single.cantidad, 12.5);
    expect(lotes.single.fechaVencimiento, venc);
  });

  test('descuento que excede el primer lote: lo agota y sigue', () async {
    final pronto = await e.crearLoteRemoto('Arroz', 5, en(10));
    final tarde = await e.crearLoteRemoto('Arroz', 10, en(60));
    await e.sincronizar();

    expect(
      await menu([
        {'producto': 'Arroz', 'cantidad': 8, 'unidad': 'kg'},
      ]),
      isNull,
    );
    await e.sincronizar();

    expect((await lote(pronto))['cantidad'], 0);
    expect((await lote(pronto))['estado'], LoteModel.estadoAgotado);
    expect((await lote(tarde))['cantidad'], 7);
    expect((await lote(tarde))['estado'], LoteModel.estadoDisponible);
    final menus = await e.db.collection(Collections.menues).get();
    expect(menus.docs.single.data()['plato'], 'Arroz con pollo');
  });

  test('stock insuficiente: rechaza sin modificar nada', () async {
    final a = await e.crearLoteRemoto('Arroz', 5, en(10));
    final b = await e.crearLoteRemoto('Lenteja', 2, en(10));
    await e.sincronizar();

    final error = await menu([
      {'producto': 'Arroz', 'cantidad': 3, 'unidad': 'kg'},
      {'producto': 'Lenteja', 'cantidad': 9, 'unidad': 'kg'},
    ]);
    await e.sincronizar();

    expect(error, contains('Lenteja'));
    expect((await lote(a))['cantidad'], 5);
    expect((await lote(b))['cantidad'], 2);
    expect((await e.db.collection(Collections.menues).get()).docs, isEmpty);
    expect(await e.servicios.almacen.contarPendientes(), 0);
  });

  test('no usa lotes agotados ni de otra unidad', () async {
    await e.db.collection(Collections.productos).add({
      'nombre': 'Arroz',
      'cantidad': 50,
      'unidad': 'kg',
      'estado': LoteModel.estadoAgotado,
    });
    await e.crearLoteRemoto('Arroz', 50, en(5), unidad: 'sacos');
    final kg = await e.crearLoteRemoto('Arroz', 4, en(20));
    await e.sincronizar();

    expect(
      await menu([
        {'producto': 'Arroz', 'cantidad': 5, 'unidad': 'kg'},
      ]),
      contains('Stock insuficiente en kg'),
    );
    expect((await lote(kg))['cantidad'], 4);
  });

  test('encuentra lotes guardados con nombres antiguos', () async {
    final viejo = await e.crearLoteRemoto('Aceite vegetal', 3, en(40));
    await e.sincronizar();

    expect(
      await menu([
        {'producto': 'Aceite', 'cantidad': 1, 'unidad': 'lt'},
      ]),
      contains('lt'),
    );
    expect(
      await menu([
        {'producto': 'Aceite', 'cantidad': 1, 'unidad': 'kg'},
      ]),
      isNull,
    );
    await e.sincronizar();
    expect((await lote(viejo))['cantidad'], 2);
  });

  test('el mismo insumo dos veces en un menú suma los descuentos', () async {
    final id = await e.crearLoteRemoto('Arroz', 10, en(30));
    await e.sincronizar();

    await menu([
      {'producto': 'Arroz', 'cantidad': 4, 'unidad': 'kg'},
      {'producto': 'Arroz', 'cantidad': 5, 'unidad': 'kg'},
    ]);
    expect((await e.inventario.obtenerLotes()).single.cantidad, 1);
    await e.sincronizar();

    expect((await lote(id))['cantidad'], 1);
  });

  test(
    'salida extraordinaria: descuenta vencidos primero y la registra',
    () async {
      final vencido = await e.crearLoteRemoto('Arroz', 2, en(-5));
      final bueno = await e.crearLoteRemoto('Arroz', 10, en(30));
      await e.sincronizar();

      final error = await e.inventario.registrarSalidaExtraordinaria(
        producto: 'Arroz',
        cantidad: 3,
        unidad: 'kg',
        tipo: TipoSalida.merma,
        causa: CausaMerma.vencimiento,
        motivo: 'Con gorgojo',
        usuarioId: 'cocina1',
      );
      await e.sincronizar();

      expect(error, isNull);
      expect((await lote(vencido))['estado'], LoteModel.estadoAgotado);
      expect((await lote(bueno))['cantidad'], 9);
      final salida =
          (await e.db.collection(Collections.salidas).get()).docs.single;
      expect(salida['tipo'], TipoSalida.merma);
      expect(salida['causa'], CausaMerma.vencimiento);
      expect(salida['motivo'], 'Con gorgojo');
      expect(salida['cantidad_utilizada'], 3);
    },
  );

  test('el ingreso guarda procedencia, estado y nombre del catálogo', () async {
    await e.inventario.registrarIngreso(
      nombre: 'Frejol',
      categoria: 'Menestras',
      cantidad: 5,
      unidad: 'kg',
      fechaVencimiento: en(90),
      procedencia: '  Municipalidad  ',
    );
    await e.sincronizar();

    final data = (await e.db.collection(Collections.productos).get())
        .docs
        .single
        .data();
    expect(data['nombre'], 'Frijol');
    expect(data['procedencia'], 'Municipalidad');
    expect(data['estado'], LoteModel.estadoDisponible);
    expect(data['hlc'], isA<int>());
  });

  test('conteo físico: registra la diferencia y ajusta si falta', () async {
    final id = await e.crearLoteRemoto('Arroz', 10, en(30));
    await e.sincronizar();

    final c = await e.inventario.registrarConteo(
      producto: 'Arroz',
      unidad: 'kg',
      fisico: 8,
      ajustar: true,
    );
    await e.sincronizar();

    expect(c.digital, 10);
    expect(c.errorPorcentual, closeTo(25, 1e-9)); // |8 − 10| / 8
    expect((await lote(id))['cantidad'], 8);
    final salida =
        (await e.db.collection(Collections.salidas).get()).docs.single;
    expect(salida['tipo'], TipoSalida.ajuste);
    expect(
      (await e.db.collection(Collections.conteosInventario).get()).docs,
      hasLength(1),
    );
  });

  group('sin conexión', () {
    late EntornoLocal off;
    setUp(() async {
      off = await EntornoLocal.crear(db: e.db, online: false);
    });
    tearDown(() => off.cerrar());

    test(
      'el menú se registra en el teléfono y descuenta provisionalmente',
      () async {
        final id = await e.crearLoteRemoto('Arroz', 10, DateTime(2030));
        await off.sincronizar(); // descarga antes de perder la señal

        final error = await off.inventario.registrarMenuConFifo(
          insumos: [
            {'producto': 'Arroz', 'cantidad': 2, 'unidad': 'kg'},
          ],
          plato: 'Arroz',
          cocinera: 'María',
          raciones: 10,
          fechaMenu: DateTime(2029),
        );

        expect(error, isNull);
        expect((await off.inventario.obtenerLotes()).single.cantidad, 8);
        final menus = await off.inventario.menus();
        expect(menus.single.pendiente, isTrue);
        expect(await off.servicios.almacen.contarPendientes(), 1);
        // La nube no cambió todavía.
        expect(await e.cantidadRemota(id), 10);
        expect((await e.db.collection(Collections.menues).get()).docs, isEmpty);
      },
    );
  });
}
