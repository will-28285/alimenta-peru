import 'package:flutter_test/flutter_test.dart';
import 'package:alimentaperu_app/data/algorithm/semaforo_vencimiento.dart';
import 'package:alimentaperu_app/data/algorithm/validacion_lote.dart';
import 'package:alimentaperu_app/data/catalogo_insumos.dart';

void main() {
  final hoy = DateTime(2026, 10, 2, 15, 30);
  DateTime en(int dias) => DateTime(2026, 10, 2).add(Duration(days: dias));

  group('Semáforo de vencimiento', () {
    test('10 días → rojo, 20 → amarillo, 40 → verde', () {
      expect(SemaforoVencimiento.de(en(10), hoy: hoy), Semaforo.rojo);
      expect(SemaforoVencimiento.de(en(20), hoy: hoy), Semaforo.amarillo);
      expect(SemaforoVencimiento.de(en(40), hoy: hoy), Semaforo.verde);
    });

    test('límites: 14 rojo, 15 y 30 amarillo, 31 verde', () {
      expect(SemaforoVencimiento.de(en(14), hoy: hoy), Semaforo.rojo);
      expect(SemaforoVencimiento.de(en(15), hoy: hoy), Semaforo.amarillo);
      expect(SemaforoVencimiento.de(en(30), hoy: hoy), Semaforo.amarillo);
      expect(SemaforoVencimiento.de(en(31), hoy: hoy), Semaforo.verde);
    });

    test('vencido es rojo y sin fecha se distingue', () {
      expect(SemaforoVencimiento.de(en(-3), hoy: hoy), Semaforo.rojo);
      expect(SemaforoVencimiento.de(null, hoy: hoy), Semaforo.sinFecha);
      expect(SemaforoVencimiento.diasRestantes(en(-3), hoy), -3);
    });
  });

  group('Validación de lotes y donaciones (RF-02)', () {
    String? validar({
      String? insumo = 'Arroz',
      double? cantidad = 5,
      String? unidad = 'kg',
      String? procedencia = 'Compra',
      DateTime? vence,
    }) => ValidacionLote.validar(
      insumo: insumo,
      cantidad: cantidad,
      unidad: unidad,
      procedencia: procedencia,
      fechaVencimiento: vence ?? en(30),
      hoy: hoy,
    );

    test('datos completos son válidos (incluye vencimiento hoy)', () {
      expect(validar(), isNull);
      expect(validar(vence: en(0)), isNull);
    });

    test('rechaza cantidades negativas, cero o vacías', () {
      expect(validar(cantidad: -2), contains('mayor que cero'));
      expect(validar(cantidad: 0), contains('mayor que cero'));
      expect(validar(cantidad: null), isNotNull);
    });

    test('rechaza fecha de vencimiento pasada', () {
      expect(validar(vence: en(-1)), contains('ya pasó'));
    });

    test('exige insumo, unidad válida y procedencia', () {
      expect(validar(insumo: null), isNotNull);
      expect(validar(insumo: '  '), isNotNull);
      expect(validar(unidad: 'gr'), isNotNull);
      expect(validar(procedencia: ''), contains('procedencia'));
    });
  });

  group('Catálogo de insumos', () {
    test('los nombres antiguos se unifican', () {
      expect(CatalogoInsumos.normalizar('Aceite vegetal'), 'Aceite');
      expect(CatalogoInsumos.normalizar('Frejol'), 'Frijol');
      expect(CatalogoInsumos.normalizar('Res'), 'Carne de res');
      expect(
        CatalogoInsumos.nombresEquivalentes('Aceite'),
        containsAll(['Aceite', 'Aceite vegetal']),
      );
    });
  });
}
