import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:alimentaperu_app/data/algorithm/motor_reglas_menu.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';
import 'package:alimentaperu_app/data/repositories/sugerencia_menu_repository.dart';
import 'package:alimentaperu_app/data/services/connectivity_service.dart';
import 'package:alimentaperu_app/data/services/gemini_menu_service.dart';
import '../helpers/entorno_local.dart' show EntornoLocal;
import 'package:alimentaperu_app/viewmodels/sugerencia_menu_viewmodel.dart';

class MockConnectivity extends Mock implements ConnectivityService {}

class MockIA extends Mock implements GeneradorMenuIA {}

InsumoDisponible insumo(String n, int? dias, {double cant = 10}) =>
    InsumoDisponible(
      nombre: n,
      cantidad: cant,
      unidad: 'kg',
      diasParaVencer: dias,
    );

void main() {
  final hoy = DateTime(2026, 10, 2);

  test('lo que está por vencer se informa aunque ningún plato lo use', () {
    final stock = [
      insumo('Garbanzo', 3),
      insumo('Lenteja', 40),
      insumo('Sal', null),
    ];
    final r = MotorReglasMenu.porVencer(stock);
    expect(r.map((i) => i.nombre), ['Garbanzo']);
    expect(MotorReglasMenu.enDias(3), 'en 3 días');
  });

  test('al elegir un plato se precargan cantidades para las raciones', () {
    final r = MotorReglasMenu.cantidadesPara(
      ['Arroz', 'Pollo', 'Aceite'],
      150,
      stock: {'Pollo': insumo('Pollo', 2, cant: 4)},
    );
    expect(r[0], {'producto': 'Arroz', 'cantidad': 15.0, 'unidad': 'kg'});
    // Pollo: 9 kg para 150 raciones, pero solo hay 4: no pide más.
    expect(r[1]['cantidad'], 4.0);
    expect(r[2]['unidad'], 'lt');
  });

  test('el recetario cubre más insumos del catálogo', () {
    final r = MotorReglasMenu.sugerir([
      insumo('Frijol', 2),
      insumo('Arroz', 30),
      insumo('Cebolla', 20),
    ]);
    expect(r.first.plato, 'Frejoles con arroz');
    expect(r.first.motivo, contains('Frijol'));
  });

  group('Motor de reglas local', () {
    test('prioriza el plato que usa lo que vence antes', () {
      final stock = [
        insumo('Arroz', 60),
        insumo('Pollo', 2),
        insumo('Cebolla', 30),
        insumo('Lenteja', 90),
        insumo('Papa', 40),
        insumo('Zanahoria', 40),
        insumo('Tomate', 40),
      ];

      final r = MotorReglasMenu.sugerir(stock);

      expect(r.first.plato, anyOf('Arroz con pollo', 'Estofado'));
      expect(r.first.motivo, contains('Pollo'));
      expect(r.first.origen, OrigenSugerencia.reglas);
      expect(r.map((s) => s.plato), contains('Lentejas'));
      expect(r.last.plato, 'Lentejas');
    });

    test('no sugiere platos a los que les falta un insumo principal', () {
      final r = MotorReglasMenu.sugerir([
        insumo('Arroz', 5),
        insumo('Cebolla', 5),
      ]);
      expect(r, isEmpty);
    });

    test('ajo y aceite son opcionales', () {
      final r = MotorReglasMenu.sugerir([
        insumo('Lenteja', 5),
        insumo('Arroz', 5),
        insumo('Cebolla', 5),
      ]);
      expect(r.single.plato, 'Lentejas');
      expect(r.single.insumos, ['Lenteja', 'Arroz', 'Cebolla']);
    });

    test('textos de vencimiento', () {
      String motivo(int dias) => MotorReglasMenu.sugerir([
        insumo('Lenteja', dias),
        insumo('Arroz', 50),
        insumo('Cebolla', 50),
      ]).single.motivo;
      expect(motivo(0), contains('hoy'));
      expect(motivo(1), contains('mañana'));
      expect(motivo(4), contains('en 4 días'));
    });

    test('agrupa lotes, descarta vencidos y agotados', () {
      LoteModel lote(String id, double c, int? dias, {String? estado}) =>
          LoteModel(
            id: id,
            nombre: 'Arroz',
            categoria: 'Abarrotes',
            cantidad: c,
            unidad: 'kg',
            fechaVencimiento: dias == null
                ? null
                : hoy.add(Duration(days: dias)),
            estado: estado ?? LoteModel.estadoDisponible,
          );

      final stock = InsumoDisponible.desdeLotes([
        lote('a', 5, 20),
        lote('b', 3, 8),
        lote('c', 50, -1),
        lote('d', 50, 2, estado: LoteModel.estadoAgotado),
        lote('e', 1, null),
      ], hoy);

      expect(stock.single.cantidad, 9);
      expect(stock.single.diasParaVencer, 8);
    });
  });

  group('Respuesta de Gemini', () {
    final stock = [insumo('Arroz', 10), insumo('Pollo', 2)];

    test('lee el JSON y normaliza los nombres', () {
      final r = GeminiMenuService.interpretar(
        '[{"plato":"Arroz con pollo","insumos":["arroz","POLLO"],'
        '"motivo":"Usa el pollo que vence en 2 días"}]',
        stock,
      );
      expect(r.single.insumos, ['Arroz', 'Pollo']);
      expect(r.single.origen, OrigenSugerencia.ia);
    });

    test('descarta platos con insumos que no hay en stock', () {
      final r = GeminiMenuService.interpretar(
        '[{"plato":"Ceviche","insumos":["Pescado","Limón"],"motivo":""},'
        '{"plato":"Arroz chaufa","insumos":["Arroz"],"motivo":"x"},'
        '{"plato":"","insumos":["Arroz"]}, "basura"]',
        stock,
      );
      expect(r.single.plato, 'Arroz chaufa');
    });

    test('JSON inválido lanza error (y se usará el respaldo)', () {
      expect(
        () => GeminiMenuService.interpretar('no es json', stock),
        throwsFormatException,
      );
      expect(
        () => GeminiMenuService.interpretar('{"plato":"x"}', stock),
        throwsFormatException,
      );
    });

    test('el prompt incluye cantidades y días para vencer', () {
      final p = GeminiMenuService.prompt([
        insumo('Pollo', 2, cant: 4.5),
        insumo('Sal', null, cant: 1),
      ]);
      expect(p, contains('- Pollo: 4.5 kg, vence en 2 días'));
      expect(p, contains('- Sal: 1 kg\n'));
    });
  });

  group('Respaldo local de Gemini (repositorio)', () {
    late FakeFirebaseFirestore db;
    late EntornoLocal e;
    late MockConnectivity red;
    late MockIA ia;

    SugerenciaMenuRepository repo({
      GeneradorMenuIA? generador,
      bool sinIA = false,
      Duration timeout = const Duration(seconds: 20),
    }) => SugerenciaMenuRepository(
      inventario: e.inventario,
      connectivity: red,
      ia: sinIA ? null : (generador ?? ia),
      timeout: timeout,
    );

    const delIA = SugerenciaMenu(
      plato: 'Arroz chaufa',
      insumos: ['Arroz'],
      motivo: 'IA',
      origen: OrigenSugerencia.ia,
    );

    setUp(() async {
      db = FakeFirebaseFirestore();
      red = MockConnectivity();
      ia = MockIA();
      when(() => red.isOnline).thenAnswer((_) async => true);
      registerFallbackValue(<InsumoDisponible>[]);
      for (final n in ['Lenteja', 'Arroz', 'Cebolla']) {
        await db.collection(Collections.productos).add({
          'nombre': n,
          'cantidad': 10,
          'unidad': 'kg',
          'fecha_vencimiento': Timestamp.fromDate(
            hoy.add(const Duration(days: 9)),
          ),
        });
      }
      e = await EntornoLocal.crear(db: db);
      await e.sincronizar();
    });
    tearDown(() => e.cerrar());

    test('el tiempo máximo por defecto es 20 s', () {
      expect(repo().timeout, const Duration(seconds: 20));
    });

    test('tras una demora espera 1 minuto y vuelve a consultar', () async {
      var ahora = DateTime(2026, 10, 5, 10);
      var llamadas = 0;
      when(() => ia.sugerir(any())).thenAnswer((_) {
        llamadas++;
        return llamadas == 1
            ? Future.delayed(const Duration(milliseconds: 300), () => [delIA])
            : Future.value([delIA]);
      });
      final r = SugerenciaMenuRepository(
        inventario: e.inventario,
        connectivity: red,
        ia: ia,
        timeout: const Duration(milliseconds: 50),
        ahora: () => ahora,
      );
      expect((await r.sugerir(hoy: hoy)).motivoRespaldo, contains('tardó'));
      // Dentro del minuto no espera de nuevo y explica el motivo real.
      final pausada = await r.sugerir(hoy: hoy);
      expect(pausada.motivoRespaldo, contains('tardó'));
      expect(llamadas, 1);
      ahora = ahora.add(const Duration(minutes: 2));
      final luego = await r.sugerir(hoy: hoy);
      expect(luego.usoRespaldo, isFalse);
      expect(luego.sugerencias.single.plato, 'Arroz chaufa');
    });

    test('explica el motivo de la falla de la IA', () {
      expect(
        SugerenciaMenuRepository.motivoDeError(
          Exception('Firebase App Check token is invalid'),
        ),
        contains('autorizada'),
      );
      expect(
        SugerenciaMenuRepository.motivoDeError(
          Exception(
            'Firebase AI Logic API has not been used in project 1 '
            'before or it is disabled.',
          ),
        ),
        contains('no está activada'),
      );
      expect(
        SugerenciaMenuRepository.motivoDeError(Exception('429 quota')),
        contains('ocupada'),
      );
    });

    test('si Gemini responde a tiempo, se usan sus platos', () async {
      when(() => ia.sugerir(any())).thenAnswer((_) async => [delIA]);

      final r = await repo().sugerir(hoy: hoy);

      expect(r.usoRespaldo, isFalse);
      expect(r.sugerencias.single.plato, 'Arroz chaufa');
    });

    test(
      'si Gemini tarda más del límite, se activa el respaldo local',
      () async {
        when(() => ia.sugerir(any())).thenAnswer(
          (_) =>
              Future.delayed(const Duration(milliseconds: 300), () => [delIA]),
        );

        final r = await repo(
          timeout: const Duration(milliseconds: 50),
        ).sugerir(hoy: hoy);

        expect(r.usoRespaldo, isTrue);
        expect(r.motivoRespaldo, contains('tardó'));
        expect(r.sugerencias.single.plato, 'Lentejas');
        expect(r.sugerencias.single.origen, OrigenSugerencia.reglas);
      },
    );

    test('sin conexión no se llama a Gemini y se usa el respaldo', () async {
      when(() => red.isOnline).thenAnswer((_) async => false);

      final r = await repo().sugerir(hoy: hoy);

      expect(r.motivoRespaldo, 'Sin conexión');
      expect(r.sugerencias.single.plato, 'Lentejas');
      verifyNever(() => ia.sugerir(any()));
    });

    test('si Gemini falla o no propone nada, se usa el respaldo', () async {
      when(() => ia.sugerir(any())).thenThrow(Exception('cuota'));
      expect(
        (await repo().sugerir(hoy: hoy)).motivoRespaldo,
        contains('no está disponible'),
      );

      when(() => ia.sugerir(any())).thenAnswer((_) async => []);
      expect(
        (await repo().sugerir(hoy: hoy)).motivoRespaldo,
        contains('no propuso'),
      );
    });

    test('con la IA desactivada usa siempre el motor local', () async {
      final r = await repo(sinIA: true).sugerir(hoy: hoy);
      expect(r.usoRespaldo, isTrue);
      expect(r.sugerencias.single.plato, 'Lentejas');
    });

    test('sin stock no hay sugerencias', () async {
      final vacio = await EntornoLocal.crear(db: FakeFirebaseFirestore());
      addTearDown(vacio.cerrar);
      final r = await SugerenciaMenuRepository(
        inventario: vacio.inventario,
        connectivity: red,
        ia: ia,
      ).sugerir(hoy: hoy);
      expect(r.sugerencias, isEmpty);
      verifyNever(() => ia.sugerir(any()));
    });

    test('el ViewModel explica cuando usa el respaldo', () async {
      when(() => red.isOnline).thenAnswer((_) async => false);
      final vm = SugerenciaMenuViewModel(repo());

      await vm.sugerir();

      expect(vm.cargando, isFalse);
      expect(vm.sugerencias, isNotEmpty);
      expect(vm.aviso, contains('reglas del comedor'));
    });
  });
}
