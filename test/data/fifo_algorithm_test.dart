import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:alimentaperu_app/data/algorithm/fifo_algorithm.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';

final hoy = DateTime(2026, 10, 2);

LoteModel lote(
  String id,
  double cantidad,
  DateTime? vence, {
  String unidad = 'kg',
  String estado = LoteModel.estadoDisponible,
}) => LoteModel(
  id: id,
  nombre: 'Arroz',
  categoria: 'Abarrotes',
  cantidad: cantidad,
  unidad: unidad,
  fechaVencimiento: vence,
  estado: estado,
);

void main() {
  test(
    '100 lotes con fechas aleatorias: descuenta en orden de vencimiento',
    () {
      final rnd = Random(42);
      final lotes = List.generate(
        100,
        (i) => lote(
          'L$i',
          1 + rnd.nextInt(20).toDouble(),
          hoy.add(Duration(days: 1 + rnd.nextInt(700))),
        ),
      );
      final total = lotes.fold<double>(0, (s, l) => s + l.cantidad);

      final r = FifoAlgorithm.descontar(
        lotesDelProducto: lotes,
        cantidad: total,
        ahora: hoy,
      );

      expect(r.ok, isTrue);
      expect(r.deductions, hasLength(100));
      final porId = {for (final l in lotes) l.id: l};
      final fechas = r.deductions
          .map((d) => porId[d.loteId]!.fechaVencimiento!)
          .toList();
      for (var i = 1; i < fechas.length; i++) {
        expect(
          fechas[i].isBefore(fechas[i - 1]),
          isFalse,
          reason: 'posición $i',
        );
      }
      expect(r.deductions.every((d) => d.agota), isTrue);
    },
  );

  test('100 lotes: un pedido parcial solo toca los que vencen antes', () {
    final rnd = Random(7);
    final lotes = List.generate(
      100,
      (i) => lote('L$i', 10, hoy.add(Duration(days: 1 + rnd.nextInt(700)))),
    );
    final ordenados = [...lotes]
      ..sort((a, b) => a.fechaVencimiento!.compareTo(b.fechaVencimiento!));

    final r = FifoAlgorithm.descontar(
      lotesDelProducto: lotes,
      cantidad: 35,
      ahora: hoy,
    );

    expect(r.deductions.map((d) => d.loteId).toList(), [
      for (final l in ordenados.take(4)) l.id,
    ]);
    expect(r.deductions.last.nuevaCantidad, 5);
  });

  test('si el primer lote no alcanza, sigue con el siguiente y lo agota', () {
    final r = FifoAlgorithm.descontar(
      lotesDelProducto: [
        lote('tarde', 10, hoy.add(const Duration(days: 90))),
        lote('pronto', 5, hoy.add(const Duration(days: 10))),
      ],
      cantidad: 8,
      ahora: hoy,
    );

    expect(r.ok, isTrue);
    expect(r.deductions[0].loteId, 'pronto');
    expect(r.deductions[0].descontado, 5);
    expect(r.deductions[0].agota, isTrue);
    expect(r.deductions[1].loteId, 'tarde');
    expect(r.deductions[1].nuevaCantidad, 7);
    expect(r.deductions[1].agota, isFalse);
  });

  test('pedido mayor al stock total: error y ningún descuento', () {
    final r = FifoAlgorithm.descontar(
      lotesDelProducto: [
        lote('a', 3, hoy.add(const Duration(days: 5))),
        lote('b', 4, hoy.add(const Duration(days: 9))),
      ],
      cantidad: 7.5,
      ahora: hoy,
    );

    expect(r.ok, isFalse);
    expect(r.deductions, isEmpty);
    expect(r.error, contains('Stock insuficiente'));
  });

  test('ignora agotados, otras unidades y vencidos', () {
    final lotes = [
      lote(
        'agotado',
        50,
        hoy.add(const Duration(days: 1)),
        estado: LoteModel.estadoAgotado,
      ),
      lote('sacos', 50, hoy.add(const Duration(days: 1)), unidad: 'sacos'),
      lote('vencido', 50, hoy.subtract(const Duration(days: 1))),
      lote('valido', 4, hoy.add(const Duration(days: 20))),
    ];

    final r = FifoAlgorithm.descontar(
      lotesDelProducto: lotes,
      cantidad: 4,
      unidad: 'kg',
      ahora: hoy,
    );

    expect(r.deductions.single.loteId, 'valido');
    expect(
      FifoAlgorithm.descontar(
        lotesDelProducto: lotes,
        cantidad: 5,
        unidad: 'kg',
        ahora: hoy,
      ).ok,
      isFalse,
    );
  });

  test('merma puede incluir vencidos, y los toma primero', () {
    final r = FifoAlgorithm.descontar(
      lotesDelProducto: [
        lote('nuevo', 10, hoy.add(const Duration(days: 30))),
        lote('vencido', 2, hoy.subtract(const Duration(days: 3))),
      ],
      cantidad: 2,
      incluirVencidos: true,
      ahora: hoy,
    );

    expect(r.deductions.single.loteId, 'vencido');
  });

  test('el lote que vence hoy todavía se usa', () {
    final r = FifoAlgorithm.descontar(
      lotesDelProducto: [lote('hoy', 3, hoy)],
      cantidad: 3,
      ahora: hoy.add(const Duration(hours: 10)),
    );
    expect(r.ok, isTrue);
  });

  test('los lotes sin fecha de vencimiento van al final', () {
    final r = FifoAlgorithm.descontar(
      lotesDelProducto: [
        lote('sin_fecha', 10, null),
        lote('con_fecha', 1, hoy.add(const Duration(days: 300))),
      ],
      cantidad: 2,
      ahora: hoy,
    );
    expect(r.deductions.map((d) => d.loteId), ['con_fecha', 'sin_fecha']);
  });

  test('cantidad cero o negativa se rechaza', () {
    for (final c in [0.0, -1.0]) {
      expect(
        FifoAlgorithm.descontar(
          lotesDelProducto: [lote('a', 5, hoy.add(const Duration(days: 9)))],
          cantidad: c,
          ahora: hoy,
        ).ok,
        isFalse,
      );
    }
  });
}
