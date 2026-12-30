import 'package:flutter_test/flutter_test.dart';
import 'package:alimentaperu_app/data/algorithm/dra_calculator.dart';

void main() {
  final ahora = DateTime(2026, 10, 2, 12);

  /// Consumo repartido en los 30 días de la ventana para un promedio dado.
  List<ConsumoEvento> consumoDiario(
    String producto,
    double porDia, {
    String unidad = 'kg',
  }) => [
    for (var d = 0; d < 30; d++)
      ConsumoEvento(
        producto: producto,
        unidad: unidad,
        cantidad: porDia,
        fecha: ahora.subtract(Duration(days: d)),
      ),
  ];

  IndicadorDra unico(List<StockInsumo> stock, List<ConsumoEvento> consumos) =>
      DraCalculator.calcular(
        stock: stock,
        consumos: consumos,
        ahora: ahora,
      ).single;

  test('stock 30 y consumo 12 por día → DRA 2,5 (crítico)', () {
    final i = unico([
      const StockInsumo(producto: 'Arroz', unidad: 'kg', cantidad: 30),
    ], consumoDiario('Arroz', 12));
    expect(i.consumoDiarioPromedio, closeTo(12, 1e-9));
    expect(i.dra, closeTo(2.5, 1e-9));
    expect(i.nivel, NivelRiesgo.critico);
  });

  test('umbrales: 3 es crítico, 7 es medio, por encima de 7 es óptimo', () {
    expect(DraCalculator.clasificar(3), NivelRiesgo.critico);
    expect(DraCalculator.clasificar(3.0001), NivelRiesgo.medio);
    expect(DraCalculator.clasificar(7), NivelRiesgo.medio);
    expect(DraCalculator.clasificar(7.0001), NivelRiesgo.optimo);
    expect(DraCalculator.clasificar(0), NivelRiesgo.critico);
  });

  test('umbrales calculados: DRA exactamente 3 y exactamente 7', () {
    StockInsumo s(double c) =>
        StockInsumo(producto: 'Arroz', unidad: 'kg', cantidad: c);
    expect(
      unico([s(30)], consumoDiario('Arroz', 10)).nivel,
      NivelRiesgo.critico,
    );
    expect(unico([s(70)], consumoDiario('Arroz', 10)).nivel, NivelRiesgo.medio);
    expect(
      unico([s(71)], consumoDiario('Arroz', 10)).nivel,
      NivelRiesgo.optimo,
    );
  });

  test('consumo cero: sin división entre cero y clasificado como óptimo', () {
    final conStock = unico([
      const StockInsumo(producto: 'Sal', unidad: 'kg', cantidad: 5),
    ], []);
    expect(conStock.dra, isNull);
    expect(conStock.consumoDiarioPromedio, 0);
    expect(conStock.nivel, NivelRiesgo.optimo);

    final sinStock = unico([
      const StockInsumo(producto: 'Sal', unidad: 'kg', cantidad: 0),
    ], []);
    expect(sinStock.nivel, NivelRiesgo.optimo);
  });

  test('sin stock pero con consumo: DRA 0, crítico', () {
    final i = unico([], consumoDiario('Pollo', 2));
    expect(i.stockActual, 0);
    expect(i.dra, 0);
    expect(i.nivel, NivelRiesgo.critico);
  });

  test('solo cuenta el consumo de los últimos 30 días', () {
    final i = unico(
      [const StockInsumo(producto: 'Arroz', unidad: 'kg', cantidad: 10)],
      [
        ConsumoEvento(producto: 'Arroz', cantidad: 30, fecha: ahora),
        ConsumoEvento(
          producto: 'Arroz',
          cantidad: 999,
          fecha: ahora.subtract(const Duration(days: 31)),
        ),
        ConsumoEvento(
          producto: 'Arroz',
          cantidad: 999,
          fecha: ahora.add(const Duration(days: 1)),
        ),
      ],
    );
    // Un solo día de historial: 30 kg en 1 día.
    expect(i.consumoDiarioPromedio, closeTo(30, 1e-9));
    expect(i.dra, closeTo(10 / 30, 1e-9));
  });

  test(
    'historial corto: 7 días a 10 kg y 20 kg en stock → DRA 2 (crítico)',
    () {
      final i = unico(
        [const StockInsumo(producto: 'Arroz', unidad: 'kg', cantidad: 20)],
        [
          for (var d = 0; d < 7; d++)
            ConsumoEvento(
              producto: 'Arroz',
              cantidad: 10,
              fecha: ahora.subtract(Duration(days: d)),
            ),
        ],
      );
      expect(i.consumoDiarioPromedio, closeTo(10, 1e-9));
      expect(i.dra, closeTo(2, 1e-9));
      expect(i.nivel, NivelRiesgo.critico);
    },
  );

  test('días de historial: mínimo 1, máximo la ventana de 30', () {
    expect(DraCalculator.diasDeHistorial(ahora, ahora), 1);
    expect(
      DraCalculator.diasDeHistorial(
        ahora.subtract(const Duration(days: 6)),
        ahora,
      ),
      7,
    );
    expect(
      DraCalculator.diasDeHistorial(
        ahora.subtract(const Duration(days: 30)),
        ahora,
      ),
      30,
    );
    expect(
      DraCalculator.diasDeHistorial(ahora.add(const Duration(days: 2)), ahora),
      1,
    );
  });

  test('los días sin consumo dentro del historial sí cuentan', () {
    // 70 kg usados hace 6 días y nada después: 7 días → 10 kg por día.
    final i = unico(
      [const StockInsumo(producto: 'Arroz', unidad: 'kg', cantidad: 50)],
      [
        ConsumoEvento(
          producto: 'Arroz',
          cantidad: 70,
          fecha: ahora.subtract(const Duration(days: 6)),
        ),
      ],
    );
    expect(i.consumoDiarioPromedio, closeTo(10, 1e-9));
    expect(i.dra, closeTo(5, 1e-9));
    expect(i.nivel, NivelRiesgo.medio);
  });

  test('suma lotes del mismo insumo y separa unidades distintas', () {
    final r = DraCalculator.calcular(
      stock: const [
        StockInsumo(producto: 'Aceite', unidad: 'lt', cantidad: 4),
        StockInsumo(producto: 'Aceite', unidad: 'lt', cantidad: 2),
        StockInsumo(producto: 'Aceite', unidad: 'unid', cantidad: 50),
      ],
      consumos: consumoDiario('Aceite', 1, unidad: 'lt'),
      ahora: ahora,
    );
    final lt = r.firstWhere((i) => i.unidad == 'lt');
    expect(lt.stockActual, 6);
    expect(lt.dra, closeTo(6, 1e-9));
    expect(r.firstWhere((i) => i.unidad == 'unid').nivel, NivelRiesgo.optimo);
  });

  test('ordena del más urgente al menos urgente', () {
    final r = DraCalculator.calcular(
      stock: const [
        StockInsumo(producto: 'Optimo', unidad: 'kg', cantidad: 100),
        StockInsumo(producto: 'Medio', unidad: 'kg', cantidad: 5),
        StockInsumo(producto: 'Critico', unidad: 'kg', cantidad: 2),
        StockInsumo(producto: 'SinConsumo', unidad: 'kg', cantidad: 1),
      ],
      consumos: [
        ...consumoDiario('Optimo', 1),
        ...consumoDiario('Medio', 1),
        ...consumoDiario('Critico', 1),
      ],
      ahora: ahora,
    );
    expect(r.map((i) => i.producto), [
      'Critico',
      'Medio',
      'Optimo',
      'SinConsumo',
    ]);
  });
}
