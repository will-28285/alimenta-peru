import 'package:alimentaperu_app/data/ml/features_consumo.dart';
import 'package:alimentaperu_app/data/ml/random_forest.dart';

/// Proyección del consumo diario de un insumo.
class Proyeccion {
  final List<double> porDia;
  final String metodo;
  const Proyeccion(this.porDia, this.metodo);
}

/// Predice el consumo de los próximos días a partir del historial diario.
abstract class PredictorConsumo {
  /// [historia]: consumo por día hasta ayer (o hasta hoy, si [primerDia] es
  /// mañana). Devuelve [dias] valores desde [primerDia].
  Proyeccion proyectar(List<double> historia, DateTime primerDia, int dias);

  /// Métricas del modelo (vacío si no es un modelo entrenado).
  Map<String, num> get metricas => const {};
}

class Metodo {
  static const randomForest = 'random_forest';
  static const ewma = 'ewma';
}

/// Promedio móvil exponencial: da más peso a los días recientes que el
/// promedio simple, y no necesita entrenamiento. Respaldo del modelo.
class PredictorEwma extends PredictorConsumo {
  PredictorEwma({this.alfa = 0.3});

  final double alfa;

  double nivel(List<double> historia) {
    if (historia.isEmpty) return 0;
    var s = historia.first;
    for (final v in historia.skip(1)) {
      s = alfa * v + (1 - alfa) * s;
    }
    return s;
  }

  @override
  Proyeccion proyectar(List<double> historia, DateTime primerDia, int dias) {
    // El nivel EWMA arrastra el valor del primer día; con historial corto
    // se usa también el promedio para no sesgarse por un solo menú.
    final ewma = nivel(historia);
    final promedio = historia.isEmpty
        ? 0.0
        : historia.reduce((a, b) => a + b) / historia.length;
    final v = historia.length < FeaturesConsumo.historiaMinima
        ? (ewma > promedio ? ewma : promedio)
        : ewma;
    return Proyeccion(List.filled(dias, v), Metodo.ewma);
  }
}

/// Random Forest entrenado con el historial de todos los comedores e
/// insumos (ml/entrenar.py). Proyecta día a día: cada predicción entra como
/// historia de la siguiente.
class PredictorRandomForest extends PredictorConsumo {
  PredictorRandomForest(this.modelo, {PredictorEwma? respaldo})
    : _respaldo = respaldo ?? PredictorEwma();

  final RandomForestRegresor modelo;
  final PredictorEwma _respaldo;

  @override
  Map<String, num> get metricas => modelo.metricas;

  @override
  Proyeccion proyectar(List<double> historia, DateTime primerDia, int dias) {
    if (historia.length < FeaturesConsumo.historiaMinima) {
      return _respaldo.proyectar(historia, primerDia, dias);
    }
    final h = [...historia];
    final salida = <double>[];
    for (var d = 0; d < dias; d++) {
      final dia = DateTime(primerDia.year, primerDia.month, primerDia.day + d);
      final y = modelo.predecir(FeaturesConsumo.calcular(h, dia));
      final v = y.isFinite && y > 0 ? y : 0.0;
      salida.add(v);
      h.add(v);
    }
    return Proyeccion(salida, Metodo.randomForest);
  }
}
