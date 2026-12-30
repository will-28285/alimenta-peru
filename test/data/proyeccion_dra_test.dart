import 'package:flutter_test/flutter_test.dart';
import 'package:alimentaperu_app/data/algorithm/dra_calculator.dart';
import 'package:alimentaperu_app/data/algorithm/proyeccion_dra.dart';
import 'package:alimentaperu_app/data/ml/predictor_consumo.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';

LoteModel lote(double cantidad, DateTime? vence, {String id = 'l'}) =>
    LoteModel(
      id: id,
      nombre: 'Arroz',
      categoria: 'Abarrotes',
      cantidad: cantidad,
      unidad: 'kg',
      fechaVencimiento: vence,
    );

/// Consumo diario a las 12:00 de los [dias] anteriores a [hasta].
List<ConsumoEvento> historia(
  DateTime hasta,
  int dias,
  double Function(int d) kg,
) => [
  for (var d = dias; d >= 1; d--)
    ConsumoEvento(
      producto: 'Arroz',
      cantidad: kg(d),
      fecha: DateTime(hasta.year, hasta.month, hasta.day - d, 12),
    ),
];

void main() {
  final ahora = DateTime(2026, 10, 2, 8);
  final motor = MotorProyeccionDra(predictor: PredictorEwma());

  test('sin consumo: DRA nulo y riesgo óptimo', () {
    final p = motor
        .calcular(lotes: [lote(50, null)], consumos: const [], ahora: ahora)
        .single;
    expect(p.draEfectivo, isNull);
    expect(p.nivel, NivelRiesgo.optimo);
  });

  test('consumo constante: DRA = stock ÷ consumo y sin margen', () {
    final p = motor
        .calcular(
          lotes: [lote(100, null)],
          consumos: historia(ahora, 20, (_) => 10),
          ahora: ahora,
        )
        .single;
    expect(p.consumoDiario, closeTo(10, 1e-9));
    expect(p.margenHoras, 0);
    expect(p.umbralHoras, 48 + 24 + 1);
    // Son las 8:00 y el menú de hoy aún no se registró: 100 kg cubren 10
    // menús (hoy y 9 días más). Quedan 2/3 de hoy + 9 días.
    expect(p.draEfectivo, closeTo(9 + 2 / 3, 0.01));
    expect(p.nivel, NivelRiesgo.optimo);
  });

  test('lo que vence antes de usarse no cuenta como reserva', () {
    final lotes = [
      lote(60, DateTime(2026, 10, 4), id: 'pronto'), // vence en 2 días
      lote(20, null, id: 'sin-fecha'),
    ];
    final p = motor
        .calcular(
          lotes: lotes,
          consumos: historia(ahora, 20, (_) => 10),
          ahora: ahora,
        )
        .single;
    final simple = p.stockActual / p.consumoDiario; // 8 días
    expect(simple, closeTo(8, 1e-9));
    expect(p.draEfectivo!, lessThan(simple));
    expect(p.perdidaPorVencimiento, greaterThan(0));
  });

  test('la variabilidad del consumo agranda el margen del umbral', () {
    final p = motor
        .calcular(
          lotes: [lote(100, null)],
          consumos: historia(ahora, 28, (d) => d.isEven ? 4 : 16),
          ahora: ahora,
        )
        .single;
    expect(p.margenHoras, greaterThan(0));
    expect(p.umbralHoras, greaterThan(73));
  });

  test('la reposición se configura por insumo', () {
    final m = MotorProyeccionDra(
      predictor: PredictorEwma(),
      config: const ConfigAlertas(reposicionPorInsumo: {'Arroz': 72}),
    );
    final p = m
        .calcular(
          lotes: [lote(30, null)],
          consumos: historia(ahora, 10, (_) => 10),
          ahora: ahora,
        )
        .single;
    expect(p.umbralHoras, 48 + 72 + 1);
  });

  /// Garantía del requisito: se simula el comedor hora por hora. Cada día a
  /// las 12:00 se cocina (consumo variable dentro de μ ± σ). Se evalúa cada
  /// hora (peor caso de detección = 1 h) y se mide cuánto antes del
  /// desabastecimiento real llegó la primera alerta crítica.
  test('la alerta crítica llega con ≥ 48 h + reposición de anticipación', () {
    for (final semilla in [1, 2, 3, 4, 5]) {
      double kg(int dia) => 10 + ((dia * 7 + semilla) % 5 - 2).toDouble();
      final inicio = DateTime(2026, 9, 1);
      final consumos = <ConsumoEvento>[];
      for (var d = 0; d < 30; d++) {
        consumos.add(
          ConsumoEvento(
            producto: 'Arroz',
            cantidad: kg(d),
            fecha: DateTime(inicio.year, inicio.month, inicio.day + d, 12),
          ),
        );
      }
      var stock = 150.0;
      DateTime? alerta;
      DateTime? agotado;
      var t = DateTime(inicio.year, inicio.month, inicio.day + 30);
      var dia = 30;
      while (agotado == null) {
        if (t.hour == 12) {
          final pedido = kg(dia);
          if (pedido > stock) {
            agotado = t;
            break;
          }
          stock -= pedido;
          consumos.add(
            ConsumoEvento(producto: 'Arroz', cantidad: pedido, fecha: t),
          );
          dia++;
        }
        if (alerta == null) {
          final p = motor
              .calcular(
                lotes: [lote(stock, null)],
                consumos: consumos,
                ahora: t,
              )
              .single;
          if (p.debeAlertar) alerta = t;
        }
        t = t.add(const Duration(hours: 1));
      }
      expect(alerta, isNotNull, reason: 'semilla $semilla');
      final anticipacion = agotado.difference(alerta!).inMinutes / 60;
      expect(
        anticipacion,
        greaterThanOrEqualTo(48 + 24),
        reason: 'semilla $semilla: $anticipacion h',
      );
    }
  });

  test('series diarias: días sin menú cuentan como cero', () {
    final s = MotorProyeccionDra.seriesDiarias(
      [
        ConsumoEvento(
          producto: 'Arroz',
          cantidad: 5,
          fecha: DateTime(2026, 9, 1, 12),
        ),
        ConsumoEvento(
          producto: 'Arroz',
          cantidad: 3,
          fecha: DateTime(2026, 9, 3, 12),
        ),
        ConsumoEvento(
          producto: 'Arroz',
          cantidad: 2,
          fecha: DateTime(2026, 9, 3, 18),
        ),
      ],
      DateTime(2026, 8, 1),
      DateTime(2026, 9, 5),
    );
    expect(s['Arroz|kg'], [5, 0, 5, 0]);
  });

  test('sin stock y sin consumo reciente: reposición inmediata (crítico)', () {
    final agotado = LoteModel(
      id: 'a',
      nombre: 'Sal',
      categoria: 'Abarrotes',
      cantidad: 0,
      unidad: 'kg',
      fechaVencimiento: null,
      estado: LoteModel.estadoAgotado,
    );
    final p = motor
        .calcular(lotes: [agotado], consumos: const [], ahora: ahora)
        .single;
    expect(p.agotado, isTrue);
    expect(p.draEfectivo, 0);
    expect(p.nivel, NivelRiesgo.critico);
    expect(p.debeAlertar, isTrue);
  });

  test('un lote agotado escrito distinto no duplica un insumo con stock', () {
    final agotado = LoteModel(
      id: 'a',
      nombre: 'arroz ',
      categoria: 'Abarrotes',
      cantidad: 0,
      unidad: 'saco',
      fechaVencimiento: null,
      estado: LoteModel.estadoAgotado,
    );
    final r = motor.calcular(
      lotes: [lote(50, null), agotado],
      consumos: const [],
      ahora: ahora,
    );
    expect(r.map((p) => p.producto), ['Arroz']);
    expect(r.single.agotado, isFalse);
  });
}
