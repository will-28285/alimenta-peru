import 'dart:typed_data';

/// Árbol de regresión exportado de scikit-learn (ver ml/entrenar.py).
/// Nodo hoja: `izq[n] == -1`.
class ArbolRegresion {
  const ArbolRegresion({
    required this.feature,
    required this.umbral,
    required this.izq,
    required this.der,
    required this.valor,
  });

  final List<int> feature;
  final List<double> umbral;
  final List<int> izq;
  final List<int> der;
  final List<double> valor;

  /// Recorre el árbol. [x] ya viene en float32, como hace scikit-learn.
  double predecir(Float32List x) {
    var n = 0;
    while (izq[n] != -1) {
      n = x[feature[n]] <= umbral[n] ? izq[n] : der[n];
    }
    return valor[n];
  }

  factory ArbolRegresion.fromJson(Map<String, dynamic> j) {
    List<int> ints(String k) => [
      for (final v in j[k] as List) (v as num).toInt(),
    ];
    List<double> dbls(String k) => [
      for (final v in j[k] as List) (v as num).toDouble(),
    ];
    return ArbolRegresion(
      feature: ints('f'),
      umbral: dbls('t'),
      izq: ints('l'),
      der: ints('r'),
      valor: dbls('v'),
    );
  }
}

/// Random Forest de regresión: promedio de los árboles.
class RandomForestRegresor {
  const RandomForestRegresor({
    required this.arboles,
    required this.features,
    this.metricas = const {},
    this.version = '',
  });

  final List<ArbolRegresion> arboles;

  /// Nombres de las variables, en el orden en que se entrenó.
  final List<String> features;

  /// RMSE, R², MAE del conjunto de prueba (los calcula ml/entrenar.py).
  final Map<String, num> metricas;
  final String version;

  double predecir(List<double> x) {
    if (x.length != features.length) {
      throw ArgumentError(
        'Se esperaban ${features.length} variables y llegaron ${x.length}',
      );
    }
    final x32 = Float32List.fromList(x);
    var suma = 0.0;
    for (final a in arboles) {
      suma += a.predecir(x32);
    }
    return suma / arboles.length;
  }

  factory RandomForestRegresor.fromJson(Map<String, dynamic> j) {
    if (j['tipo'] != 'random_forest_regresor') {
      throw const FormatException('No es un modelo random_forest_regresor');
    }
    return RandomForestRegresor(
      arboles: [
        for (final a in j['arboles'] as List)
          ArbolRegresion.fromJson(Map<String, dynamic>.from(a as Map)),
      ],
      features: [for (final f in j['features'] as List) f as String],
      metricas: {
        for (final e in ((j['metricas'] as Map?) ?? const {}).entries)
          if (e.value is num) e.key as String: e.value as num,
      },
      version: j['version'] as String? ?? '',
    );
  }
}
