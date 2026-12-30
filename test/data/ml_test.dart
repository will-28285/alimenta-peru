import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:alimentaperu_app/data/ml/features_consumo.dart';
import 'package:alimentaperu_app/data/ml/predictor_consumo.dart';
import 'package:alimentaperu_app/data/ml/random_forest.dart';

/// Bosque de dos árboles hecho a mano:
/// árbol 1: lag_1 <= 5 → 2 ; si no → 10
/// árbol 2: hoja única → 4
Map<String, dynamic> modeloDePrueba() => {
  'tipo': 'random_forest_regresor',
  'features': FeaturesConsumo.nombres,
  'metricas': {'rmse': 1.5, 'r2': 0.8},
  'arboles': [
    {
      'f': [1, 0, 0],
      't': [5.0, 0, 0],
      'l': [1, -1, -1],
      'r': [2, -1, -1],
      'v': [0, 2.0, 10.0],
    },
    {
      'f': [0],
      't': [0],
      'l': [-1],
      'r': [-1],
      'v': [4.0],
    },
  ],
};

void main() {
  group('FeaturesConsumo', () {
    test('lags, medias, desviación y fracción de días con consumo', () {
      final h = <double>[1, 2, 3, 4, 5, 6, 7, 0, 9];
      final x = FeaturesConsumo.calcular(h, DateTime(2026, 10, 5)); // lunes
      expect(x[0], 1); // día de la semana
      expect(x[1], 9); // lag 1
      expect(x[2], 0); // lag 2
      expect(x[3], 3); // lag 7
      expect(x[4], closeTo((3 + 4 + 5 + 6 + 7 + 0 + 9) / 7, 1e-12));
      expect(x[5], closeTo(37 / 9, 1e-12)); // menos de 14 días: todos
      expect(x[8], closeTo(6 / 7, 1e-12));
    });

    test('historia vacía: todo en cero salvo el día', () {
      final x = FeaturesConsumo.calcular(const [], DateTime(2026, 10, 4));
      expect(x.first, 7);
      expect(x.skip(1).every((v) => v == 0), isTrue);
    });
  });

  group('RandomForestRegresor', () {
    test('promedia los árboles', () {
      final m = RandomForestRegresor.fromJson(modeloDePrueba());
      final bajo = List<double>.filled(9, 0)..[1] = 3;
      final alto = List<double>.filled(9, 0)..[1] = 8;
      expect(m.predecir(bajo), 3); // (2 + 4) / 2
      expect(m.predecir(alto), 7); // (10 + 4) / 2
      expect(m.metricas['rmse'], 1.5);
    });

    test('rechaza un vector con otro número de variables', () {
      final m = RandomForestRegresor.fromJson(modeloDePrueba());
      expect(() => m.predecir([1, 2]), throwsArgumentError);
    });

    test('rechaza JSON que no es un modelo', () {
      expect(
        () => RandomForestRegresor.fromJson({'tipo': 'otro'}),
        throwsFormatException,
      );
    });
  });

  group('Predictores', () {
    test('EWMA da más peso a lo reciente', () {
      final p = PredictorEwma().proyectar(
        [10, 10, 10, 10, 10, 10, 10, 20],
        DateTime(2026, 10, 2),
        3,
      );
      expect(p.metodo, Metodo.ewma);
      expect(p.porDia.first, closeTo(13, 1e-9));
    });

    test('Random Forest proyecta día a día y usa EWMA con poca historia', () {
      final rf = PredictorRandomForest(
        RandomForestRegresor.fromJson(modeloDePrueba()),
      );
      final corta = rf.proyectar([8, 8], DateTime(2026, 10, 2), 2);
      expect(corta.metodo, Metodo.ewma);

      final p = rf.proyectar(List.filled(10, 8), DateTime(2026, 10, 2), 3);
      expect(p.metodo, Metodo.randomForest);
      // lag_1 = 8 → 7; luego lag_1 = 7 → 7.
      expect(p.porDia, [7, 7, 7]);
    });
  });

  // Vectores generados por ml/entrenar.py --vectores: la app debe predecir
  // lo mismo que scikit-learn con el modelo exportado.
  final fixture = File('test/fixtures/modelo_consumo_prueba.json');
  final vectores = File('test/fixtures/vectores_paridad.json');
  test(
    'paridad con scikit-learn',
    () {
      final m = RandomForestRegresor.fromJson(
        jsonDecode(fixture.readAsStringSync()) as Map<String, dynamic>,
      );
      final v = jsonDecode(vectores.readAsStringSync()) as Map<String, dynamic>;
      final xs = v['x'] as List, ys = v['y'] as List;
      expect(xs, isNotEmpty);
      for (var i = 0; i < xs.length; i++) {
        final x = [for (final e in xs[i] as List) (e as num).toDouble()];
        expect(
          m.predecir(x),
          closeTo((ys[i] as num).toDouble(), 1e-3),
          reason: 'vector $i',
        );
      }
    },
    skip: fixture.existsSync() && vectores.existsSync()
        ? false
        : 'Falta generar los fixtures con ml/entrenar.py',
  );
}
