import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:alimentaperu_app/data/algorithm/dra_calculator.dart';
import 'package:alimentaperu_app/data/algorithm/proyeccion_dra.dart';
import 'package:alimentaperu_app/data/local/almacen_local.dart';
import 'package:alimentaperu_app/data/ml/predictor_consumo.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';
import 'package:alimentaperu_app/data/services/configuracion_dra_service.dart';

/// De punta a punta con el modelo publicado (ml/modelo_consumo.json): se
/// descarga de Configuracion/modelo_consumo y, con historia de menús, el DRA
/// usa Random Forest y avisa a tiempo.
void main() {
  final ahora = DateTime(2026, 10, 4, 10);

  test(
    'el modelo publicado se descarga y proyecta con Random Forest',
    () async {
      sqfliteFfiInit();
      final almacen = await AlmacenLocal.abrir(
        factory: databaseFactoryFfi,
        ruta: inMemoryDatabasePath,
      );
      addTearDown(almacen.cerrar);
      final db = FakeFirebaseFirestore();
      final texto = File('ml/modelo_consumo.json').readAsStringSync();
      await db.collection('Configuracion').doc('modelo_consumo').set({
        'modelo_json': texto,
        'version': 'publicado',
      });
      final conf = ConfiguracionDraService(
        almacen: almacen,
        firestore: db,
        ahora: () => ahora,
      );
      await conf.actualizar();
      final predictor = await conf.predictor();
      expect(predictor, isA<PredictorRandomForest>());

      // 30 días de menús: arroz casi todos los días.
      final consumos = [
        for (var d = 30; d >= 1; d--)
          if (d % 7 != 0)
            ConsumoEvento(
              producto: 'Arroz',
              cantidad: 8 + (d % 3),
              fecha: DateTime(2026, 10, 4 - d, 12),
            ),
      ];
      final motor = MotorProyeccionDra(predictor: predictor);
      final p = motor
          .calcular(
            lotes: [
              LoteModel(
                id: 'l1',
                nombre: 'Arroz',
                categoria: 'Abarrotes',
                cantidad: 15,
                unidad: 'kg',
                fechaVencimiento: Timestamp.fromDate(
                  DateTime(2027, 1, 1),
                ).toDate(),
              ),
            ],
            consumos: consumos,
            ahora: ahora,
          )
          .single;

      expect(p.metodo, Metodo.randomForest);
      expect(p.consumoDiario, greaterThan(0));
      // 15 kg a ~8 kg/día: se acaba en unos 2 días → riesgo crítico.
      expect(p.draEfectivo, lessThan(3));
      expect(p.nivel, NivelRiesgo.critico);
    },
  );
}
