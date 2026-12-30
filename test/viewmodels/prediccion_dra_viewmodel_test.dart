import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:alimentaperu_app/data/algorithm/dra_calculator.dart';
import 'package:alimentaperu_app/data/algorithm/proyeccion_dra.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';
import 'package:alimentaperu_app/data/services/motor_alertas.dart';
import 'package:alimentaperu_app/viewmodels/prediccion_dra_viewmodel.dart';
import '../helpers/entorno_local.dart';

void main() {
  final ahora = DateTime(2026, 10, 2, 14);
  late FakeFirebaseFirestore db;
  late EntornoLocal e;
  late PrediccionDraViewModel vm;

  Future<void> lote(
    String nombre,
    double cantidad, {
    int venceEnDias = 60,
    String? estado,
  }) {
    return db.collection(Collections.productos).add({
      'nombre': nombre,
      'cantidad': cantidad,
      'unidad': 'kg',
      'fecha_vencimiento': Timestamp.fromDate(
        ahora.add(Duration(days: venceEnDias)),
      ),
      'estado': ?estado,
    });
  }

  /// Un menú diario al mediodía durante [dias] días (incluido hoy).
  Future<void> menusDiarios(int dias, List<(String, double)> insumos) async {
    for (var d = dias - 1; d >= 0; d--) {
      await db.collection(Collections.menues).add({
        'plato': 'Menú',
        'fecha': Timestamp.fromDate(
          DateTime(ahora.year, ahora.month, ahora.day - d, 12),
        ),
        'insumos': [
          for (final (p, c) in insumos)
            {'producto': p, 'cantidad': c, 'unidad': 'kg'},
        ],
      });
    }
  }

  Future<void> preparar() async {
    e = await EntornoLocal.crear(db: db, ahora: () => ahora);
    await e.sincronizar();
    vm = PrediccionDraViewModel(e.servicios.motor);
  }

  setUp(() => db = FakeFirebaseFirestore());
  tearDown(() async {
    vm.dispose();
    await e.cerrar();
  });

  test('clasifica crítico, medio y óptimo y guarda las alertas', () async {
    // Arroz: 30 kg y 12 kg/día → 2,5 días (< 48 h + 24 h + 1 h).
    // Lenteja: 5 kg y 1 kg/día → 5 días (medio). Sal: sin consumo.
    await lote('Arroz', 30);
    await lote('Lenteja', 5);
    await lote('Sal', 3);
    await menusDiarios(14, [('Arroz', 12), ('Lenteja', 1)]);
    await preparar();

    await vm.cargar();

    expect(vm.error, isNull);
    expect(vm.criticos.single.producto, 'Arroz');
    // Son las 14:00 y el menú de hoy ya se cocinó: quedan 10 h de hoy sin
    // consumo y luego 30 kg ÷ 12 kg/día = 2,5 días.
    expect(vm.criticos.single.draEfectivo, closeTo(10 / 24 + 2.5, 0.01));
    expect(vm.medios.single.producto, 'Lenteja');
    expect(
      vm.indicadores.firstWhere((i) => i.producto == 'Sal').nivel,
      NivelRiesgo.optimo,
    );
    expect(vm.alertaDe(vm.criticos.single)?.nivel, 'critico');
    final alertas = await e.servicios.alertas.todas();
    expect(alertas.map((a) => a.nivel).toSet(), {'critico', 'medio'});
    expect(
      vm.resumenAlertas,
      '1 insumo en riesgo crítico · 1 insumo en riesgo medio',
    );
  });

  test('resumen del panel: null sin riesgo, plural y un solo nivel', () async {
    await preparar();
    expect(vm.resumenAlertas, isNull);
    expect(PrediccionDraViewModel.textoResumen(0, 0), isNull);
    expect(
      PrediccionDraViewModel.textoResumen(2, 0),
      '2 insumos en riesgo crítico',
    );
    expect(
      PrediccionDraViewModel.textoResumen(0, 3),
      '3 insumos en riesgo medio',
    );
  });

  test('recalcular no duplica la alerta abierta', () async {
    await lote('Arroz', 1);
    await menusDiarios(7, [('Arroz', 10)]);
    await preparar();

    await vm.cargar();
    await vm.cargar();

    expect(await e.servicios.alertas.todas(), hasLength(1));
  });

  test('no cuenta como stock los lotes agotados ni vencidos', () async {
    await lote('Arroz', 50, estado: LoteModel.estadoAgotado);
    await lote('Arroz', 50, venceEnDias: -2);
    await lote('Arroz', 3);
    await menusDiarios(3, [('Arroz', 10)]);
    await preparar();

    await vm.cargar();

    expect(vm.proyecciones.single.stockActual, 3);
  });

  test('usa los nombres del catálogo para el consumo antiguo', () async {
    await lote('Aceite', 10);
    await menusDiarios(3, [('Aceite vegetal', 10)]);
    await preparar();

    await vm.cargar();

    expect(vm.proyecciones.single.producto, 'Aceite');
    expect(vm.proyecciones.single.consumoDiario, closeTo(10, 1e-9));
  });

  test(
    'si falla el cálculo muestra un mensaje y no se queda cargando',
    () async {
      await preparar();
      final motor = MotorAlertas(
        inventario: e.inventario,
        escritor: e.servicios.escritor,
        predictor: () => Future.error(Exception('modelo')),
        config: () async => const ConfigAlertas(),
      );
      final conError = PrediccionDraViewModel(motor);

      await conError.cargar();

      expect(conError.error, isNotNull);
      expect(conError.loading, isFalse);
      conError.dispose();
    },
  );
}
